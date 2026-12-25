import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:basic_utils/basic_utils.dart'
    show CryptoUtils, X509Utils, ECPrivateKey, ECPublicKey;
import 'package:crypto/crypto.dart';
import 'package:nsd/nsd.dart' as nsd;

const _service = '_qxfile._tcp';
const limit = 2 * 1024 * 1024 * 1024;
String _hash(String value) => sha256.convert(utf8.encode(value)).toString();
String _random() =>
    base64Url.encode(List.generate(16, (_) => _rng.nextInt(256)));
final _rng = Random.secure();

bool privateAddress(InternetAddress a) {
  final b = a.rawAddress;
  return b.length == 4 &&
      (b[0] == 10 ||
          b[0] == 192 && b[1] == 168 ||
          b[0] == 172 && b[1] >= 16 && b[1] <= 31);
}

Future<List<InternetAddress>> wifiAddresses() async => [
  for (final n in await NetworkInterface.list(type: InternetAddressType.IPv4))
    if (RegExp(
      r'^(en\d+|wlan\d+|eth\d+|ap\d+|bridge\d+|swlan\d+)$',
    ).hasMatch(n.name))
      for (final a in n.addresses)
        if (privateAddress(a)) a,
];

(String, String) _identity() {
  final pair = CryptoUtils.generateEcKeyPair();
  final k = pair.privateKey as ECPrivateKey;
  final csr = X509Utils.generateEccCsrPem(
    {'CN': 'Local Transfer'},
    k,
    pair.publicKey as ECPublicKey,
  );
  return (
    X509Utils.generateSelfSignedCertificate(k, csr, 1),
    CryptoUtils.encodeEcPrivateKeyToPem(k),
  );
}

String _code(String pem, String nonce) {
  final fingerprint = pem.replaceAll(RegExp(r'-----[^-]+-----|\s'), '');
  return (int.parse(_hash('$fingerprint:$nonce').substring(0, 12), radix: 16) %
          1000000)
      .toString()
      .padLeft(6, '0');
}

class Offer {
  final String name;
  final int size;
  final int seconds;
  const Offer(this.name, this.size, this.seconds);
  void validate() {
    if (size <= 0 ||
        size > limit ||
        name.trim().isEmpty ||
        name.length > 255 ||
        name == '.' ||
        name == '..' ||
        RegExp(r'[/\\\x00-\x1f\u202a-\u202e\u2066-\u2069]').hasMatch(name) ||
        (seconds != 0 && (seconds < 5 || seconds > 60))) {
      throw const FormatException();
    }
  }
}

typedef Confirm = Future<bool> Function(String code, Offer offer);
typedef Progress = void Function(int bytes, int total);

// Only one small control frame precedes the raw file stream in either direction.
class _Reader {
  Uint8List? pending;
  final StreamIterator<Uint8List> it;
  _Reader(SecureSocket socket) : it = StreamIterator(socket);
  Future<Uint8List> next([int seconds = 30]) async {
    final rest = pending;
    pending = null;
    if (rest != null) return rest;
    if (!await it.moveNext().timeout(Duration(seconds: seconds))) {
      throw const SocketException('closed');
    }
    return it.current;
  }

  Future<Map> control([int seconds = 30]) async {
    final bytes = BytesBuilder();
    while (bytes.length < 4096) {
      final part = await next(seconds);
      if (bytes.length + part.length > 4096) break;
      final end = part.indexOf(10);
      if (end < 0) {
        bytes.add(part);
        continue;
      }
      if (end + 1 < part.length) pending = part.sublist(end + 1);
      bytes.add(part.sublist(0, end));
      return jsonDecode(utf8.decode(bytes.takeBytes())) as Map;
    }
    throw const FormatException();
  }
}

class LanTransfer {
  LanTransfer(this.owner, this.peer, {this.seconds = 0});
  final String owner, peer;
  final int seconds;
  String get _target =>
      'qx-${_hash(jsonEncode([peer, owner])).substring(0, 20)}';
  String get _local =>
      'qx-${_hash(jsonEncode([owner, peer])).substring(0, 20)}';
  nsd.Registration? _registration;
  nsd.Discovery? _discovery;
  SecureServerSocket? _server;
  SecureSocket? _socket;
  bool _closed = false;
  final _stopped = Completer<void>();
  void _check() {
    if (_closed) throw const SocketException('cancelled');
  }

  Future<T> _wait<T>(Future<T> task) => Future.any([
    task,
    _stopped.future.then<T>((_) => throw const SocketException('cancelled')),
  ]).timeout(const Duration(minutes: 2));

  void close() {
    if (_closed) return;
    _closed = true;
    _stopped.complete();
    _socket?.destroy();
    _server?.close();
    final d = _discovery;
    if (d != null) unawaited(nsd.stopDiscovery(d).catchError((_) {}));
    final r = _registration;
    if (r != null) unawaited(nsd.unregister(r).catchError((_) {}));
  }

  Future<(InternetAddress, int)> discover() async {
    final addresses = await wifiAddresses();
    if (addresses.isEmpty) throw const SocketException('wifi');
    final d = await nsd.startDiscovery(
      _service,
      ipLookupType: nsd.IpLookupType.v4,
    );
    if (_closed) {
      await nsd.stopDiscovery(d);
      _check();
    }
    _discovery = d;
    final found = Completer<(InternetAddress, int)>();
    // Bonjour can briefly return old registrations after a page is reopened.
    // Each receiver advertises a unique session; prefer its newest live port.
    Timer? settle;
    void scan() {
      settle?.cancel();
      settle = Timer(const Duration(milliseconds: 950), () {
        final services =
            d.services
                .where(
                  (s) =>
                      s.name?.startsWith('$_target-') == true && s.port != null,
                )
                .toList()
              ..sort((a, b) => b.name!.compareTo(a.name!));
        for (final s in services) {
          for (final a in s.addresses ?? <InternetAddress>[]) {
            if (privateAddress(a) && !found.isCompleted) {
              found.complete((a, s.port!));
              return;
            }
          }
        }
      });
    }

    d.addListener(scan);
    scan();
    try {
      return await _wait(found.future.timeout(const Duration(seconds: 20)));
    } finally {
      settle?.cancel();
      d.removeListener(scan);
    }
  }

  Future<void> _write(Map data) async {
    _check();
    _socket!.add(utf8.encode('${jsonEncode(data)}\n'));
    await _socket!.flush().timeout(const Duration(seconds: 20));
  }

  Future<Offer> send(
    File file,
    String name,
    (InternetAddress, int) endpoint,
    Confirm confirm,
    Progress progress, {
    bool loopbackTest = false,
  }) async {
    final offer = Offer(name, await file.length(), seconds)..validate();
    final (address, port) = endpoint;
    if (!privateAddress(address) && !(loopbackTest && address.isLoopback)) {
      throw const FormatException();
    }
    final local = loopbackTest
        ? InternetAddress.loopbackIPv4
        : (await wifiAddresses()).first;
    _check();
    final raw = await Socket.connect(
      address,
      port,
      sourceAddress: local,
      timeout: const Duration(seconds: 8),
    );
    try {
      final socket = await SecureSocket.secure(
        raw,
        onBadCertificate: (_) => true,
      ).timeout(const Duration(seconds: 10));
      _socket = socket;
      _check();
      final reader = _Reader(socket);
      final nonce = _random();
      // No file or filename leaves the device before both users compare the TLS code.
      await _write({
        'to': _target,
        'nonce': nonce,
        'size': offer.size,
        'seconds': seconds,
      });
      final reply = await reader.control();
      final actual = Offer(name, offer.size, reply['seconds'] as int)
        ..validate();
      if (seconds != 0 && (actual.seconds == 0 || actual.seconds > seconds) ||
          !await _wait(
            confirm(_code(socket.peerCertificate!.pem, nonce), actual),
          )) {
        throw const SocketException('cancelled');
      }
      if ((await reader.control(125))['accept'] != true) {
        throw const SocketException('declined');
      }
      await _write({'name': name});
      if ((await reader.control())['ready'] != true) {
        throw const FormatException();
      }
      var count = 0;
      await for (final chunk in file.openRead(0, offer.size)) {
        _check();
        socket.add(chunk);
        await socket.flush().timeout(const Duration(seconds: 30));
        count += chunk.length;
        progress(count, offer.size);
      }
      if (count != offer.size || (await reader.control())['saved'] != count) {
        throw const SocketException('incomplete');
      }
      return actual;
    } finally {
      _socket?.destroy();
      raw.destroy();
    }
  }

  Future<Offer> receive(
    File temp,
    Confirm confirm,
    Progress progress,
    void Function(String) listening,
    Future<void> Function(Offer) commit, {
    bool loopbackTest = false,
  }) async {
    final address = loopbackTest
        ? InternetAddress.loopbackIPv4
        : (await wifiAddresses()).first;
    final (cert, key) = await Isolate.run(_identity);
    final context = SecurityContext()
      ..useCertificateChainBytes(utf8.encode(cert))
      ..usePrivateKeyBytes(utf8.encode(key));
    _check();
    final server = await SecureServerSocket.bind(address, 0, context);
    _server = server;
    if (_closed) {
      await server.close();
      _check();
    }
    final connected = Completer<SecureSocket>();
    server.listen((s) {
      if (_closed ||
          connected.isCompleted ||
          (!loopbackTest && !privateAddress(s.remoteAddress))) {
        s.destroy();
        return;
      }
      _socket = s;
      connected.complete(s);
    }, onError: (Object _) {});
    listening('${address.address}:${server.port}');
    if (!loopbackTest) unawaited(_advertise(server.port));
    final socket = await _wait(connected.future);
    final reader = _Reader(socket);
    final h = await reader.control(10);
    if (h['to'] != _local || h['nonce'] is! String) {
      throw const FormatException();
    }
    final incoming = Offer('待接收文件', h['size'] as int, h['seconds'] as int)
      ..validate();
    final ttl = seconds == 0
        ? incoming.seconds
        : incoming.seconds == 0
        ? seconds
        : min(seconds, incoming.seconds);
    final offer = Offer(incoming.name, incoming.size, ttl);
    await _write({'seconds': ttl});
    if (!await _wait(confirm(_code(cert, h['nonce']), offer))) {
      throw const SocketException('declined');
    }
    await _write({'accept': true});
    final name = (await reader.control(125))['name'] as String;
    final result = Offer(name, offer.size, ttl)..validate();
    await temp.parent.create(recursive: true);
    final out = await temp.open(mode: FileMode.write);
    try {
      await _write({'ready': true});
      var count = 0;
      while (count < result.size) {
        final data = await reader.next();
        count += data.length;
        if (count > result.size) throw const FormatException();
        await out.writeFrom(data);
        progress(count, result.size);
      }
    } finally {
      await out.close();
    }
    _check();
    await commit(result);
    await _write({'saved': result.size});
    await socket.close();
    return result;
  }

  Future<void> _advertise(int port) async {
    try {
      final r = await nsd.register(
        nsd.Service(
          name: '$_local-${DateTime.now().millisecondsSinceEpoch}',
          type: _service,
          port: port,
        ),
      );
      if (_closed) {
        await nsd.unregister(r);
      } else {
        _registration = r;
      }
    } catch (_) {
      /* Manual local address entry remains available. */
    }
  }
}

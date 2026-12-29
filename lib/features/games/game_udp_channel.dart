import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Sequence gaps across authenticated server frames AND probe replies.
/// Delay the right edge by 500 ms so reordering does not count as loss.
/// This cannot measure the uplink or an outage without a subsequent packet.
class GameDownlinkWindow {
  final _marks = Queue<({int time, int counter})>();
  final _seen = <int>{};

  void add(int counter, int now) {
    if (_marks.isEmpty || counter > _marks.last.counter) {
      _marks.add((time: now, counter: counter));
    }
    if (counter >= _marks.first.counter) _seen.add(counter);
    while (_marks.length > 1 && _marks.first.time < now - 10500) {
      _marks.removeFirst();
      final low = _marks.first.counter;
      _seen.removeWhere((n) => n < low);
    }
  }

  double? percent(int now) {
    int? end;
    for (final mark in _marks) {
      if (mark.time > now - 500) break;
      end = mark.counter;
    }
    if (end == null) return null;
    final high = end;
    final expected = high - _marks.first.counter + 1;
    if (expected < 10) return null;
    final received = _seen.where((n) => n <= high).length;
    return 100 * (expected - received) / expected;
  }
}

/// The stream grant never leaves Dart over UDP. Both ends independently
/// derive an opaque routing ID and a per-binding message authentication key.
class GameUdpChannel {
  GameUdpChannel({
    required this.host,
    required this.port,
    required this.room,
    required String grant,
    this.redundantInputs = false,
    required this.onFrame,
    required this.onStatus,
  }) : _id = _mac(utf8.encode(grant), utf8.encode('game-udp-v1/id/$room')),
       _key = _mac(utf8.encode(grant), utf8.encode('game-udp-v1/key/$room'));

  final String host, room;
  final int port;
  final bool redundantInputs;
  final _recent = <({int seq, int at, int keys, int time})>[];
  Timer? _retry;
  final void Function(String) onFrame;
  final void Function(int?) onStatus;
  final List<int> _id, _key;
  final _clock = Stopwatch();
  final _downlink = GameDownlinkWindow();
  double? get downlinkLoss =>
      redundantInputs ? _downlink.percent(_clock.elapsedMilliseconds) : null;
  final _cookie = Uint8List(8);
  RawDatagramSocket? _socket;
  InternetAddress? _address;
  Timer? _timer;
  int _sent = 0, _probe = 0, _started = 0;
  // Snapshots and probe replies share the server counter but can overtake
  // each other. Each kind must independently reject duplicates and replays.
  int _lastFrameCounter = 0, _lastPongCounter = 0;
  int _frameAt = -10000, _pongAt = -10000;
  int? _rtt;
  int _reliableUntil = 0;
  bool _closed = false, _reported = false;

  static List<int> _mac(List<int> key, List<int> data) =>
      Hmac(sha256, key).convert(data).bytes.sublist(0, 16);

  bool get active =>
      !_closed &&
      _clock.elapsedMilliseconds - _frameAt < 450 &&
      _clock.elapsedMilliseconds - _pongAt < 1100;

  Future<void> start() async {
    try {
      final address = (await InternetAddress.lookup(
        host,
      ).timeout(const Duration(seconds: 2))).first;
      _address = address;
      if (_closed) return;
      final socket = await RawDatagramSocket.bind(
        address.type == InternetAddressType.IPv6
            ? InternetAddress.anyIPv6
            : InternetAddress.anyIPv4,
        0,
      );
      if (_closed) {
        socket.close();
        return;
      }
      _socket = socket..writeEventsEnabled = false;
      socket.listen(
        (event) {
          if (event != RawSocketEvent.read || _closed) return;
          try {
            final packet = socket.receive();
            if (packet != null) _receive(packet);
          } on SocketException {
            close();
          } on FormatException {
            // Keep the reliable stream alive on malformed frames.
          }
        },
        onError: (Object _) => close(),
        onDone: close,
      );
      _clock.start();
      _timer = Timer.periodic(
        const Duration(milliseconds: 350),
        (_) => _ping(),
      );
      _ping();
    } on Exception {
      close();
    }
  }

  bool _send(Uint8List data) {
    if (_closed || _socket == null) return false;
    data.setRange(0, 16, _id);
    ByteData.sublistView(data).setUint32(16, ++_sent);
    final end = data.length - 16;
    data.setRange(
      end,
      data.length,
      _mac(_key, Uint8List.sublistView(data, 0, end)),
    );
    try {
      return _socket!.send(data, _address!, port) == data.length;
    } on SocketException {
      return false;
    }
  }

  void _ping() {
    if (_closed) return;
    if (!active && _reported) {
      _reported = false;
      onStatus(null);
    }
    _started = _clock.elapsedMilliseconds;
    final data = Uint8List(46);
    data[20] = 80; // P
    data.setRange(21, 29, _cookie);
    // Keep all WS checkpoints during loss bursts, even if small probes pass.
    data[29] = active && _started >= _reliableUntil ? 1 : 0;
    _probe = _sent + 1;
    _send(data);
  }

  bool sendInput(Map action) {
    final seq = action['seq'], at = action['at'], keys = action['keys'];
    if (!active ||
        action['roomId'] != room ||
        action['type'] != 'arenaInput' ||
        seq is! int ||
        seq < 1 ||
        seq > 0x7fffffff ||
        at is! int ||
        at < 0 ||
        at > 0x7fffffff ||
        keys is! int ||
        keys < 0 ||
        keys > 1023) {
      return false;
    }
    _retry?.cancel();
    final now = _clock.elapsedMilliseconds;
    if (_recent.isNotEmpty &&
        (seq != _recent.last.seq % 0x7fffffff + 1 || at < _recent.last.at)) {
      _recent.clear();
    }
    final changed = _recent.isEmpty ? keys != 0 : keys != _recent.last.keys;
    _recent.removeWhere((e) => at - e.at > 8 || now - e.time > 135);
    if (!redundantInputs || !changed) _recent.clear();
    if (_recent.length == 3) _recent.removeAt(0);
    _recent.add((seq: seq, at: at, keys: keys, time: now));
    final data = Uint8List(37 + 12 * _recent.length);
    data[20] = 73; // I
    final view = ByteData.sublistView(data);
    var offset = 21;
    for (final e in _recent) {
      view
        ..setUint32(offset, e.seq)
        ..setUint32(offset + 4, e.at)
        ..setUint32(offset + 8, e.keys);
      offset += 12;
    }
    final sent = _send(data);
    // A release may have no successor. Retry isolated edges once with a
    // fresh datagram counter, never repeating periodic held-key refreshes.
    if (sent && redundantInputs && changed) {
      _retry = Timer(const Duration(milliseconds: 45), () {
        if (active && _clock.elapsedMilliseconds - now < 120) _send(data);
      });
    }
    return sent;
  }

  void _receive(Datagram packet) {
    final data = packet.data;
    if (packet.address != _address ||
        packet.port != port ||
        data.length < 38 ||
        data.length > 1200) {
      return;
    }
    final view = ByteData.sublistView(data);
    final counter = view.getUint32(16);
    final isPong = data[20] == 65;
    if (!isPong && data[20] != 70) return;
    final stale = counter <= (isPong ? _lastPongCounter : _lastFrameCounter);
    if (stale && !redundantInputs) return;
    final end = data.length - 16;
    final tag = _mac(_key, Uint8List.sublistView(data, 0, end));
    var diff = 0;
    for (var i = 0; i < 16; ++i) {
      diff |= (_id[i] ^ data[i]) | (tag[i] ^ data[end + i]);
    }
    if (diff != 0) return;
    final now = _clock.elapsedMilliseconds;
    if (redundantInputs) _downlink.add(counter, now);
    if (stale) return;
    if (isPong) {
      if (end != 33 || view.getUint32(21) != _probe) return;
      _lastPongCounter = counter;
      _pongAt = now;
      _rtt = now - _started;
      _cookie.setRange(0, 8, data, 25);
      if (active || _reported) {
        _reported = active;
        onStatus(active ? _rtt : null);
      }
    } else if (now - _pongAt < 1100) {
      final raw = utf8.decode(Uint8List.sublistView(data, 21, end));
      final frame = jsonDecode(raw);
      if (frame is! Map ||
          frame['type'] != 'arenaFrame' ||
          frame['roomId'] != room ||
          frame['state'] is! Map ||
          frame['state']['tick'] is! int) {
        return;
      }
      _lastFrameCounter = counter;
      if (now - _frameAt > 180) _reliableUntil = now + 1000;
      _frameAt = now;
      if (!_reported) {
        _reported = true;
        onStatus(_rtt);
      }
      onFrame(raw);
    }
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _retry?.cancel();
    _timer?.cancel();
    _socket?.close();
    _clock.stop();
    if (_reported) onStatus(null);
  }
}

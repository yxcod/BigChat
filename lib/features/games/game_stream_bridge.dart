import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'game_udp_channel.dart';

/// Uses the existing per-game loopback origin. Only Dart opens the remote
/// socket. The browser never receives the account or the server's grant.
class GameStreamBridge {
  String? _ticket;
  Map<String, dynamic>? _pending;
  int _epoch = 0;
  WebSocket? _local, _remote;
  Timer? _expire;
  GameUdpChannel? _udp;

  // Offer Wi-Fi only. Do not advertise cellular, VPN or loopback addresses.
  // The peer layer uses these only in a negotiated LAN attempt, never STUN.
  static Future<List<String>> wifiAddresses() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
      ).timeout(const Duration(milliseconds: 300));
      return [
        for (final i in interfaces)
          if (i.name == 'en0' || i.name == 'wlan0')
            for (final ip in i.addresses) ip.address,
      ];
    } catch (_) {
      return const [];
    }
  }

  // Resolve AAAA explicitly on dual-stack phones. Some WebViews resolve a
  // hostname to IPv4 only. Never disclose native interface addresses here.
  static Future<List<String>> ipv6Stun(String config) async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv6,
      ).timeout(const Duration(milliseconds: 100));
      if (!interfaces
          .expand((i) => i.addresses)
          .any((a) => a.rawAddress.first >> 5 == 1)) {
        return const [];
      }
      final hosts = config.split(',').map((s) => s.trim()).take(2);
      final resolved = await Future.wait(
        hosts.map((url) async {
          final match = RegExp(
            r'^stun:([a-zA-Z0-9.-]+)(:[0-9]+)?$',
          ).firstMatch(url);
          if (match == null) return null;
          try {
            final ips = await InternetAddress.lookup(
              match[1]!,
              type: InternetAddressType.IPv6,
            ).timeout(const Duration(milliseconds: 180));
            for (final ip in ips) {
              if (ip.rawAddress.first >> 5 == 1) {
                return 'stun:[${ip.address}]${match[2] ?? ""}';
              }
            }
          } on Exception {
            return null;
          }
          return null;
        }),
      );
      return resolved.whereType<String>().toList();
    } on Exception {
      return const [];
    }
  }

  String prepare(int port, Map<String, dynamic> info) {
    clear();
    final random = Random.secure();
    final ticket = base64Url.encode(
      List.generate(24, (_) => random.nextInt(256)),
    );
    _ticket = '/stream/$ticket';
    _pending = info;
    _expire = Timer(const Duration(seconds: 8), clear);
    return 'ws://127.0.0.1:$port$_ticket';
  }

  Future<void> serve(HttpRequest req) async {
    final info = _pending;
    final port = req.connectionInfo?.localPort;
    if (info == null ||
        req.uri.path != _ticket ||
        req.headers.value('origin') != 'http://127.0.0.1:$port' ||
        req.headers.host != '127.0.0.1' ||
        !WebSocketTransformer.isUpgradeRequest(req)) {
      req.response.statusCode = HttpStatus.forbidden;
      await req.response.close();
      return;
    }
    _pending = null;
    _ticket = null;
    _expire?.cancel();
    final epoch = _epoch;
    void lost([Object? error]) {
      if (epoch == _epoch) clear();
    }

    try {
      final local = await WebSocketTransformer.upgrade(
        req,
        compression: CompressionOptions.compressionOff,
      );
      if (epoch != _epoch) {
        unawaited(local.close());
        return;
      }
      _local = local;
      local.listen(
        (raw) {
          if (epoch != _epoch || raw is! String || raw.length > 16384) return;
          try {
            final q = jsonDecode(raw);
            if (q is! Map ||
                !const {
                  'arenaInput',
                  'gamePing',
                  'gameSignal',
                }.contains(q['type'])) {
              return;
            }
            if (q['type'] != 'gamePing' && q['roomId'] != info['roomId']) {
              return;
            }
            // The server de-duplicates both copies by simulation sequence.
            if (_udp?.sendInput(q) == true) {
              _remote?.add(jsonEncode({...q, 'udpCopy': true}));
            } else {
              _remote?.add(raw);
            }
          } on FormatException {
            lost();
          }
        },
        onDone: lost,
        onError: lost,
        cancelOnError: true,
      );
      final remote = await WebSocket.connect(
        info['url'],
        compression: CompressionOptions.compressionOff,
      ).timeout(const Duration(seconds: 4));
      if (epoch != _epoch) {
        unawaited(remote.close());
        return;
      }
      _remote = remote;
      final bind = Map<String, dynamic>.from(info['bind'] as Map);
      var bound = false;
      remote.listen(
        (raw) {
          if (epoch != _epoch || raw is! String) return;
          if (!bound) {
            Object? message;
            try {
              message = jsonDecode(raw);
            } on FormatException {
              lost();
              return;
            }
            if (message is! Map || message['type'] != 'gameBound') return;
            bound = true;
            final port = message['udpPort'];
            final grant = bind['grant'];
            // Keep all session material on the native side, including when
            // talking to an older server with additional handshake fields.
            local.add(
              jsonEncode({
                'type': 'gameBound',
                if (message.containsKey('peerVersion'))
                  'peerVersion': message['peerVersion'],
              }),
            );
            if (port is int &&
                port >= 1024 &&
                port <= 65535 &&
                grant is String &&
                grant.length >= 32) {
              final udp = _udp = GameUdpChannel(
                host: Uri.parse(info['url'] as String).host,
                port: port,
                redundantInputs: message['udpInputs'] == 3,
                room: info['roomId'] as String,
                grant: grant,
                onFrame: (frame) {
                  if (epoch == _epoch) local.add(frame);
                },
                onStatus: (ms) {
                  if (epoch == _epoch) {
                    local.add(
                      jsonEncode({
                        'type': 'udpStatus',
                        'ms': ms,
                        if (ms != null) 'loss': _udp?.downlinkLoss,
                      }),
                    );
                  }
                },
              );
              unawaited(udp.start());
            }
            return;
          }
          local.add(raw);
        },
        onDone: lost,
        onError: lost,
        cancelOnError: true,
      );
      bind['roomId'] = info['roomId'];
      bind['udpVersion'] = 1;
      remote.add(jsonEncode(bind));
    } catch (_) {
      lost();
    }
  }

  void clear() {
    ++_epoch;
    _udp?.close();
    _udp = null;
    _expire?.cancel();
    _pending = null;
    _ticket = null;
    unawaited(_remote?.close());
    unawaited(_local?.close());
    _remote = _local = null;
  }
}

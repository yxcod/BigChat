import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

/// Uses the existing per-game loopback origin. Only Dart opens the remote
/// socket. The browser never receives the account or the server's grant.
class GameStreamBridge {
  String? _ticket;
  Map<String, dynamic>? _pending;
  int _epoch = 0;
  WebSocket? _local, _remote;
  Timer? _expire;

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
            _remote?.add(raw);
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
      remote.listen(
        (raw) {
          if (epoch == _epoch && raw is String) local.add(raw);
        },
        onDone: lost,
        onError: lost,
        cancelOnError: true,
      );
      final bind = Map<String, dynamic>.from(info['bind'] as Map);
      // Only request short-lived relay credentials over the authenticated
      // WSS stream. Nothing sensitive is stored in the WebView URL.
      if (Uri.parse(info['url'] as String).scheme == 'wss') {
        bind['roomId'] = info['roomId'];
      }
      remote.add(jsonEncode(bind));
    } catch (_) {
      lost();
    }
  }

  void clear() {
    ++_epoch;
    _expire?.cancel();
    _pending = null;
    _ticket = null;
    unawaited(_remote?.close());
    unawaited(_local?.close());
    _remote = _local = null;
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import '../../utils/WebSocketManager.dart';

/// A session has a reliable room socket. Real-time engines can independently
/// bind a stream socket, without ever seeing the account bearer credential.
class GameTransport {
  static final current = GameTransport();
  final _events = StreamController<Map<String, dynamic>>.broadcast(sync: true);
  Stream<Map<String, dynamic>> get events => _events.stream;
  WebSocket? _room;
  Timer? _retry;
  int _generation = 0;
  bool _bound = false;
  String? _owner;
  void start(String user) {
    stop();
    if (user.isEmpty) return;
    _owner = user;
    WebSocketManager().setGameWatchdog(true);
    unawaited(_connect(_generation));
  }

  Future<Map<String, dynamic>?> connection(String lane) async {
    final epoch = _generation;
    final chat = WebSocketManager();
    final user = _owner, url = chat.gameEndpoint;
    if (user == null || url == null) return null;
    if (!chat.isConnected) {
      chat.reconnectNow();
      return null;
    }
    final grant = await chat.grantForGame(lane);
    if (epoch != _generation || grant == null || !chat.isConnected) return null;
    return {
      'url': url,
      'bind': {'type': 'gameBind', 'grant': grant, 'user': user, 'lane': lane},
    };
  }

  Future<void> _connect(int epoch) async {
    void retry() {
      if (epoch != _generation) return;
      _bound = false;
      _retry?.cancel();
      _retry = Timer(const Duration(seconds: 5), () => _connect(epoch));
    }

    try {
      final info = await connection('room');
      if (epoch != _generation) return;
      if (info == null) return retry();
      final socket = await WebSocket.connect(
        info['url'],
      ).timeout(const Duration(seconds: 8));
      if (epoch != _generation) {
        unawaited(socket.close());
        return;
      }
      _room = socket;
      socket.pingInterval = const Duration(seconds: 10);
      final deadline = Timer(const Duration(seconds: 6), () => socket.close());
      void lost() {
        deadline.cancel();
        if (_room != socket) return;
        _room = null;
        unawaited(socket.close());
        retry();
      }

      socket.listen(
        (raw) {
          if (_room != socket || raw is! String) return;
          try {
            final e = jsonDecode(raw);
            if (e is! Map<String, dynamic>) return;
            if (e['type'] == 'gameBound') {
              deadline.cancel();
              _bound = true;
              _events.add(e);
            } else if (_bound &&
                (e['type'] == 'gameUpdate' || e['type'] == 'gameReply')) {
              _events.add(e);
            }
          } on FormatException {
            lost();
          }
        },
        onDone: lost,
        onError: (Object _) => lost(),
        cancelOnError: true,
      );
      socket.add(jsonEncode(info['bind']));
    } catch (_) {
      retry();
    }
  }

  bool send(Map<String, dynamic> request) {
    if (_bound && _room?.readyState == WebSocket.open) {
      try {
        _room!.add(jsonEncode(request));
        return true;
      } on StateError {
        _bound = false;
      }
    }
    // Compatibility during setup, server upgrades and network transitions.
    return WebSocketManager().send(request);
  }

  void stop() {
    if (_owner != null) WebSocketManager().setGameWatchdog(false);
    _generation++;
    _owner = null;
    _retry?.cancel();
    _bound = false;
    final socket = _room;
    _room = null;
    unawaited(socket?.close());
  }
}

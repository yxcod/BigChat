import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import '../core/network/app_connection_monitor.dart';
import '../core/config/app_config.dart';
import 'gloabl.dart';

enum WebSocketStatus {
  disconnected,
  connecting,
  connected,
  reconnecting,
  error,
}

typedef WebSocketMessageListener = void Function(dynamic message);
typedef WebSocketStatusListener = void Function(WebSocketStatus status);
typedef WebSocketErrorListener = void Function(Object error);

class WebSocketMessageSubscription {
  WebSocketMessageSubscription._(this._listeners, this._listener);

  final Set<WebSocketMessageListener> _listeners;
  WebSocketMessageListener? _listener;

  void cancel() {
    final listener = _listener;
    if (listener == null) {
      return;
    }
    _listeners.remove(listener);
    _listener = null;
  }
}

class WebSocketStatusSubscription {
  WebSocketStatusSubscription._(this._manager, this._listener);

  final WebSocketManager _manager;
  WebSocketStatusListener? _listener;

  void cancel() {
    final listener = _listener;
    if (listener == null) {
      return;
    }
    _manager.removeStatusListener(listener);
    _listener = null;
  }
}

class WebSocketErrorSubscription {
  WebSocketErrorSubscription._(this._manager, this._listener);

  final WebSocketManager _manager;
  WebSocketErrorListener? _listener;

  void cancel() {
    final listener = _listener;
    if (listener == null) {
      return;
    }
    _manager.removeErrorListener(listener);
    _listener = null;
  }
}

class WebSocketManager {
  static final WebSocketManager _instance = WebSocketManager._internal();
  factory WebSocketManager() => _instance;

  WebSocketManager._internal() {
    AppConnectionMonitor.instance.addBackendReachableListener(reconnectNow);
    AppConfig.routes.addListener(_networkChanged);
  }

  int _epoch = 0;
  String? _connectedTarget;
  int _networkRevision = AppConfig.routes.networkRevision;

  void _networkChanged() {
    final routes = AppConfig.routes;
    if (routes.checking) return;
    final changed = _networkRevision != routes.networkRevision;
    _networkRevision = routes.networkRevision;
    final url = _url;
    if (!_shouldReconnect || url == null || !AppConfig.isChatSocket(url)) return;
    // Prefer the verified direct route when it becomes available. Keep a
    // healthy socket on transient HTTP errors until it needs reconnecting.
    if (!changed && (!isConnected || _gameWatchdog ||
        _connectedTarget != url || AppConfig.requestUrl(url) == url)) return;
    _epoch++;
    _stopHeartbeat();
    _stopReconnectTimer();
    _socket?.close();
    _socket = null;
    _setStatus(WebSocketStatus.disconnected);
    reconnectNow();
  }

  String? _url;
  WebSocketStatus _status = WebSocketStatus.disconnected;
  WebSocketStatus get status => _status;
  final Set<WebSocketStatusListener> _statusListeners = {};
  final Set<WebSocketMessageListener> _onMessageReceivedListeners = {};
  final Set<WebSocketMessageListener> _arenaFrameListeners = {};
  final Set<WebSocketErrorListener> _errorListeners = {};

  WebSocket? _socket;
  Timer? _heartbeatTimer;
  Timer? _reconnectTimer;
  int _reconnectAttempts = 0;
  int? _maxReconnectAttempts;
  Duration _reconnectDelay = const Duration(seconds: 2);
  Duration _heartbeatInterval = const Duration(seconds: 15);
  bool _shouldReconnect = true;

  bool get isConnected => _status == WebSocketStatus.connected;

  /// 初始化WebSocket连接或更新回调函数
  Future<void> connect(
    String url, {
    Function(WebSocketStatus)? onStatusChanged,
    Function(dynamic)? onMessageReceived,
    Function(Object)? onError,
    Duration? heartbeatInterval,
    int? maxReconnectAttempts,
    Duration? reconnectDelay,
  }) async {
    _shouldReconnect = true;
    _url = AppConfig.resourceUrl(url);
    AppConnectionMonitor.instance.expectRealtimeConnection(true);
    if (onStatusChanged != null) {
      _statusListeners.add(onStatusChanged);
    }
    if (onMessageReceived != null) {
      _onMessageReceivedListeners.add(onMessageReceived);
    }
    if (onError != null) {
      _errorListeners.add(onError);
    }

    if (heartbeatInterval != null) _heartbeatInterval = heartbeatInterval;
    if (maxReconnectAttempts != null) {
      _maxReconnectAttempts = maxReconnectAttempts;
    }
    if (reconnectDelay != null) _reconnectDelay = reconnectDelay;

    await _connect();
  }

  /// 添加独立的消息订阅。页面销毁时必须调用返回对象的 cancel。
  WebSocketMessageSubscription addMessageListener(
    WebSocketMessageListener listener,
  ) {
    _onMessageReceivedListeners.add(listener);
    return WebSocketMessageSubscription._(
      _onMessageReceivedListeners,
      listener,
    );
  }

  // Route high-frequency snapshots only to the running game. Chat listeners
  // would otherwise parse and log every frame, even underneath the game route.
  WebSocketMessageSubscription addArenaFrameListener(
    WebSocketMessageListener listener,
  ) {
    _arenaFrameListeners.add(listener);
    return WebSocketMessageSubscription._(_arenaFrameListeners, listener);
  }

  WebSocketStatusSubscription addStatusListener(
    WebSocketStatusListener listener,
  ) {
    _statusListeners.add(listener);
    return WebSocketStatusSubscription._(this, listener);
  }

  WebSocketErrorSubscription addErrorListener(WebSocketErrorListener listener) {
    _errorListeners.add(listener);
    return WebSocketErrorSubscription._(this, listener);
  }

  /// 移除消息监听器
  void removeMessageListener(WebSocketMessageListener onMessageReceived) {
    _onMessageReceivedListeners.remove(onMessageReceived);
  }

  /// 清空所有消息监听器
  void clearMessageListeners() {
    _onMessageReceivedListeners.clear();
    _arenaFrameListeners.clear();
  }

  void removeStatusListener(WebSocketStatusListener listener) {
    _statusListeners.remove(listener);
  }

  void removeErrorListener(WebSocketErrorListener listener) {
    _errorListeners.remove(listener);
  }

  /// 内部连接方法
  Future<void> _connect() async {
    if (_status == WebSocketStatus.connecting ||
        _status == WebSocketStatus.connected) {
      return;
    }

    final epoch = ++_epoch;
    final target = AppConfig.requestUrl(_url!);
    _setStatus(WebSocketStatus.connecting);

    try {
      final token = GlobalUtil().token?.trim() ?? '';
      final opening = WebSocket.connect(
        target,
        headers: token.isEmpty || !AppConfig.isChatSocket(target)
            ? null
            : <String, dynamic>{'Authorization': 'Bearer $token'},
      );
      final socket = await opening.timeout(
        const Duration(seconds: 8),
        onTimeout: () {
          unawaited(opening.then<void>((lateSocket) {
            lateSocket.close();
          }, onError: (Object _) {}));
          throw TimeoutException('连接超时');
        },
      );
      if (epoch != _epoch || !_shouldReconnect) {
        await socket.close();
        return;
      }
      _connectedTarget = target;
      _socket = socket;
      _socket!.pingInterval = _transportPing;
      _reconnectAttempts = 0;
      _setStatus(WebSocketStatus.connected);
      AppConnectionMonitor.instance.reportRealtimeConnected();

      // 监听消息
      _socket!.listen(
        (data) {
          if (_epoch == epoch) _handleMessage(data);
        },
        onError: (Object error) {
          if (_epoch == epoch) _handleError(error);
        },
        onDone: () {
          if (_epoch == epoch) _handleDone();
        },
        cancelOnError: true,
      );

      // 连接成功后立即发送一条心跳
      _sendHeartbeat();

      // 启动心跳检测
      _startHeartbeat();
    } catch (e) {
      if (_epoch != epoch || !_shouldReconnect) return;
      if (e is SocketException || e is TimeoutException ||
          e is HandshakeException || e is WebSocketException) {
        AppConfig.routes.failed(Uri.parse(target));
      }
      _handleError(e);
    }
  }

  // Application heartbeats alone never notice a half-open TCP connection.
  // Game grants depend on this socket; bound the wait during online play.
  bool _gameWatchdog = false;
  Duration get _transportPing => Duration(seconds: _gameWatchdog ? 6 : 15);

  void resumeConnection() {
    if (!isConnected) {
      reconnectNow();
      return;
    }
    // A still-open local socket can have lost its peer during suspension.
    _sendHeartbeat();
  }

  void setGameWatchdog(bool enabled) {
    if (enabled == _gameWatchdog) return;
    _gameWatchdog = enabled;
    if (_socket?.readyState == WebSocket.open) {
      _socket!.pingInterval = _transportPing;
    }
  }

  final _grants = <int, Completer<String?>>{};
  int _grantId = 0;
  String? get gameEndpoint {
    final uri = Uri.tryParse(AppConfig.requestUrl(_url ?? ''));
    if (uri == null || !uri.path.endsWith('/api/chat')) return null;
    return uri
        .replace(
          path: uri.path.replaceFirst(RegExp(r'/chat$'), '/game'),
          query: '',
        )
        .toString();
  }

  Future<String?> grantForGame(String lane) async {
    final id = ++_grantId;
    final result = Completer<String?>();
    _grants[id] = result;
    try {
      if (!send({'type': 'gameGrant', 'lane': lane, 'id': id})) return null;
      return await result.future.timeout(
        const Duration(seconds: 4),
        onTimeout: () => null,
      );
    } finally {
      _grants.remove(id);
    }
  }

  /// 发送消息
  bool send(dynamic message) {
    if (!isConnected) {
      if (kDebugMode) {
        print('WebSocket is not connected');
      }
      return false;
    }

    try {
      if (message is String) {
        _socket!.add(message);
      } else {
        _socket!.add(json.encode(message));
      }
      return true;
    } catch (e) {
      _handleError(e);
      return false;
    }
  }

  String _gameOwner = '', _playingGame = '';

  /// Send transitions immediately. Reconnects and normal pings renew the same
  /// state without creating a separate timer or touching the game stream.
  void setPlayingGame(String owner, String gameId) {
    final current = GlobalUtil().userName;
    final id = owner.isNotEmpty && owner == current ? gameId : '';
    final account = id.isEmpty ? '' : owner;
    if (_gameOwner == account && _playingGame == id) return;
    _gameOwner = account;
    _playingGame = id;
    _sendHeartbeat();
  }

  /// 发送心跳包
  void _sendHeartbeat() {
    try {
      if (isConnected) {
        final user = GlobalUtil().userName ?? '';
        _socket!.add(
          json.encode({
            'type': 'ping',
            'userName': user,
            if (_gameOwner == user && _playingGame.isNotEmpty)
              'playingGame': _playingGame,
          }),
        );
      }
    } catch (e) {
      _handleError(e);
    }
  }

  /// 启动心跳检测
  void _startHeartbeat() {
    _stopHeartbeat();
    _heartbeatTimer = Timer.periodic(_heartbeatInterval, (timer) {
      _sendHeartbeat();
    });
  }

  /// 停止心跳检测
  void _stopHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
  }

  /// 处理接收到的消息
  void _handleMessage(dynamic message) {
    try {
      dynamic data = message;
      if (message is String) {
        data = json.decode(message);
      }

      if (data is Map && data['type'] == 'gameGrant') {
        final result = _grants.remove(data['id']);
        if (result != null && data['grant'] is String) {
          result.complete(data['grant']);
        }
        return;
      }
      final listeners = data is Map && data['type'] == 'arenaFrame'
          ? _arenaFrameListeners
          : _onMessageReceivedListeners;
      for (final listener in List.of(listeners)) {
        try {
          listener(data);
        } catch (e) {
          if (kDebugMode) {
            print('消息监听器执行错误: $e');
          }
        }
      }
    } catch (e) {
      _handleError(e);
    }
  }

  /// 处理错误
  void _handleError(Object error) {
    if (kDebugMode) {
      print('WebSocket error: $error');
    }

    _setStatus(WebSocketStatus.error);
    if (_shouldReconnect) {
      AppConnectionMonitor.instance.reportRealtimeUnavailable();
    }
    for (final listener in List.of(_errorListeners)) {
      listener(error);
    }
    if (_shouldReconnect) {
      _attemptReconnect();
    }
  }

  /// 处理连接关闭
  void _handleDone() {
    if (kDebugMode) {
      print('WebSocket connection closed');
    }

    _setStatus(WebSocketStatus.disconnected);
    if (_shouldReconnect) {
      AppConnectionMonitor.instance.reportRealtimeUnavailable();
      _attemptReconnect();
    }
  }

  /// 尝试重连
  void _attemptReconnect() {
    if (!_shouldReconnect || _reconnectTimer?.isActive == true) {
      return;
    }
    if (_maxReconnectAttempts != null &&
        _reconnectAttempts >= _maxReconnectAttempts!) {
      if (kDebugMode) {
        print('Max reconnect attempts reached');
      }
      return;
    }

    _stopReconnectTimer();
    _setStatus(WebSocketStatus.reconnecting);

    final delay = reconnectDelayForAttempt(
      _reconnectAttempts,
      baseDelay: _reconnectDelay,
      jitter: math.Random().nextDouble(),
    );
    _reconnectTimer = Timer(delay, () {
      _reconnectAttempts++;
      if (kDebugMode) {
        print(
          'Attempting to reconnect ($_reconnectAttempts/${_maxReconnectAttempts ?? 'unlimited'})...',
        );
      }
      _connect();
    });
  }

  @visibleForTesting
  static Duration reconnectDelayForAttempt(
    int attempt, {
    Duration baseDelay = const Duration(seconds: 2),
    Duration maximumDelay = const Duration(seconds: 30),
    double jitter = 1.0,
  }) {
    final exponent = attempt.clamp(0, 10);
    final milliseconds = baseDelay.inMilliseconds * (1 << exponent);
    // Spread retries even at the cap after a simultaneous disconnect.
    final capped = milliseconds.clamp(0, maximumDelay.inMilliseconds);
    final factor = 0.75 + 0.25 * jitter.clamp(0.0, 1.0);
    return Duration(milliseconds: (capped * factor).round());
  }

  void reconnectNow() {
    if (!_shouldReconnect ||
        _url == null ||
        _status == WebSocketStatus.connected ||
        _status == WebSocketStatus.connecting) {
      return;
    }
    _stopReconnectTimer();
    unawaited(_connect());
  }

  /// 停止重连计时器
  void _stopReconnectTimer() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
  }

  /// 断开连接
  void disconnect() {
    _epoch++;
    _shouldReconnect = false;
    _gameWatchdog = false;
    _stopHeartbeat();
    _stopReconnectTimer();
    _socket?.close();
    _socket = null;
    _setStatus(WebSocketStatus.disconnected);
    AppConnectionMonitor.instance.expectRealtimeConnection(false);
  }

  /// 重置WebSocket
  void reset() {
    _playingGame = _gameOwner = '';
    disconnect();
    clearMessageListeners();
    _statusListeners.clear();
    _errorListeners.clear();
    _url = null;
    _reconnectAttempts = 0;
    _maxReconnectAttempts = null;
    _reconnectDelay = const Duration(seconds: 2);
    _heartbeatInterval = const Duration(seconds: 15);
  }

  /// 更新连接状态
  void _setStatus(WebSocketStatus newStatus) {
    if (_status != newStatus) {
      _status = newStatus;
      for (final listener in List.of(_statusListeners)) {
        listener(newStatus);
      }
    }
  }
}

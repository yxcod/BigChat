import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../utils/WebSocketManager.dart';
import '../../utils/gloabl.dart';
import 'game_room.dart';
import 'game_runtime.dart';

class GameSession extends ChangeNotifier {
  static final current = GameSession._();
  GameSession._();
  BuiltInGame? game;
  GameRoom? room;
  String owner = '', notice = '';
  bool visible = false, loading = false, sending = false;
  GameRuntime? runtime;
  Timer? _refresh;
  WebSocketMessageSubscription? _updates;
  WebSocketStatusSubscription? _connection;
  int _generation = 0;
  bool _syncing = false;
  bool get active => game != null;
  bool get online => room != null;

  void start(BuiltInGame chosen, {GameRoom? joined, String mode = 'solo'}) {
    clear();
    owner = GlobalUtil().userName ?? '';
    game = chosen;
    room = joined;
    if (joined != null) {
      _updates = WebSocketManager().addMessageListener((e) {
        if (e is Map && e['type'] == 'gameUpdate' && e['room'] is GameData) {
          _accept(GameRoom(e['room']));
        }
      });
      _connection = WebSocketManager().addStatusListener((s) {
        if (s == WebSocketStatus.connected) {
          unawaited(sync());
        } else if (active) {
          notice = '连接中断，重连后会恢复棋局';
          notifyListeners();
        }
      });
      _refresh = Timer.periodic(const Duration(seconds: 20), (_) => sync());
      _accept(joined, force: true);
      unawaited(sync());
    } else {
      unawaited(_open(mode));
    }
    notifyListeners();
  }

  void setVisible(bool value) {
    visible = value;
    runtime?.setVisible(value);
    notifyListeners();
  }

  Future<void> _open(String mode) async {
    if (runtime != null || game == null) return;
    final engine = GameRuntime(
      game!,
      mode,
      (action) =>
          command('action', {'action': action, 'revision': room?.revision}),
      (op, fields) => command(op, {...fields, 'revision': room?.revision}),
    );
    runtime = engine;
    loading = true;
    engine.update(_boardState);
    try {
      await engine.open();
    } catch (_) {
      if (runtime == engine) {
        notice = '棋盘加载失败，请重试';
        engine.dispose();
        runtime = null;
      }
    }
    if (runtime == engine || runtime == null) {
      loading = false;
      notifyListeners();
    }
  }

  GameData? get _boardState {
    final activeRoom = room;
    return activeRoom == null
        ? null
        : {
            ...activeRoom.state,
            'seat': activeRoom.players.indexWhere((p) => p['user'] == owner),
          };
  }

  void retryBoard() => _open(online ? 'online' : 'solo');
  void _accept(GameRoom next, {bool force = false}) {
    if (next.id != room?.id || next.revision < (room?.revision ?? 0)) return;
    if (!force && next.revision == room?.revision && notice.isEmpty) return;
    room = next;
    notice = '';
    if (next.phase == 'playing' || next.phase == 'finished') {
      if (runtime == null) unawaited(_open('online'));
      runtime?.update(_boardState);
    }
    notifyListeners();
  }

  Future<void> sync() async {
    final id = room?.id;
    if (id == null || _syncing || room?.phase == 'closed') return;
    final generation = _generation;
    _syncing = true;
    try {
      final next = await GameRoomClient.request('sync', {'roomId': id});
      if (generation == _generation) _accept(next, force: true);
    } on GameError catch (e) {
      if (generation != _generation) return;
      if (e.code == 'expired' || e.code == 'not_member') {
        room = GameRoom({...room!.data, 'phase': 'closed'});
      }
      notice = e.toString();
      notifyListeners();
    } finally {
      if (generation == _generation) _syncing = false;
    }
  }

  Future<bool> command(String op, [GameData fields = const {}]) async {
    final id = room?.id;
    if (sending || id == null) return false;
    final generation = _generation;
    sending = true;
    notifyListeners();
    try {
      final response = await GameRoomClient.request(op, {
        'roomId': id,
        ...fields,
      });
      if (_generation != generation) return false;
      _accept(response);
      return true;
    } on GameError catch (e) {
      if (_generation != generation) return false;
      if (e.code == 'stale') await sync();
      notice = e.toString();
      return false;
    } finally {
      if (_generation == generation) {
        sending = false;
        notifyListeners();
      }
    }
  }

  void clear() {
    ++_generation;
    _refresh?.cancel();
    _updates?.cancel();
    _connection?.cancel();
    runtime?.dispose();
    runtime = null;
    owner = '';
    game = null;
    room = null;
    visible = false;
    loading = false;
    sending = false;
    _syncing = false;
    notice = '';
    notifyListeners();
  }
}

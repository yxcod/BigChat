import '../../core/config/refresh_intervals.dart';
import 'game_transport.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../utils/WebSocketManager.dart';
import '../../utils/gloabl.dart';
import '../../api/getInfoAPI.dart';
import '../privacy/application/privacy_settings_service.dart';
import '../user_space/data/user_space_repository.dart';
import 'game_history.dart';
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
  StreamSubscription<GameData>? _roomEvents;
  WebSocketMessageSubscription? _updates;
  WebSocketMessageSubscription? _arenaFrames;
  final _frameAge = Stopwatch();
  int _lastFrameTick = -1;
  WebSocketStatusSubscription? _connection;
  int _generation = 0;
  bool _syncing = false;
  bool get active => game != null;
  bool get online => room != null;

  final _profiles = <String, ({String name, String avatar})>{};
  GameData? preview;
  bool unread = false, _reading = false;
  Timer? _previewTimer;

  ({String name, String avatar}) profile(String user) {
    final mine = user == owner;
    final global = GlobalUtil();
    final friend = global.getFriendInfoByUserName(user);
    final cached = _profiles[user];
    final name =
        cached?.name ??
        (mine ? global.userInfoModel.nickName : friend.nickName) ??
        '';
    final avatar =
        cached?.avatar ??
        (mine ? global.userInfoModel.avatar : friend.avatar) ??
        '';
    return (
      name: name.trim().isEmpty
          ? (mine
                ? '我'
                : game?.id == 'mahjong'
                ? '牌友'
                : game?.id == 'arena'
                ? '对手'
                : '棋友')
          : name.trim(),
      avatar: avatar.trim(),
    );
  }

  Future<void> _loadProfile(String user) async {
    if (user.isEmpty ||
        user == owner ||
        _profiles.containsKey(user) ||
        GlobalUtil().token == null) {
      return;
    }
    final generation = _generation;
    final cached = profile(user);
    _profiles[user] = cached;
    try {
      final info = await getUserInfoApi(user);
      if (_generation != generation) return;
      _profiles[user] = (
        name: (info.nickName ?? '').trim().isEmpty
            ? cached.name
            : info.nickName!,
        avatar: info.avatar ?? cached.avatar,
      );
      _updatePlayers();
      notifyListeners();
    } catch (_) {
      if (_generation == generation) _profiles.remove(user);
    }
  }

  void readingChat(bool value) {
    _reading = value;
    if (value) {
      preview = null;
      _updatePlayers();
      unread = false;
      _previewTimer?.cancel();
      notifyListeners();
    }
  }

  void _expirePreview() {
    _previewTimer?.cancel();
    if (!visible || preview == null) return;
    _previewTimer = Timer(const Duration(seconds: 6), () {
      preview = null;
      _updatePlayers();
      notifyListeners();
    });
  }

  bool _private = false;

  bool _played = false;
  bool _foreground = true;

  void setForeground(bool value) {
    _foreground = value;
    _publishActivity();
  }

  void _publishActivity() {
    if (owner.isEmpty) return;
    final playing =
        _played &&
        visible &&
        _foreground &&
        (room == null || room?.phase == 'playing') &&
        _canShareActivity;
    WebSocketManager().setPlayingGame(owner, playing ? game!.id : '');
  }

  bool get _canShareActivity =>
      !_private &&
      !PrivacySettingsService.instance.enabled &&
      owner.isNotEmpty &&
      owner == GlobalUtil().userName;

  bool get _canRecord => _canShareActivity && game?.supportsHistory == true;

  Future<void> _recordPlayed(String user, String id) async {
    try {
      await ServerUserSpaceRepository().recordGame(user, id);
    } catch (_) {
      // Activity is optional, including on servers predating this endpoint.
    }
  }

  Future<void> _saveRecord(GameRecord? record) async {
    if (record == null) return;
    final generation = _generation;
    final saved = await GameHistory.instance.add(owner, game!, record);
    if (!saved && _generation == generation) {
      notice = '本机战绩保存失败';
      notifyListeners();
    }
  }

  void _localResult(String id, GameData event) {
    if (online || !_canRecord) return;
    if (event['type'] == 'matchReopened') {
      unawaited(GameHistory.instance.reopen(owner, game!, id));
    } else {
      unawaited(_saveRecord(GameRecord.offline(game!, id, event)));
    }
  }

  void start(
    BuiltInGame chosen, {
    GameRoom? joined,
    String mode = 'solo',
    bool privateInvite = false,
  }) {
    clear();
    owner = GlobalUtil().userName ?? '';
    _private = privateInvite || PrivacySettingsService.instance.enabled;
    PrivacySettingsService.instance.addListener(_publishActivity);
    game = chosen;
    room = joined;
    if (joined != null) {
      if (chosen.id == 'arena') {
        _arenaFrames = WebSocketManager().addArenaFrameListener((e) {
          if (e is! GameData ||
              e['roomId'] != room?.id ||
              room?.phase != 'playing') {
            return;
          }
          final state = e['state'];
          if (state is! GameData ||
              state['tick'] is! int ||
              (state['fightersV1'] ?? state['fighters']) is! List) {
            return;
          }
          final tick = state['tick'] as int;
          if (tick <= _lastFrameTick) return;
          _lastFrameTick = tick;
          _frameAge
            ..reset()
            ..start();
          runtime?.update({...state, 'seat': _seat, 'serverMs': e['serverMs']});
        });
      }
      GameTransport.current.start(owner);
      void receive(dynamic e) {
        if (e is Map && e['type'] == 'gameUpdate' && e['room'] is GameData) {
          _accept(GameRoom(e['room']));
        }
      }

      _updates = WebSocketManager().addMessageListener(receive);
      _roomEvents = GameTransport.current.events.listen((e) {
        if (e['type'] == 'gameBound') {
          unawaited(sync());
        } else {
          receive(e);
        }
      });
      _connection = WebSocketManager().addStatusListener((s) {
        if (s == WebSocketStatus.connected) {
          unawaited(sync());
        } else if (active && room?.readOnly != true) {
          _frameAge.stop();
          notice = '连接中断，重连后会恢复对局';
          notifyListeners();
        }
      });
      _refresh = Timer.periodic(Duration(seconds: chosen.landscape ? 3 : 20), (
        _,
      ) {
        // Fresh push frames already carry the entire fight. Still pull a full
        // snapshot if the stream stalls or a connection needs recovery.
        if (_frameAge.isRunning &&
            _frameAge.elapsedMilliseconds < 1500 &&
            room?.phase == 'playing' &&
            notice.isEmpty) {
          return;
        }
        if (room?.readOnly != true) unawaited(sync());
      });
      _accept(joined, force: true);
      unawaited(sync());
    } else {
      unawaited(_open(mode));
    }
    notifyListeners();
  }

  void setVisible(bool value) {
    visible = value;
    _publishActivity();
    RefreshIntervals.playingOnline = visible && room?.phase == 'playing';
    _expirePreview();
    if (value) _updatePlayers();
    runtime?.setVisible(value);
    notifyListeners();
  }

  Future<void> _open(String mode) async {
    if (runtime != null || game == null) return;
    final engine = GameRuntime(
      game!,
      mode,
      (action) {
        if (game?.id == 'arena') {
          if (room?.phase == 'playing' && WebSocketManager().isConnected) {
            WebSocketManager().send({
              'type': 'arenaInput',
              'roomId': room!.id,
              'keys': action['keys'],
              if (action['seq'] != null) 'seq': action['seq'],
              if (action['at'] != null) 'at': action['at'],
            });
          }
          return;
        }
        unawaited(
          command('action', {'action': action, 'revision': room?.revision}),
        );
      },
      (op, fields) => command(op, {...fields, 'revision': room?.revision}),
      arenaRoomId: room?.id,
      onLocalResult: _localResult,
      streamInfo: () async {
        final id = room?.id;
        if (id == null || room?.phase != 'playing') return null;
        final info = await GameTransport.current.connection('stream');
        if (info == null || room?.id != id || room?.phase != 'playing') {
          return null;
        }
        return {...info, 'roomId': id, 'seat': _seat};
      },
      onReady: () {
        if ((room == null || room?.phase == 'playing') && _canShareActivity) {
          _played = true;
          _publishActivity();
        }
      },
      onStreamFrame: () {
        _frameAge
          ..reset()
          ..start();
      },
    );
    runtime = engine;
    if (game?.id == 'arena' || game?.id == 'bug_hunter') {
      engine.setVisible(visible);
    }
    _updatePlayers();
    loading = true;
    engine.update(_boardState);
    try {
      await engine.open();
    } catch (_) {
      if (runtime == engine) {
        notice = '游戏加载失败，请重试';
        engine.dispose();
        runtime = null;
      }
    }
    if (runtime == engine || runtime == null) {
      loading = false;
      notifyListeners();
    }
  }

  int get _seat => room?.players.indexWhere((p) => p['user'] == owner) ?? 0;

  void _updatePlayers() {
    if (game?.id == 'arena' && room != null) {
      final line = preview;
      runtime?.arenaProfiles([
        for (final p in room!.players) profile(p['user']).name,
      ], line == null ? '' : "${profile(line['user']).name}  ${line['text']}");
    }
    runtime?.players?.update(owner, room, profile);
  }

  GameData? get _boardState {
    final activeRoom = room;
    return activeRoom == null
        ? null
        : {
            ...activeRoom.state,
            if (activeRoom.closed) ...{
              'closed': true,
              'undo': null,
              'undoResult': null,
            },
            'seat': _seat,
          };
  }

  void retryBoard() => _open(online ? 'online' : 'solo');
  void _accept(GameRoom next, {bool force = false}) {
    if (next.id != room?.id || next.revision < (room?.revision ?? 0)) return;
    if (!force && next.revision == room?.revision && notice.isEmpty) return;
    final previous = room!;
    if (!_reading) {
      final message = next.incomingSince(previous, owner);
      if (message != null) {
        preview = message;
        unread = true;
        _expirePreview();
      }
    }
    room = next;
    if (previous.phase != next.phase) _publishActivity();
    RefreshIntervals.playingOnline = visible && next.phase == 'playing';
    if (next.readOnly) GameTransport.current.stop();
    notice = '';
    for (final player in next.players) {
      unawaited(_loadProfile(player['user']));
    }
    // A sync of a previously finished room must not create a new result.
    if (!previous.readOnly &&
        next.readOnly &&
        _canRecord &&
        next.data['game'] == game?.id) {
      unawaited(
        _saveRecord(
          GameRecord.online(next, owner, (user) => profile(user).name),
        ),
      );
    }
    if (next.hasBoard) {
      if (runtime == null) unawaited(_open('online'));
      runtime?.update(_boardState);
      _updatePlayers();
    }
    notifyListeners();
  }

  Future<void> sync() async {
    final id = room?.id;
    if (id == null || _syncing || room?.phase == 'closed') return;
    final generation = _generation;
    _syncing = true;
    try {
      final next = await GameRoomClient.request('sync', {
        'roomId': id,
        if (game?.id == 'arena') ...{
          'arenaStream': 1,
          'rollback': 1,
          ...GameRoomClient.arenaCapabilities,
        },
      });
      if (generation == _generation) _accept(next, force: true);
    } on GameError catch (e) {
      if (generation != _generation) return;
      if (e.code == 'expired' || e.code == 'not_member') {
        _accept(GameRoom({...room!.data, 'phase': 'closed'}), force: true);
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
        if (game?.id == 'arena' && (op == 'ready' || op == 'fighter'))
          ...GameRoomClient.arenaCapabilities,
        if (game?.id == 'arena' && op == 'ready') ...{
          'arenaStream': 1,
          'rollback': 1,
        },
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
    PrivacySettingsService.instance.removeListener(_publishActivity);
    if (owner.isNotEmpty) WebSocketManager().setPlayingGame(owner, '');
    _foreground = true;
    ++_generation;
    _profiles.clear();
    _previewTimer?.cancel();
    preview = null;
    unread = false;
    _reading = false;
    _refresh?.cancel();
    _updates?.cancel();
    _roomEvents?.cancel();
    GameTransport.current.stop();
    RefreshIntervals.playingOnline = false;
    _arenaFrames?.cancel();
    _arenaFrames = null;
    _frameAge.stop();
    _lastFrameTick = -1;
    _connection?.cancel();
    runtime?.dispose();
    runtime = null;
    // Never add profile traffic to an active match or count a lobby visit.
    if (_played && game != null && _canShareActivity) {
      unawaited(_recordPlayed(owner, game!.id));
    }
    _played = false;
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

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../utils/gloabl.dart';
import '../../utils/http.dart';
import '../../utils/storageUtil.dart';
import 'game_room.dart';

enum MatchMode {
  online('联网'),
  solo('人机'),
  local('同机');

  const MatchMode(this.label);
  final String label;
}

enum MatchOutcome { win, loss, draw, interrupted }

/// Only retain the public result. Never serialize a room, chat, or player account.
class GameRecord {
  const GameRecord._({
    required this.id,
    required this.endedAt,
    required this.mode,
    required this.outcome,
    required this.opponent,
    required this.mine,
    required this.rival,
    required this.detail,
    required this.score,
  });

  final String id, opponent, mine, rival, detail, score;
  final DateTime endedAt;
  final MatchMode mode;
  final MatchOutcome outcome;

  String get verdict => switch (outcome) {
    MatchOutcome.win => mode == MatchMode.local ? '$mine胜' : '胜利',
    MatchOutcome.loss => mode == MatchMode.local ? '$rival胜' : '失利',
    MatchOutcome.draw => '平局',
    MatchOutcome.interrupted => '中断',
  };

  static GameRecord? online(
    GameRoom room,
    String owner,
    String Function(String) nickname,
  ) {
    final game = BuiltInGame.catalog[room.data['game']];
    if (game == null ||
        !game.supportsHistory ||
        !room.readOnly ||
        !room.hasBoard ||
        room.players.length != 2 ||
        owner.isEmpty) {
      return null;
    }
    final seat = room.players.indexWhere((p) => p['user'] == owner);
    if (seat < 0) return null;
    final other = room.players[1 - seat]['user'];
    if (other is! String || other.isEmpty || other == owner) return null;
    // Expiry / failed sync can also close the UI. Only log an actual departure.
    if (room.closed &&
        (room.state['started'] != true ||
            (room.departed != other && room.departed != owner))) {
      return null;
    }
    return _result(
      game: game,
      id: room.id,
      mode: MatchMode.online,
      opponent: nickname(other),
      seat: seat,
      state: room.state,
      departure: room.closed ? (room.departed == owner ? '我方离场' : '对方离场') : '',
      fighters: [for (final p in room.players) p['fighter']],
    );
  }

  static GameRecord? offline(BuiltInGame game, String id, GameData event) {
    if (!game.supportsHistory ||
        !const {'solo', 'local'}.contains(event['mode']) ||
        !const {-1, 0, 1}.contains(event['winnerSeat'])) {
      return null;
    }
    final local = event['mode'] == 'local';
    if (local && game.id == 'arena') return null;
    final levels = switch (game.id) {
      'arena' => const ['轻松', '标准', '挑战'],
      'xiangqi' => const ['入门', '进阶', '高手'],
      _ => const ['入门', '标准', '高手'],
    };
    final level = event['level'];
    final difficulty = level is int && level >= 0 && level < levels.length
        ? ' · ${levels[level]}'
        : '';
    return _result(
      game: game,
      id: id,
      mode: local ? MatchMode.local : MatchMode.solo,
      opponent: local ? '同机双人' : '电脑$difficulty',
      seat: 0,
      state: event,
      fighters: event['fighters'] is List ? event['fighters'] : const [],
    );
  }

  static GameRecord? _result({
    required BuiltInGame game,
    required String id,
    required MatchMode mode,
    required String opponent,
    required int seat,
    required GameData state,
    required List fighters,
    String departure = '',
  }) {
    final winner = state['winnerSeat'];
    final arena = game.id == 'arena';
    if (arena && winner == null ||
        winner != null && !const {-1, 0, 1}.contains(winner)) {
      return null;
    }
    final outcome = winner == 0 || winner == 1
        ? (seat == winner ? MatchOutcome.win : MatchOutcome.loss)
        : departure.isNotEmpty
        ? MatchOutcome.interrupted
        : MatchOutcome.draw;
    final details = <String>[];
    String mine, rival, score = '';
    if (arena) {
      if (fighters.length != 2) return null;
      final a = ArenaFighter.byId(fighters[seat]),
          b = ArenaFighter.byId(fighters[1 - seat]);
      if (a == null || b == null) return null;
      mine = a.title;
      rival = b.title;
      if (state['score'] case [int left, int right]) {
        score = seat == 0 ? '$left : $right' : '$right : $left';
      }
      final tick = state['tick'];
      if (tick is int && tick >= 0) {
        final duration = Duration(seconds: tick ~/ 60);
        details.add(
          '${duration.inMinutes}分${(duration.inSeconds % 60).toString().padLeft(2, '0')}秒',
        );
      }
    } else {
      final sides = game.id == 'gomoku'
          ? const ['黑方', '白方']
          : const ['红方', '黑方'];
      mine = sides[seat];
      rival = sides[1 - seat];
      final moves = state['moves'];
      final count = moves is List ? moves.length : state['moveCount'];
      if (departure.isEmpty && (count is! int || count <= 0)) return null;
      if (game.id == 'gomoku' && state['size'] is int) {
        details.add("${state['size']} 路");
      }
      details.add('${count ?? 0} 手');
      if (departure.isEmpty) {
        final ending = game.id == 'gomoku'
            ? (outcome == MatchOutcome.draw ? '棋盘已满' : '五子连珠')
            : const {
                'mate': '将死',
                'stalemate': '困毙',
                'perpetual': '长将判负',
                'repetition': '重复局面',
                'quiet': '六十回合未吃子',
              }[state['ending']];
        if (ending != null) details.add(ending);
      }
    }
    if (departure.isNotEmpty) details.add(departure);
    return GameRecord._(
      id: id,
      endedAt: DateTime.now(),
      mode: mode,
      outcome: outcome,
      opponent: opponent,
      mine: mine,
      rival: rival,
      score: score,
      detail: details.join(' · '),
    );
  }

  GameData toJson() => {
    'id': id,
    'at': endedAt.millisecondsSinceEpoch,
    'mode': mode.name,
    'outcome': outcome.name,
    'opponent': opponent,
    'mine': mine,
    'rival': rival,
    'score': score,
    'detail': detail,
  };

  String encode() => jsonEncode(toJson());

  static GameRecord? decode(Object? raw) {
    try {
      return GameRecord.fromJson(
        (raw is String ? jsonDecode(raw) : raw) as GameData,
      );
    } catch (_) {
      // A single unreadable entry must not obscure the rest of the log.
      return null;
    }
  }

  // Older local and synced records store fighter names instead of IDs.
  static String _roleName(String role) => switch (role) {
    '赤霄' => ArenaFighter.blaze.title,
    '飞岚' => ArenaFighter.jade.title,
    '绯铃' => ArenaFighter.ling.title,
    _ => role,
  };

  factory GameRecord.fromJson(GameData data) => GameRecord._(
    id: data['id'],
    endedAt: DateTime.fromMillisecondsSinceEpoch(data['at']),
    mode: MatchMode.values.byName(data['mode']),
    outcome: MatchOutcome.values.byName(data['outcome']),
    opponent: data['opponent'],
    mine: _roleName(data['mine']),
    rival: _roleName(data['rival']),
    score: data['score'],
    detail: data['detail'],
  );
}

enum HistorySyncStatus { pending, syncing, synced, failed }

// Store the visible log and its outstanding changes in one preference write.
// Only changed records are uploaded, so another device's deletions survive a pull.
class _HistoryCache {
  _HistoryCache(this.rows, this.changed, this.removed);

  final List<GameRecord> rows;
  final Set<String> changed;
  final Set<String> removed;

  static _HistoryCache load(String key) {
    final raw = StorageUtil.getString('game_history_v2_$key');
    if (raw == null) {
      final legacy =
          StorageUtil.getStringList('game_history_v1_$key') ?? const [];
      final rows = legacy
          .map(GameRecord.decode)
          .whereType<GameRecord>()
          .toList();
      return _HistoryCache(rows, {for (final row in rows) row.id}, {});
    }
    // A damaged local cache can still be repaired by pulling the server copy.
    Object? data;
    try {
      data = jsonDecode(raw);
    } on FormatException {
      return _HistoryCache([], {}, {});
    }
    if (data case {
      'rows': List items,
      'changed': List dirty,
      'removed': List deleted,
    }) {
      final rows = items
          .map(GameRecord.decode)
          .whereType<GameRecord>()
          .toList();
      final ids = {for (final row in rows) row.id};
      return _HistoryCache(
        rows,
        dirty.whereType<String>().where(ids.contains).toSet(),
        deleted.whereType<String>().toSet()..removeAll(ids),
      );
    }
    return _HistoryCache([], {}, {});
  }

  Future<bool> save(String key) async {
    final raw = jsonEncode({
      'rows': rows,
      'changed': changed.toList(),
      'removed': removed.toList(),
    });
    final current = 'game_history_v2_$key';
    if (StorageUtil.getString(current) != raw &&
        !await StorageUtil.setString(current, raw)) {
      return false;
    }
    final legacy = 'game_history_v1_$key';
    if (StorageUtil.containsKey(legacy)) await StorageUtil.remove(legacy);
    return true;
  }

  void forget(String id) {
    changed.remove(id);
    removed.add(id);
  }
}

class GameHistory extends ChangeNotifier {
  static final instance = GameHistory._((body) async {
    final response = await HttpUtil().post(
      '/api/games/history/sync',
      data: body,
    );
    return response.data as GameData;
  });

  GameHistory._(this._post);
  @visibleForTesting
  GameHistory.forTesting(Future<GameData> Function(GameData) post)
    : this._(post);

  static const limit = 200;
  final Future<GameData> Function(GameData) _post;
  final _running = <String, Future<void>>{};
  final _status = <String, HistorySyncStatus>{};

  String _key(String owner, BuiltInGame game) =>
      '${game.id}_${Uri.encodeComponent(owner)}';

  HistorySyncStatus status(String owner, BuiltInGame game) =>
      _status[_key(owner, game)] ?? HistorySyncStatus.pending;

  List<GameRecord> read(String owner, BuiltInGame game) {
    if (owner.isEmpty || !game.supportsHistory) return const [];
    return _HistoryCache.load(_key(owner, game)).rows;
  }

  // Serialize local writes only. A slow network must not block new results.
  Future<bool>? _pending;
  Future<bool> _serialize(Future<bool> Function() write) {
    final operation = (_pending ?? Future.value(true))
        .then((_) => write())
        .catchError((Object _) => false);
    _pending = operation;
    operation.then((_) {
      if (identical(_pending, operation)) _pending = null;
    });
    return operation;
  }

  Future<bool> _edit(
    String owner,
    BuiltInGame game,
    bool Function(_HistoryCache) change,
  ) {
    if (owner.isEmpty || !game.supportsHistory) return Future.value(false);
    final key = _key(owner, game);
    return _serialize(() async {
      final cache = _HistoryCache.load(key);
      if (!change(cache)) return true;
      if (!await cache.save(key)) return false;
      if (!_running.containsKey(key)) _status.remove(key);
      notifyListeners();
      unawaited(sync(owner, game));
      return true;
    });
  }

  Future<bool> add(String owner, BuiltInGame game, GameRecord record) =>
      _edit(owner, game, (cache) {
        if (cache.rows.any((e) => e.id == record.id)) return false;
        cache.rows.insert(0, record);
        cache.changed.add(record.id);
        cache.removed.remove(record.id);
        if (cache.rows.length > limit) {
          cache.changed.remove(cache.rows.removeLast().id);
        }
        return true;
      });

  Future<bool> reopen(String owner, BuiltInGame game, String id) =>
      _edit(owner, game, (cache) {
        final length = cache.rows.length;
        cache.rows.removeWhere((e) => e.id == id && e.mode != MatchMode.online);
        if (cache.rows.length == length) return false;
        cache.forget(id);
        return true;
      });

  Future<bool> clear(String owner, BuiltInGame game) =>
      _edit(owner, game, (cache) {
        for (final row in cache.rows) {
          cache.forget(row.id);
        }
        cache.rows.clear();
        return true;
      });

  Future<void> syncAll({bool pendingOnly = false}) async {
    final owner = GlobalUtil().userName ?? '';
    if (owner.isEmpty) return;
    await Future.wait([
      for (final game in BuiltInGame.catalog.values)
        if (game.supportsHistory &&
            (!pendingOnly || status(owner, game) != HistorySyncStatus.synced))
          sync(owner, game),
    ]);
  }

  Future<void> sync(String owner, BuiltInGame game) {
    final token = GlobalUtil().token;
    if (owner.isEmpty ||
        owner != GlobalUtil().userName ||
        token == null ||
        token.isEmpty ||
        !game.supportsHistory) {
      return Future.value();
    }
    final key = _key(owner, game);
    bool current() =>
        GlobalUtil().userName == owner && GlobalUtil().token == token;
    final running = _running[key];
    if (running != null) {
      // A new login for the same account may overlap the previous session.
      return running.then((_) async {
        if (current() && status(owner, game) == HistorySyncStatus.pending) {
          await sync(owner, game);
        }
      });
    }
    final job = Future.microtask(() async {
      try {
        while (current()) {
          final before = StorageUtil.getString('game_history_v2_$key');
          final cache = _HistoryCache.load(key);
          final removed = cache.removed.take(limit).toList();
          final reply = await _post({
            'userName': owner,
            'game': game.id,
            'records': [
              for (final row in cache.rows)
                if (cache.changed.contains(row.id)) row.toJson(),
            ],
            'removed': removed,
          });
          final rows = _snapshot(reply, game, cache.changed, removed);
          var again = false;
          final saved = await _serialize(() async {
            if (!current()) return false;
            // Undo, clear or another result arrived while this request was in
            // flight. Re-send the latest changes instead of replacing them.
            if (StorageUtil.getString('game_history_v2_$key') != before) {
              again = true;
              return true;
            }
            cache.removed.removeAll(removed);
            again = cache.removed.isNotEmpty;
            rows.removeWhere((row) => cache.removed.contains(row.id));
            return _HistoryCache(rows, {}, cache.removed).save(key);
          });
          if (!saved || !again) {
            _status[key] = saved
                ? HistorySyncStatus.synced
                : HistorySyncStatus.failed;
            break;
          }
        }
      } catch (_) {
        // Offline, an older server or a malformed reply: keep the durable queue.
        _status[key] = HistorySyncStatus.failed;
      } finally {
        if (!current()) _status.remove(key);
        _running.remove(key);
        notifyListeners();
      }
    });
    _running[key] = job;
    _status[key] = HistorySyncStatus.syncing;
    notifyListeners();
    return job;
  }

  List<GameRecord> _snapshot(
    GameData reply,
    BuiltInGame game,
    Set<String> changed,
    List<String> removed,
  ) {
    if (reply['code'] != 100 || reply['game'] != game.id) {
      throw const FormatException('Game history sync failed');
    }
    final rows = (reply['records'] as List)
        .cast<GameData>()
        .map(GameRecord.fromJson)
        .toList();
    final ids = {for (final row in rows) row.id};
    if (rows.length > limit ||
        ids.length != rows.length ||
        ids.contains('') ||
        removed.any(ids.contains) ||
        (rows.length < limit && !ids.containsAll(changed))) {
      throw const FormatException('Invalid game history snapshot');
    }
    return rows;
  }
}

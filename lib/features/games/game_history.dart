import 'dart:convert';

import 'package:flutter/foundation.dart';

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

  String encode() => jsonEncode({
    'id': id,
    'at': endedAt.millisecondsSinceEpoch,
    'mode': mode.name,
    'outcome': outcome.name,
    'opponent': opponent,
    'mine': mine,
    'rival': rival,
    'score': score,
    'detail': detail,
  });

  static GameRecord? decode(String raw) {
    try {
      final data = jsonDecode(raw) as GameData;
      return GameRecord._(
        id: data['id'],
        endedAt: DateTime.fromMillisecondsSinceEpoch(data['at']),
        mode: MatchMode.values.byName(data['mode']),
        outcome: MatchOutcome.values.byName(data['outcome']),
        opponent: data['opponent'],
        mine: data['mine'],
        rival: data['rival'],
        score: data['score'],
        detail: data['detail'],
      );
    } catch (_) {
      // A single unreadable entry must not obscure the rest of the log.
      return null;
    }
  }
}

class GameHistory extends ChangeNotifier {
  static final instance = GameHistory._();
  GameHistory._();
  static const limit = 200;

  String _key(String owner, BuiltInGame game) =>
      'game_history_v1_${game.id}_${Uri.encodeComponent(owner)}';

  List<GameRecord> read(String owner, BuiltInGame game) {
    if (owner.isEmpty || !game.supportsHistory) return const [];
    final rows = StorageUtil.getStringList(_key(owner, game)) ?? const [];
    return rows.map(GameRecord.decode).whereType<GameRecord>().toList();
  }

  // A reply, a push and a sync can refer to the same match. Serialize writes
  // including undo and clear so overlapping preference writes never lose a game.
  Future<bool>? _pending;
  Future<bool> _edit(
    String owner,
    BuiltInGame game,
    bool Function(List<GameRecord>) change,
  ) {
    if (owner.isEmpty || !game.supportsHistory) return Future.value(false);
    final operation = (_pending ?? Future.value(true))
        .then((_) async {
          final rows = read(owner, game);
          if (!change(rows)) return true;
          final saved = await StorageUtil.setStringList(
            _key(owner, game),
            rows.take(limit).map((e) => e.encode()).toList(),
          );
          notifyListeners();
          return saved;
        })
        .catchError((Object _) => false);
    _pending = operation;
    operation.then((_) {
      if (identical(_pending, operation)) _pending = null;
    });
    return operation;
  }

  Future<bool> add(String owner, BuiltInGame game, GameRecord record) =>
      _edit(owner, game, (rows) {
        if (rows.any((e) => e.id == record.id)) return false;
        rows.insert(0, record);
        return true;
      });

  Future<bool> reopen(String owner, BuiltInGame game, String id) =>
      _edit(owner, game, (rows) {
        final length = rows.length;
        rows.removeWhere((e) => e.id == id && e.mode != MatchMode.online);
        return rows.length != length;
      });

  Future<bool> clear(String owner, BuiltInGame game) =>
      _edit(owner, game, (rows) {
        rows.clear();
        return true;
      });
}

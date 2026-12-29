import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show listEquals;
import '../../utils/WebSocketManager.dart';
import 'game_transport.dart';

class BuiltInGame {
  final String id, name;
  final IconData icon;
  final String description;
  const BuiltInGame(this.id, this.name, this.icon, {required this.description});
  bool get supportsHistory => const {'arena', 'gomoku', 'xiangqi'}.contains(id);
  bool get landscape => id == 'mahjong' || id == 'arena' || id == 'bug_hunter';
  bool get standalone => id == 'bug_hunter';
  String get venue => switch (id) {
    'arena' => '擂台',
    'mahjong' => '牌桌',
    'bug_hunter' => '战场',
    _ => '棋局',
  };
  static const catalog = {
    'arena': BuiltInGame(
      'arena',
      '全信对决',
      Icons.sports_martial_arts,
      description: '双人格斗 · 实时对战',
    ),
    'mahjong': BuiltInGame(
      'mahjong',
      '全信麻将',
      Icons.style_rounded,
      description: '四人同桌 · 经典无花',
    ),
    'xiangqi': BuiltInGame(
      'xiangqi',
      '中国象棋',
      Icons.circle_outlined,
      description: '双人对弈 · 楚河汉界',
    ),
    'gomoku': BuiltInGame(
      'gomoku',
      '五子棋',
      Icons.grid_on_rounded,
      description: '双人对弈 · 五子连珠',
    ),
    'bug_hunter': BuiltInGame(
      'bug_hunter',
      '消灭 BUG',
      Icons.code_rounded,
      description: '星伴远征 · 弹幕射击',
    ),
  };
}

// This order is the fighter ID in the room protocol and the WebView.
enum ArenaFighter {
  blaze('赤炎', '近身突进'),
  frost('凌霜', '御珠控场'),
  crag('玄岳', '双锤狂暴'),
  jade('燕岚', '双刺疾风'),
  volt('紫电', '雷拳爆发'),
  monk('无忧', '化劲反击'),
  petal('绯音', '范围控制'), // Archived matches only. Fighter IDs are stable.
  mengli('梦璃', '琴音叠印'),
  shen('沈行舟', '醉剑穿影'),
  ling('铃', '双辫连踢'),
  qian('千机', '牵丝控偶');

  const ArenaFighter(this.title, this.style);
  static final playable = List<ArenaFighter>.unmodifiable(
    values.where((hero) => hero != petal),
  );
  final String title, style;
  String get label => '$title · $style';

  static ArenaFighter? byId(Object? id) =>
      id is int && id >= 0 && id < values.length ? values[id] : null;
}

class GameInvite {
  final BuiltInGame game;
  final String roomId;
  final int count, capacity;
  const GameInvite(this.game, this.roomId, this.count, this.capacity);
  String get content =>
      '[游戏邀请] ${game.name}\nbigchat://game/${game.id}/$roomId?players=$count&capacity=$capacity';
  static String preview(String text) {
    if (!text.startsWith('[游戏邀请] ')) return text;
    final invite = parse(text);
    if (invite != null) return '[游戏邀请] ${invite.game.name}';
    // Older clients may have sent a different room URL format.
    final link = text.indexOf('bigchat://game/');
    return link < 0 ? text : text.substring(0, link).trimRight();
  }

  static final _link = RegExp(
    r'^bigchat://game/([a-z0-9_]+)/([a-fA-F0-9-]{32,36})\?players=([0-9]+)&capacity=([0-9]+)$',
  );
  static GameInvite? parse(String text) {
    if (!text.startsWith('[游戏邀请] ')) return null;
    final lines = text.split('\n');
    if (lines.length != 2) return null;
    final match = _link.firstMatch(lines.last);
    if (match == null) return null;
    final game = BuiltInGame.catalog[match[1]];
    final id = match[2]!;
    final count = int.tryParse(match[3]!);
    final capacity = int.tryParse(match[4]!);
    if (game == null ||
        count == null ||
        capacity == null ||
        count < 0 ||
        capacity < 1 ||
        count > capacity) {
      return null;
    }
    return GameInvite(game, id, count, capacity);
  }
}

typedef GameData = Map<String, dynamic>;

class GameRoom {
  GameRoom(this.data)
    : _pickAge = data['pickRemainingMs'] is int ? (Stopwatch()..start()) : null;
  // Keep time while the lobby is minimized. Every fresh room snapshot
  // supplies a new server estimate, independent of device wall clocks.
  final Stopwatch? _pickAge;
  int? get pickRemainingMs {
    if (_pickAge == null) return null;
    return ((data['pickRemainingMs'] as int) - _pickAge.elapsedMilliseconds)
        .clamp(0, 60000);
  }

  final GameData data;
  String get id => data['roomId'];
  String get phase => data['phase'];
  int get revision => data['revision'];
  List get players => data['players'] ?? const [];
  List get chat => data['chat'] ?? const [];
  GameData get state => data['state'] ?? const {};
  bool get closed => phase == 'closed';
  bool get readOnly => closed || phase == 'finished';
  bool get hasBoard =>
      phase == 'playing' ||
      phase == 'finished' ||
      (closed &&
          (state['started'] == true ||
              state['moves'] is List ||
              (state['started'] == null &&
                  players.length == data['capacity'] &&
                  players.every((p) => p['ready'] == true))));
  String? get departed => state['leftBy'] as String?;

  GameData? incomingSince(GameRoom previous, String owner) {
    if (id != previous.id || revision <= previous.revision || chat.isEmpty) {
      return null;
    }
    final latest = chat.last as GameData;
    if (latest['id'] is int) {
      for (final line in chat.reversed) {
        if (line['id'] is! int || line['id'] <= previous.revision) break;
        if (line['user'] != owner) return line as GameData;
      }
      return null;
    }
    // Older servers return a rolling list without message identifiers.
    if (latest['user'] == owner) return null;
    if (previous.chat.length == chat.length &&
        listEquals(
          previous.chat.map((m) => (m['user'], m['text'])).toList(),
          chat.map((m) => (m['user'], m['text'])).toList(),
        )) {
      return null;
    }
    return latest;
  }

  GameInvite get invite => GameInvite(
    BuiltInGame.catalog[data['game']]!,
    id,
    data['count'],
    data['capacity'],
  );
}

class GameError implements Exception {
  final String code;
  const GameError(this.code);
  @override
  String toString() =>
      const {
        'offline': '网络未连接，请稍后重试',
        'timeout': '未收到服务器回复，请检查连接和服务端版本',
        'expired': '房间已失效',
        'full': '房间已满，无法进入',
        'ended': '本局已结束',
        'phase': '当前房间状态不允许此操作',
        'pending': '请先处理当前悔棋申请',
        'not_opponent': '需要对方同意才能悔棋',
        'no_move': '你还没有落子',
        'update_client': '请更新 App 后再加入此规格的棋局',
        'turn': '请等待对方落子',
        'unknown_game': '当前服务器尚未启用这款游戏',
        'illegal_move': '这一步不符合象棋规则',
        'occupied': '这里已有棋子',
        'stale': '对局已更新，请重新操作',
        'not_member': '你已离开房间',
        'busy': '暂时无法创建房间',
        'invalid': '操作无效',
        'delivery': '邀请发送失败，请检查聊天权限',
        'delivery_timeout': '尚未收到发送回执，请到聊天中确认',
      }[code] ??
      '游戏操作失败';
}

class GameRoomClient {
  // Keep the original capability for servers which predate the reach fix.
  static const arenaCapabilities = {
    'arenaHammers': 1,
    'arenaHammerRange': 1,
    'arenaJade': 3,
    'arenaMusic': 2,
    'arenaShen': 2,
    'arenaLing': 1,
    'arenaQian': 1,
    'arenaVolt': 2,
    'arenaMonk': 1,
  };

  static int _serial = 0;
  static Future<GameRoom> request(
    String op, [
    GameData fields = const {},
  ]) async {
    final id = '${DateTime.now().microsecondsSinceEpoch}-${++_serial}';
    final socket = WebSocketManager();
    final result = Completer<GameRoom>();
    void receive(dynamic event) {
      if (event is! Map ||
          event['type'] != 'gameReply' ||
          event['requestId'] != id ||
          result.isCompleted) {
        return;
      }
      if (event['room'] is GameData) {
        result.complete(GameRoom(event['room']));
      } else {
        result.completeError(GameError(event['error'] ?? 'invalid'));
      }
    }

    final sub = socket.addMessageListener(receive);
    final direct = GameTransport.current.events.listen(receive);
    try {
      if (!GameTransport.current.send({
        'type': 'gameRoom',
        'op': op,
        'requestId': id,
        ...fields,
      })) {
        throw const GameError('offline');
      }
      return await result.future.timeout(
        const Duration(seconds: 8),
        onTimeout: () => throw const GameError('timeout'),
      );
    } finally {
      sub.cancel();
      await direct.cancel();
    }
  }
}

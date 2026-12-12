import 'dart:async';
import 'dart:convert';

import 'package:flutter_base/features/games/game_history.dart';
import 'package:flutter_base/features/games/game_room.dart';
import 'package:flutter_base/utils/gloabl.dart';
import 'package:flutter_base/utils/storageUtil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Model the history endpoint separately from device storage, including an
// acknowledged write whose response is lost on the way back to the phone.
class _Server {
  final data = <(String, String), Map<String, GameData>>{};
  final requests = <GameData>[];
  bool dropReply = false;

  Future<GameData> post(GameData body) async {
    requests.add(body);
    final scope = (body['userName'] as String, body['game'] as String);
    final rows = data.putIfAbsent(scope, () => {});
    for (final id in body['removed']) {
      rows.remove(id);
    }
    for (final row in body['records']) {
      rows[row['id']] = row;
    }
    if (dropReply) throw TimeoutException('offline');
    final sorted = rows.values.toList()
      ..sort((a, b) => (b['at'] as int).compareTo(a['at']));
    return {
      'code': 100,
      'game': scope.$2,
      'records': sorted.take(200).toList(),
    };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const owner = 'player';
  final arena = BuiltInGame.catalog['arena']!;
  final gomoku = BuiltInGame.catalog['gomoku']!;
  final chess = BuiltInGame.catalog['xiangqi']!;
  late _Server server;
  late GameHistory history;

  GameRecord result(BuiltInGame game, String id, {int winner = 0}) =>
      GameRecord.offline(game, id, {
        'mode': 'solo',
        'winnerSeat': winner,
        'level': 1,
        'score': [2, 1],
        'fighters': [0, 2],
        'moveCount': 19,
        'size': 15,
      })!;

  Future<void> login(String user) async {
    GlobalUtil().resetSessionState();
    await StorageUtil.saveAuthenticatedSession(userName: user, token: user);
  }

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await StorageUtil.init();
  });
  setUp(() async {
    await StorageUtil.clear();
    await login(owner);
    server = _Server();
    history = GameHistory.forTesting(server.post);
  });
  tearDown(() async {
    GlobalUtil().resetSessionState();
    await StorageUtil.clear();
  });

  test(
    'migrate local logs, erase the phone and restore only this account',
    () async {
      final records = [
        for (final game in [arena, gomoku, chess]) result(game, 'm'),
      ];
      for (final (i, game) in [arena, gomoku, chess].indexed) {
        await StorageUtil.setStringList('game_history_v1_${game.id}_$owner', [
          records[i].encode(),
          'unreadable',
        ]);
        expect(history.read(owner, game).single.id, 'm');
      }
      await history.syncAll();
      expect(
        server.requests.map((q) => q['game']),
        unorderedEquals(['arena', 'gomoku', 'xiangqi']),
      );
      expect(StorageUtil.containsKey('game_history_v1_arena_$owner'), isFalse);
      expect(server.data[(owner, 'arena')]!['m'], records.first.toJson());
      await StorageUtil.clear();
      history = GameHistory.forTesting(server.post);
      await login('other');
      await history.syncAll();
      expect(history.read('other', arena), isEmpty);
      expect(history.read(owner, arena), isEmpty);
      await login(owner);
      await history.syncAll();
      for (final (i, game) in [arena, gomoku, chess].indexed) {
        expect(history.read(owner, game).single.encode(), records[i].encode());
        expect(history.status(owner, game), HistorySyncStatus.synced);
      }
      expect(
        server.requests.skip(3).every((q) => q['records'].isEmpty),
        isTrue,
      );
      final calls = server.requests.length;
      await history.syncAll(pendingOnly: true);
      await history.sync(owner, BuiltInGame.catalog['mahjong']!);
      await history.sync('other', arena);
      expect(server.requests, hasLength(calls));
    },
  );

  test(
    'lost reply survives restart, retries once and never revives cloud deletions',
    () async {
      server.dropReply = true;
      final first = result(arena, 'first');
      expect(await history.add(owner, arena, first), isTrue);
      await history.sync(owner, arena);
      expect(history.status(owner, arena), HistorySyncStatus.failed);
      expect(history.read(owner, arena).single.encode(), first.encode());
      server.dropReply = false;
      history = GameHistory.forTesting(server.post);
      await history.sync(owner, arena);
      expect(server.requests.last['records'], [first.toJson()]);
      expect(history.read(owner, arena), hasLength(1));
      server.data[(owner, 'arena')]!.clear();
      await history.sync(owner, arena);
      expect(server.requests.last['records'], isEmpty);
      expect(history.read(owner, arena), isEmpty);
    },
  );

  test(
    'reopen, settle again and clear offline without deleting another game',
    () async {
      await history.add(owner, chess, result(chess, 'r'));
      await history.add(owner, arena, result(arena, 'r'));
      await history.syncAll();
      await history.reopen(owner, chess, 'r');
      await history.sync(owner, chess);
      expect(server.data[(owner, 'xiangqi')], isEmpty);
      await history.add(owner, chess, result(chess, 'r', winner: 1));
      await history.sync(owner, chess);
      expect(server.data[(owner, 'xiangqi')]!['r']!['outcome'], 'loss');
      await StorageUtil.clearAuthenticatedSession();
      await history.clear(owner, chess);
      expect(history.read(owner, chess), isEmpty);
      expect(server.data[(owner, 'xiangqi')], hasLength(1));
      history = GameHistory.forTesting(server.post);
      await login(owner);
      await history.syncAll();
      expect(history.read(owner, chess), isEmpty);
      expect(server.data[(owner, 'xiangqi')], isEmpty);
      expect(server.data[(owner, 'arena')], hasLength(1));
    },
  );

  test(
    'slow restore cannot overwrite a newer local result or an undo',
    () async {
      final wait = Completer<void>();
      final sent = Completer<void>();
      history = GameHistory.forTesting((body) async {
        final reply = await server.post(body);
        if (!sent.isCompleted) {
          sent.complete();
          await wait.future;
        }
        return reply;
      });
      await history.add(owner, gomoku, result(gomoku, 'first'));
      await sent.future;
      final active = history.sync(owner, gomoku);
      await history.reopen(owner, gomoku, 'first');
      await history.add(owner, gomoku, result(gomoku, 'new'));
      expect(history.read(owner, gomoku).single.id, 'new');
      expect(server.requests, hasLength(1));
      wait.complete();
      await active;
      expect(server.requests, hasLength(2));
      expect(server.requests.last['removed'], ['first']);
      expect(server.data[(owner, 'gomoku')]!.keys, ['new']);
      expect(history.read(owner, gomoku).single.id, 'new');
      expect(history.status(owner, gomoku), HistorySyncStatus.synced);
    },
  );

  test('ignore a late response after switching accounts', () async {
    final wait = Completer<GameData>();
    final sent = Completer<void>();
    history = GameHistory.forTesting((_) {
      sent.complete();
      return wait.future;
    });
    final request = history.sync(owner, arena);
    await sent.future;
    await login('other');
    wait.complete({
      'game': 'arena',
      'code': 100,
      'records': [result(arena, 'm').toJson()],
    });
    await request;
    expect(history.read(owner, arena), isEmpty);
    expect(history.read('other', arena), isEmpty);
  });

  test(
    'bad replies never discard local records or acknowledge missing uploads',
    () async {
      for (final reply in <GameData>[
        {'code': 500},
        {'code': 100, 'game': 'arena', 'records': []},
        {
          'code': 100,
          'game': 'gomoku',
          'records': [{}],
        },
        {'code': 100, 'game': 'gomoku', 'records': []},
      ]) {
        history = GameHistory.forTesting((_) async => reply);
        await history.add(owner, gomoku, result(gomoku, 'waiting'));
        await history.sync(owner, gomoku);
        expect(history.status(owner, gomoku), HistorySyncStatus.failed);
        expect(history.read(owner, gomoku).single.id, 'waiting');
      }
      history = GameHistory.forTesting(server.post);
      await history.sync(owner, gomoku);
      expect(server.data[(owner, 'gomoku')]!.keys, ['waiting']);
    },
  );

  test('a new login can refresh before the previous session returns', () async {
    final wait = Completer<GameData>();
    final sent = Completer<void>();
    history = GameHistory.forTesting((body) async {
      if (!sent.isCompleted) {
        sent.complete();
        return wait.future;
      }
      return server.post(body);
    });
    server.data[(owner, 'arena')] = {'new': result(arena, 'new').toJson()};
    final previous = history.sync(owner, arena);
    await sent.future;
    await StorageUtil.saveAuthenticatedSession(
      userName: owner,
      token: '${owner}2',
    );
    final current = history.sync(owner, arena);
    wait.complete({'game': 'arena', 'code': 100, 'records': []});
    await Future.wait([previous, current]);
    expect(history.read(owner, arena).single.id, 'new');
    expect(history.status(owner, arena), HistorySyncStatus.synced);
  });

  test(
    'batch queued deletions without showing records awaiting deletion',
    () async {
      final ids = List.generate(203, (i) => 'r-$i');
      await StorageUtil.setString(
        'game_history_v2_arena_$owner',
        jsonEncode({'rows': [], 'changed': [], 'removed': ids}),
      );
      server.data[(owner, 'arena')] = {
        'r-201': result(arena, 'r-201').toJson(),
      };
      await history.sync(owner, arena);
      expect(server.requests.map((q) => q['removed'].length), [200, 3]);
      expect(history.status(owner, arena), HistorySyncStatus.synced);
      expect(history.read(owner, arena), isEmpty);
      expect(server.data[(owner, 'arena')], isEmpty);
    },
  );

  test('restore a damaged cache from the last synced copy', () async {
    await history.add(owner, arena, result(arena, 'a'));
    await history.sync(owner, arena);
    await StorageUtil.setString('game_history_v2_arena_$owner', '{');
    expect(history.read(owner, arena), isEmpty);
    await history.sync(owner, arena);
    expect(history.read(owner, arena).single.id, 'a');
  });
}

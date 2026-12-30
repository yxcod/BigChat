import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_base/features/games/game_history.dart';
import 'package:flutter_base/features/games/game_room.dart';
import 'package:flutter_base/features/games/game_session.dart';
import 'package:flutter_base/features/games/game_title_page.dart';
import 'package:flutter_base/features/privacy/application/privacy_settings_service.dart';
import 'package:flutter_base/model/userInfoModel.dart';
import 'package:flutter_base/utils/WebSocketManager.dart';
import 'package:flutter_base/utils/gloabl.dart';
import 'package:flutter_base/utils/storageUtil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final games = BuiltInGame.catalog;
  final arena = games['arena']!,
      chess = games['xiangqi']!,
      gomoku = games['gomoku']!;
  final history = GameHistory.instance;
  const owner = 'test-player';
  const solo = {
    'type': 'matchEnded',
    'mode': 'solo',
    'level': 2,
    'winnerSeat': 1,
    'score': [1, 2],
    'fighters': [2, 5],
    'tick': 3600,
  };
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await StorageUtil.init();
  });
  setUp(() async {
    await StorageUtil.clear();
    GlobalUtil().userName = owner;
  });
  tearDown(() => GlobalUtil().resetSessionState());

  GameRoom room(String game, GameData state, {String phase = 'finished'}) =>
      GameRoom({
        'roomId': 'room-1',
        'game': game,
        'phase': phase,
        'revision': 4,
        'capacity': 2,
        'players': [
          {'user': 'friend-id', 'fighter': 6, 'ready': true},
          {'user': owner, 'fighter': 0, 'ready': true},
        ],
        'state': state,
        'chat': [
          {'text': 'private text'},
        ],
      });
  GameRecord? result(GameRoom r) => GameRecord.online(r, owner, (_) => '小夏');

  test(
    'online result adopts the local seat, with a single row across push and sync',
    () async {
      final r = room('arena', {
        'winnerSeat': 1,
        'score': [1, 2],
        'tick': 7500,
      });
      final entry = result(r)!;
      expect(entry.mine, '赤炎');
      for (final pair in {'赤霄': '赤炎', '飞岚': '燕岚', '绯铃': '铃'}.entries) {
        final old = GameRecord.fromJson({
          ...entry.toJson(),
          'mine': pair.key,
          'rival': pair.key,
          'opponent': pair.key,
        });
        expect(old.mine, pair.value);
        expect(old.rival, pair.value);
        expect(old.opponent, pair.key);
      }
      expect(entry.rival, '绯音');
      expect(entry.opponent, '小夏');
      expect(entry.verdict, '胜利');
      expect(entry.score, '2 : 1');
      expect(entry.detail, '2分05秒');
      expect(entry.encode(), isNot(contains('private text')));
      expect(entry.encode(), isNot(contains('friend-id')));
      expect(GameRecord.online(r, 'visitor', (_) => ''), isNull);
      final other = GameRecord.online(r, 'friend-id', (_) => '玩家')!;
      expect(other.score, '1 : 2');
      expect(other.outcome, MatchOutcome.loss);
      await Future.wait([
        history.add(owner, arena, entry),
        history.add(owner, arena, result(r)!),
        history.add('friend-id', arena, other),
      ]);
      final saved = history.read(owner, arena).single;
      expect(
        saved.endedAt.millisecondsSinceEpoch,
        entry.endedAt.millisecondsSinceEpoch,
      );
      expect(history.read(owner, chess), isEmpty);
      expect(history.read('friend-id', arena).single.verdict, '失利');
      expect(history.read('', arena), isEmpty);
      expect(GameRecord.decode('not JSON'), isNull);
    },
  );

  test(
    'exclude mahjong, waiting, partial rounds, false closure and invalid local events',
    () async {
      expect(result(room('mahjong', {'winnerSeat': 1})), isNull);
      expect(GameRecord.offline(games['mahjong']!, 'm', solo), isNull);
      expect(
        result(
          room('arena', {'winnerSeat': -2, 'roundWinner': 1}, phase: 'playing'),
        ),
        isNull,
      );
      expect(
        result(room('arena', {'winnerSeat': -2, 'roundWinner': 1})),
        isNull,
      );
      expect(result(room('gomoku', {'moves': []}, phase: 'closed')), isNull);
      expect(
        result(
          room('gomoku', {'started': false, 'leftBy': owner}, phase: 'closed'),
        ),
        isNull,
      );
      expect(
        GameRecord.offline(arena, 'a', {...solo, 'mode': 'online'}),
        isNull,
      );
      expect(
        GameRecord.offline(arena, 'a', {
          ...solo,
          'fighters': [ArenaFighter.values.length, 3],
        }),
        isNull,
      );
      expect(
        GameRecord.offline(arena, 'a', {...solo, 'winnerSeat': -2}),
        isNull,
      );
      expect(
        GameRecord.offline(arena, 'a', {...solo, 'winnerSeat': -1})!.verdict,
        '平局',
      );
    },
  );

  test('adjudicated retreat and unscored board departure stay distinct', () {
    final left = result(
      room('arena', {
        'winnerSeat': 0,
        'started': true,
        'leftBy': owner,
        'score': [0, 1],
      }, phase: 'closed'),
    )!;
    expect(left.outcome, MatchOutcome.loss);
    expect(left.detail, '我方离场');
    final interrupted = result(
      room('xiangqi', {
        'started': true,
        'leftBy': 'friend-id',
        'moves': [{}],
      }, phase: 'closed'),
    )!;
    expect(interrupted.outcome, MatchOutcome.interrupted);
    expect(interrupted.detail, '1 手 · 对方离场');
  });

  test(
    'online board results cover draws, seat colors, move counts and endings',
    () {
      final go = result(
        room('gomoku', {
          'winnerSeat': 0,
          'moves': List.filled(13, {}),
          'size': 19,
        }),
      )!;
      expect(go.mine, '白方');
      expect(go.rival, '黑方');
      expect(go.detail, '19 路 · 13 手 · 五子连珠');
      expect(go.verdict, '失利');
      final xq = result(
        room('xiangqi', {'ending': 'repetition', 'moves': List.filled(8, {})}),
      )!;
      expect(xq.mine, '黑方');
      expect(xq.rival, '红方');
      expect(xq.verdict, '平局');
      expect(xq.detail, '8 手 · 重复局面');
    },
  );

  test(
    'undo after settlement retracts that board and replay creates only one replacement',
    () async {
      final a = GameRecord.offline(chess, 'r1', {
        'mode': 'local',
        'moveCount': 43,
        'winnerSeat': 0,
        'ending': 'mate',
      })!;
      final b = GameRecord.offline(chess, 'r1', {
        'mode': 'local',
        'moveCount': 46,
        'winnerSeat': 1,
        'ending': 'stalemate',
      })!;
      final c = GameRecord.offline(chess, 'r2', {
        'mode': 'solo',
        'level': 1,
        'moveCount': 18,
        'winnerSeat': 1,
        'ending': 'mate',
      })!;
      expect(a.verdict, '红方胜');
      expect(b.verdict, '黑方胜');
      await Future.wait([
        history.add(owner, chess, a),
        history.reopen(owner, chess, 'r1'),
        history.add(owner, chess, b),
        history.add(owner, chess, c),
      ]);
      final saved = history.read(owner, chess);
      expect(saved.map((r) => r.verdict), ['失利', '黑方胜']);
      expect(saved.first.opponent, '电脑 · 进阶');
      expect(saved.last.detail, '46 手 · 困毙');
    },
  );

  test(
    'local results reach the signed-in owner only, except for private games',
    () async {
      final session = GameSession.current;
      final privacy = PrivacySettingsService.instance;
      await privacy.setEnabled(true);
      session.start(arena);
      session.runtime!.onLocalResult('private', Map.of(solo));
      session.clear();
      await privacy.setEnabled(false);
      session.start(arena, privateInvite: true);
      session.runtime!.onLocalResult('private-invite', Map.of(solo));
      session.clear();
      session.start(arena);
      session.runtime!.onLocalResult('real', Map.of(solo));
      session.clear();
      await history.reopen(owner, arena, 'missing');
      expect(history.read(owner, arena).single.id, 'real');
    },
  );

  test(
    'newest games survive the retention limit and clearing is scoped',
    () async {
      for (var i = 0; i <= GameHistory.limit; ++i) {
        final row = GameRecord.offline(gomoku, 'game-$i', {
          'mode': 'solo',
          'winnerSeat': 0,
          'size': 13,
          'moveCount': 15,
        })!;
        await history.add(owner, gomoku, row);
      }
      final rows = history.read(owner, gomoku);
      expect(rows, hasLength(GameHistory.limit));
      expect(rows.first.id, 'game-${GameHistory.limit}');
      expect(rows.last.id, 'game-1');
      await history.add('other', gomoku, rows.last);
      await history.add(owner, arena, GameRecord.offline(arena, 'a', solo)!);
      await history.clear(owner, gomoku);
      expect(history.read(owner, gomoku), isEmpty);
      expect(history.read('other', gomoku), hasLength(1));
      expect(history.read(owner, arena), hasLength(1));
    },
  );

  test(
    'a minimized online match gets a single result via WebSocket push and sync',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final socket = WebSocketManager();
      final session = GameSession.current;
      final saved = Completer<void>();
      final peer = Completer<WebSocket>();
      void changed() => saved.complete();
      history.addListener(changed);
      final end = room('arena', {
        'winnerSeat': 1,
        'score': [0, 2],
        'tick': 5940,
      });
      server.transform(WebSocketTransformer()).listen((ws) {
        peer.complete(ws);
        ws.listen((raw) {
          final msg = jsonDecode(raw);
          if (msg['op'] != 'sync') return;
          final response = {...end.data, 'revision': 5};
          ws.add(jsonEncode({'type': 'gameUpdate', 'room': response}));
          ws.add(
            jsonEncode({
              'type': 'gameReply',
              'requestId': msg['requestId'],
              'room': response,
            }),
          );
        });
      });
      addTearDown(() async {
        history.removeListener(changed);
        session.clear();
        socket.reset();
        if (peer.isCompleted) await (await peer.future).close();
        await server.close(force: true);
      });
      GlobalUtil().userInfoModel = UserInfoModel.formJSON({
        'friendListData': [
          {'userName': 'friend-id', 'nickName': '清风'},
        ],
      });
      await socket.connect('ws://127.0.0.1:${server.port}');
      expect(socket.isConnected, isTrue);
      session.start(
        arena,
        joined: room('arena', {'winnerSeat': -2}, phase: 'playing'),
      );
      expect(session.visible, isFalse);
      await saved.future.timeout(const Duration(seconds: 3));
      final row = history.read(owner, arena).single;
      expect(row.opponent, '清风');
      expect(row.verdict, '胜利');
      expect(row.score, '2 : 0');
      expect(row.detail, '1分39秒');
    },
  );

  for (final game in games.values) {
    testWidgets('${game.id} history entry, filters and scoped clearing', (
      tester,
    ) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(
        game.landscape ? const Size(568, 284) : const Size(320, 640),
      );
      if (game.supportsHistory) {
        await history.add(
          owner,
          game,
          result(
            room(game.id, {
              'winnerSeat': 1,
              'moves': List.filled(12, {}),
              'score': [1, 2],
              'tick': 7200,
            }),
          )!,
        );
        await history.add(
          owner,
          game,
          GameRecord.offline(game, 'cpu', {...solo, 'moveCount': 14})!,
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          home: GameTitlePage(game: game, onPlay: (_, _) async {}),
        ),
      );
      await tester.pumpAndSettle();
      final open = find.text('对战记录');
      if (!game.supportsHistory) {
        expect(open, findsNothing);
        expect(find.text('战绩'), findsNothing);
        return;
      }
      await tester.tap(open);
      await tester.pumpAndSettle();
      expect(
        find.text('同机'),
        game.id == 'arena' ? findsNothing : findsOneWidget,
      );
      await tester.tap(find.text('联网'));
      await tester.pumpAndSettle();
      expect(find.text('小夏'), findsOneWidget);
      expect(find.text('胜利'), findsOneWidget);
      expect(find.text('失利'), findsNothing);
      expect(
        find.text('绯音'),
        game.id == 'arena' ? findsOneWidget : findsNothing,
      );
      await tester.tap(find.text('人机'));
      await tester.pumpAndSettle();
      expect(find.text('失利'), findsOneWidget);
      expect(find.text('小夏'), findsNothing);
      await tester.tap(find.byTooltip('清空对战记录'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(history.read(owner, game), hasLength(2));
      await tester.tap(find.byTooltip('清空对战记录'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('清空'));
      await tester.pumpAndSettle();
      expect(find.text('暂无对战记录'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

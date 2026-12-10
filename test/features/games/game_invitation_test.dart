import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_base/features/games/game_title_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_base/features/games/game_room.dart';
import 'package:flutter_base/features/games/game_session.dart';
import 'package:flutter_base/utils/GlobalNavigatorKey.dart';
import 'package:flutter_base/features/games/games_page.dart';
import 'package:flutter_base/features/games/invite_picker.dart';

void main() {
  const room = 'e35dc86c-df47-4176-8a11-a167979e2d10';
  test(
    'chat invitation carries its game and capacity across history reloads',
    () {
      final sent = GameInvite(BuiltInGame.catalog['gomoku']!, room, 2, 4);
      final restored = GameInvite.parse(sent.content)!;
      expect(restored.roomId, room);
      expect(restored.count, 2);
      expect(restored.capacity, 4);
      for (final invalid in [
        sent.content.replaceFirst('bigchat://', 'https://'),
        sent.content.replaceFirst(room, '%ff'),
        sent.content.replaceFirst('players=2', 'players=5'),
        '普通消息',
      ]) {
        expect(GameInvite.parse(invalid), isNull);
      }
    },
  );
  testWidgets(
    'Chinese chess invitation and both title modes use the chess catalog entry',
    (tester) async {
      final chess = BuiltInGame.catalog['xiangqi']!;
      final card = GameInvite(chess, room, 1, 2);
      expect(GameInvite.parse(card.content)?.game, same(chess));
      await tester.pumpWidget(const MaterialApp(home: GamesPage()));
      await tester.tap(find.text('中国象棋'));
      await tester.pumpAndSettle();
      expect(find.text('执红先行，与电脑对弈'), findsOneWidget);
      expect(find.text('多人游戏'), findsOneWidget);
      expect(find.text('黑先白后 · 连成五子获胜'), findsNothing);
    },
  );
  test('interleave groups and friends by recency then by pinyin', () {
    final targets = [
      const InviteTarget('1', '郑同学', false, 0),
      const InviteTarget('2', '阿明', false, 0),
      const InviteTarget('3', '测试群', true, 22),
      const InviteTarget('4', '张三', false, 55),
    ]..sort(InviteTarget.compare);
    expect(targets.map((t) => t.id), ['4', '3', '2', '1']);
  });
  testWidgets(
    'game menu offers solo and online play before opening the board',
    (tester) async {
      await tester.pumpWidget(const MaterialApp(home: GamesPage()));
      expect(find.text('单人游戏'), findsNothing);
      await tester.tap(find.text('五子棋'));
      await tester.pumpAndSettle();
      expect(find.text('单人游戏'), findsOneWidget);
      expect(find.text('多人游戏'), findsOneWidget);
      expect(find.byType(GameTitlePage), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      await tester.tap(find.text('返回游戏列表'));
      await tester.pumpAndSettle();
      expect(find.text('单人游戏'), findsNothing);
      expect(find.byType(GamesPage), findsOneWidget);
    },
  );
  testWidgets(
    'title buttons dispatch once while waiting and fit a short screen',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(568, 320));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final choices = <String>[];
      final pending = Completer<void>();
      await tester.pumpWidget(
        MaterialApp(
          home: GameTitlePage(
            game: BuiltInGame.catalog['gomoku']!,
            onPlay: (_, mode) async {
              choices.add(mode);
              if (mode == 'online') await pending.future;
            },
          ),
        ),
      );
      final solo = find.text('单人游戏'), online = find.text('多人游戏');
      await tester.ensureVisible(solo);
      await tester.tap(solo);
      await tester.pump();
      await tester.ensureVisible(online);
      await tester.tap(online);
      await tester.pump();
      await tester.tap(online);
      await tester.pump();
      expect(choices, ['solo', 'online']);
      pending.complete();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('drag and reopen the same minimized room', (tester) async {
    final session = GameSession.current;
    addTearDown(session.clear);
    final joined = GameRoom({
      'roomId': room,
      'game': 'gomoku',
      'count': 1,
      'capacity': 2,
      'revision': 2,
      'phase': 'waiting',
      'players': [
        {'user': 'host', 'ready': false},
      ],
    });
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: GlobalNavigatorKey.navigatorKey,
        home: const Scaffold(body: Text('首页')),
        builder: (_, child) => Overlay(
          initialEntries: [
            OverlayEntry(
              builder: (_) => Stack(
                children: [
                  Positioned.fill(child: child!),
                  const Positioned.fill(child: GameFloat()),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    session.start(BuiltInGame.catalog['gomoku']!, joined: joined);
    await tester.pumpAndSettle();
    final bubble = find.byTooltip('返回五子棋');
    final initial = tester.getCenter(bubble);
    await tester.drag(bubble, const Offset(-100, 120));
    await tester.pumpAndSettle();
    expect(tester.getCenter(bubble).dx, lessThan(initial.dx));
    await tester.tap(bubble);
    await tester.pumpAndSettle();
    expect(find.text('等待玩家进入'), findsOneWidget);
    expect(find.byType(AppBar), findsNothing);
    await tester.tap(find.byTooltip('收起游戏'));
    await tester.pumpAndSettle();
    expect(find.text('离开棋桌？'), findsOneWidget);
    await tester.tap(find.text('继续对局'));
    await tester.pumpAndSettle();
    expect(session.visible, isTrue);
    await tester.tap(find.byTooltip('收起游戏'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('收起到悬浮窗'));
    await tester.pumpAndSettle();
    expect(bubble, findsOneWidget);
    expect(session.room?.id, room);
    session.clear();
    await tester.pumpAndSettle();
    expect(bubble, findsNothing);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_base/features/games/game_room.dart';
import 'package:flutter_base/features/games/game_title_page.dart';
import 'package:flutter_base/features/games/game_session.dart';
import 'package:flutter_base/features/games/games_page.dart';
import 'package:flutter_base/utils/GlobalNavigatorKey.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'landscape follows the title and table, including float and direct entry',
    (tester) async {
      final s = GameSession.current;
      final messages = <List<dynamic>>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'SystemChrome.setPreferredOrientations') {
          messages.add(call.arguments as List);
        }
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(SystemChannels.platform, null);
        s.clear();
        return tester.binding.setSurfaceSize(null);
      });
      await tester.binding.setSurfaceSize(const Size(568, 320));
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: GlobalNavigatorKey.navigatorKey,
          home: const GamesPage(),
        ),
      );
      const wide = [
        'DeviceOrientation.landscapeLeft',
        'DeviceOrientation.landscapeRight',
      ];
      await tester.tap(find.text('五子棋'));
      await tester.pumpAndSettle();
      GlobalNavigatorKey.navigatorState!.pop();
      await tester.pumpAndSettle();
      expect(messages, isEmpty);
      await tester.tap(find.text('云月麻将'));
      await tester.pumpAndSettle();
      expect(messages, [wide]);
      s.game = BuiltInGame.catalog['mahjong'];
      s.owner = 'me';
      s.room = GameRoom({
        'game': 'mahjong',
        'phase': 'waiting',
        'count': 4,
        'capacity': 4,
        'roomId': 'room',
        'players': [
          for (final name in ['me', 'east', 'north', 'west'])
            {'user': name, 'ready': false},
        ],
      });
      for (var i = 0; i < 2; i++) {
        presentGame();
        await tester.pumpAndSettle();
        expect(messages.last, wide);
        expect(find.text('准备').hitTestable(), findsOneWidget);
        expect(tester.getCenter(find.text('聊天')).dx, greaterThan(510));
        await tester.tap(find.text('聊天'));
        await tester.pumpAndSettle();
        tester.view.viewInsets = FakeViewPadding(
          bottom: 224 * tester.view.devicePixelRatio,
        );
        await tester.pumpAndSettle();
        expect(find.byType(TextField).hitTestable(), findsOneWidget);
        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('返回牌桌'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('离场'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('收起到悬浮窗'));
        await tester.pumpAndSettle();
        expect(s.visible, isFalse);
        expect(s.active, isTrue);
        expect(messages.last, isEmpty);
        expect(tester.takeException(), isNull);
      }
      expect(messages, [wide, [], wide, []]);
    },
  );

  test('mahjong invitation round trips through four-seat chat cards', () {
    final invite = GameInvite(
      BuiltInGame.catalog['mahjong']!,
      'aceda922-ca8c-4eff-8dcc-a92bdf693a21',
      3,
      4,
    );
    final parsed = GameInvite.parse(invite.content)!;
    expect(parsed.game.name, '云月麻将');
    expect(parsed.count, 3);
    expect(parsed.capacity, 4);
  });

  testWidgets('table art, scripts and both modes work on small screens', (
    tester,
  ) async {
    for (final path in [
      'game.html',
      'moon.webp',
      'players.webp',
      'rules.js',
      'tiles.js',
      'table.js',
      'table.css',
    ]) {
      expect(
        (await rootBundle.load('assets/games/mahjong/$path')).lengthInBytes,
        greaterThan(0),
      );
    }
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final size in [const Size(320, 568), const Size(568, 320)]) {
      await tester.binding.setSurfaceSize(size);
      final modes = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: GameTitlePage(
            game: BuiltInGame.catalog['mahjong']!,
            onPlay: (_, mode) async => modes.add(mode),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final title in ['单人游戏', '多人游戏']) {
        await tester.ensureVisible(find.text(title));
        await tester.pumpAndSettle();
        await tester.tap(find.text(title));
        await tester.pumpAndSettle();
      }
      expect(modes, ['solo', 'online']);
      expect(tester.takeException(), isNull);
    }
  });
}

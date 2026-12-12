import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_base/features/games/game_room.dart';
import 'package:flutter_base/features/games/game_session.dart';
import 'package:flutter_base/features/games/game_title_page.dart';
import 'package:flutter_base/features/games/games_page.dart';
import 'package:flutter_base/utils/GlobalNavigatorKey.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final game = BuiltInGame.catalog['arena']!;
  const id = 'c88a0d98-b66f-4fc5-8201-6a9b64b9e2b0';

  test('arena invitation and offline WebView assets are available', () async {
    final invite = GameInvite.parse(GameInvite(game, id, 1, 2).content)!;
    expect(invite.game, game);
    expect(invite.roomId, id);
    expect(invite.capacity, 2);
    expect(game.landscape, isTrue);
    for (final file in [
      'game.html',
      'controls.js',
      'fight.js',
      'netcode.js',
      'rules.js',
      'paint.js',
      'effects.js',
      'arena.css',
      'blaze.webp',
      'frost.webp',
      'crag.webp',
      'jade.webp',
      'volt.webp',
      'tide.webp',
      'petal.webp',
      'stage.webp',
      'cover.webp',
    ]) {
      final bytes = await rootBundle.load('assets/games/arena/$file');
      expect(bytes.lengthInBytes, greaterThan(0), reason: file);
    }
  });

  testWidgets('both arena modes work on a small landscape screen', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(568, 320));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final modes = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: GameTitlePage(
          game: game,
          onPlay: (_, mode) async {
            modes.add(mode);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final label in ['人机对战', '联网对战']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    expect(modes, ['solo', 'online']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('online lobby shows own fighter and opponent before ready', (
    tester,
  ) async {
    final session = GameSession.current;
    await tester.binding.setSurfaceSize(const Size(568, 320));
    addTearDown(() {
      session.clear();
      return tester.binding.setSurfaceSize(null);
    });
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: GlobalNavigatorKey.navigatorKey,
        home: const GamesPage(),
      ),
    );
    session.owner = 'guest';
    session.game = game;
    session.room = GameRoom({
      'game': 'arena',
      'phase': 'waiting',
      'roomId': id,
      'count': 2,
      'capacity': 2,
      'players': [
        {'user': 'host', 'ready': true, 'fighter': 0},
        {'user': 'guest', 'ready': false, 'fighter': 6},
      ],
    });
    presentGame();
    await tester.pumpAndSettle();
    expect(find.text('等待玩家准备'), findsOneWidget);
    expect(find.text('赤霄 · 近身突进'), findsOneWidget);
    final chips = tester.widgetList<ChoiceChip>(find.byType(ChoiceChip));
    expect(chips.length, 7);
    expect(chips.last.selected, isTrue);
    expect(chips.take(6).every((c) => !c.selected), isTrue);
    expect(find.text('绯音 · 范围控制'), findsOneWidget);
    expect(find.text('准备').hitTestable(), findsOneWidget);
    expect(find.text('聊天').hitTestable(), findsOneWidget);
    expect(find.text('悔棋'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_base/features/games/game_room.dart';
import 'package:flutter_base/features/games/game_runtime.dart';
import 'package:flutter_base/features/games/game_session.dart';
import 'package:flutter_base/features/games/game_title_page.dart';
import 'package:flutter_base/features/games/games_page.dart';
import 'package:flutter_base/utils/GlobalNavigatorKey.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final game = BuiltInGame.catalog['arena']!;
  const id = 'c88a0d98-b66f-4fc5-8201-6a9b64b9e2b0';

  test('arena maps rooms to one stable local scene and keeps archived IDs', () {
    expect(ArenaFighter.playable.map((f) => f.index), [
      0,
      1,
      2,
      3,
      4,
      5,
      7,
      8,
      9,
      10,
    ]);
    expect(ArenaFighter.byId(6)?.title, '绯音');
    expect(ArenaFighter.byId(7)?.title, '梦璃');
    final scenes = <int>{
      for (var i = 0; i < 50; i++) GameRuntime.arenaStage('$id-$i'),
    };
    expect(scenes, {0, 1, 2, 3, 4});
    expect(
      GameRuntime.arenaStage(id),
      GameRuntime.arenaStage(String.fromCharCodes(id.codeUnits)),
    );
  });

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
      'crag.js',
      'mengli.js',
      'mengli.webp',
      'phoenix.webp',
      'jade.js',
      'volt.js',
      'qian.js',
      'qian-forms.webp',
      'qian-fx.webp',
      'qian-steps.webp',
      'ling.js',
      'ling-forms.webp',
      'ling-steps.webp',
      'ling-fx.webp',
      'shen.js',
      'shen.webp',
      'pick_shen.webp',
      'face_shen.webp',
      'shen-forms.webp',
      'shen-walk.webp',
      'shen-arts.webp',
      'shen-fx.webp',
      'shen-edge.webp',
      'monk.js',
      'monk.webp',
      'dharma.webp',
      'thunder.webp',
      'volt-poses.webp',
      'volt-steps.webp',
      'numbers.js',
      'sfx_index.js',
      'sfx.js',
      'sfx.wav',
      'paint.js',
      'palette.js',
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
      for (int i = 1; i < 5; i++) 'stage-$i.webp',
      'elements.webp',
      'duel.webp',
      'crowns.webp',
      'solar.webp',
      'strikes.webp',
      'pearl-ice.webp',
      'rime.webp',
      'pearl-poses.webp',
      'cover.webp',
      'pk.webp',
      for (final hero in ArenaFighter.values) ...[
        'face_${hero.name}.webp',
        if (ArenaFighter.playable.contains(hero)) 'pick_${hero.name}.webp',
      ],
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
        {'user': 'guest', 'ready': false, 'fighter': 5},
      ],
    });
    presentGame();
    await tester.pumpAndSettle();
    expect(find.text('选择英雄'), findsOneWidget);
    expect(find.text('已锁定'), findsOneWidget);
    expect(find.text('近身突进'), findsOneWidget);
    expect(find.text('化劲反击'), findsOneWidget);
    expect(tester.getCenter(find.text('化劲反击')).dx, lessThan(284));
    expect(tester.getCenter(find.text('近身突进')).dx, greaterThan(284));
    expect(find.text('锁定英雄').hitTestable(), findsOneWidget);
    expect(find.text('聊天').hitTestable(), findsOneWidget);
    expect(find.text('悔棋'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

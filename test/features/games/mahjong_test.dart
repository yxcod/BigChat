import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_base/features/games/game_room.dart';
import 'package:flutter_base/features/games/game_title_page.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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

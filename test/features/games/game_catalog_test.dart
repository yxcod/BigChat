import 'package:flutter/material.dart';
import 'package:flutter_base/app/theme/app_theme.dart';
import 'package:flutter_base/features/games/game_icon.dart';
import 'package:flutter_base/features/games/game_room.dart';
import 'package:flutter_base/features/games/game_session.dart';
import 'package:flutter_base/features/games/games_page.dart';
import 'package:flutter_base/utils/GlobalNavigatorKey.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'game rows have inset separators and adapt to narrow and short screens',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      for (final size in [
        const Size(393, 780),
        const Size(320, 600),
        const Size(568, 320),
      ]) {
        await tester.binding.setSurfaceSize(size);
        await tester.pumpWidget(
          MaterialApp(
            theme: size.width == 320 ? AppTheme.dark : AppTheme.light,
            home: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(size.width == 320 ? 2 : 1),
                ),
                child: const GamesPage(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byType(GameIcon),
          findsNWidgets(BuiltInGame.catalog.length),
        );
        expect(
          find.byType(Divider),
          findsNWidgets(BuiltInGame.catalog.length - 1),
        );
        expect(find.text('全信对决'), findsOneWidget);
        expect(find.text('全信麻将'), findsOneWidget);
        expect(find.text('进入'), findsNothing);
        expect(
          find.text('全信游戏'),
          size.height == 320 ? findsNothing : findsOneWidget,
        );
        final divider = tester.widget<Divider>(find.byType(Divider).first);
        expect(
          divider.indent,
          greaterThan(tester.getSize(find.byType(GameIcon).first).width),
        );
        await tester.ensureVisible(find.text('五子棋'));
        await tester.pumpAndSettle();
        expect(find.text('五子棋').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('tapping the empty right edge opens the selected game', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: GamesPage()));
    final row = find.ancestor(
      of: find.text('全信对决'),
      matching: find.byType(InkWell),
    );
    await tester.tapAt(tester.getRect(row).centerRight - const Offset(24, 0));
    await tester.pumpAndSettle();
    expect(find.text('联网对战'), findsOneWidget);
  });

  for (final ended in [false, true]) {
    testWidgets(
      'a minimized ${ended ? "finished" : "waiting"} game opens the same room',
      (tester) async {
        final session = GameSession.current;
        addTearDown(session.clear);
        const id = 'room';
        session.owner = 'host';
        session.game = BuiltInGame.catalog['gomoku'];
        session.room = GameRoom({
          'roomId': id,
          'game': 'gomoku',
          'phase': ended ? 'closed' : 'waiting',
          'count': 1,
          'capacity': 2,
          'players': [
            {'user': 'host', 'ready': false},
          ],
        });
        await tester.pumpWidget(
          MaterialApp(
            navigatorKey: GlobalNavigatorKey.navigatorKey,
            home: const GamesPage(),
          ),
        );
        expect(find.text(ended ? '对局已结束' : '等待好友 · 1/2 人'), findsOneWidget);
        await tester.tap(find.text('中国象棋'));
        await tester.pump();
        expect(find.text('请先退出当前的五子棋对局'), findsOneWidget);
        await tester.tap(find.text(ended ? '查看' : '继续'));
        await tester.pumpAndSettle();
        expect(session.room?.id, id);
        expect(session.visible, isTrue);
        expect(find.text(ended ? '对方已离开棋局' : '等待玩家进入'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}

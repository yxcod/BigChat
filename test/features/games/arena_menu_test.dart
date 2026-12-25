import 'package:flutter/material.dart';
import 'package:flutter_base/features/games/arena_menu.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final online in [false, true]) {
    testWidgets(
      'portrait menu stays under the left portrait and forwards actions (online=$online)',
      (tester) async {
        final events = <String>[];
        addTearDown(() => tester.binding.setSurfaceSize(null));
        for (final size in [const Size(568, 284), const Size(820, 390)]) {
          await tester.binding.setSurfaceSize(size);
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Stack(
                  fit: StackFit.expand,
                  children: [
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => events.add('pad'),
                    ),
                    ArenaMenu(
                      unread: online,
                      onOpen: () => events.add('open'),
                      onClose: () => events.add('close'),
                      onSettings: () => events.add('settings'),
                      onHistory: () => events.add('history'),
                      onChat: online ? () => events.add('chat') : null,
                      onLeave: () => events.add('leave'),
                    ),
                  ],
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final button = find.byTooltip('对战菜单');
          expect(button, findsOneWidget);
          final portrait = size.height * .13;
          final x = size.width * .025 + portrait / 2;
          final center = tester.getCenter(button);
          expect(center.dx, closeTo(x, .01));
          expect(center.dy, greaterThan(portrait + size.height * .014));
          expect(
            tester.widget<Badge>(find.byType(Badge)).isLabelVisible,
            online,
          );
          expect(find.text('设置'), findsNothing);
          expect(find.text('离场'), findsNothing);
          await tester.tapAt(Offset(size.width - 26, size.height - 25));
          await tester.pump();
          expect(events, ['pad']);
          events.clear();
          for (final entry in {
            '设置': 'settings',
            '对战记录': 'history',
            if (online) '聊天': 'chat',
            '离场': 'leave',
            '': 'cancel',
          }.entries) {
            await tester.tap(button);
            await tester.pumpAndSettle();
            expect(events, ['open']);
            expect(find.text('聊天'), online ? findsOneWidget : findsNothing);
            if (entry.key.isEmpty) {
              await tester.ensureVisible(find.text('取消'));
              await tester.pumpAndSettle();
              await tester.tap(find.text('取消'));
            } else {
              await tester.ensureVisible(find.text(entry.key));
              await tester.pumpAndSettle();
              await tester.tap(find.text(entry.key));
            }
            await tester.pumpAndSettle();
            expect(events, [
              'open',
              'close',
              if (entry.key.isNotEmpty) entry.value,
            ]);
            events.clear();
            expect(find.text('离场'), findsNothing);
            expect(tester.takeException(), isNull);
          }
        }
      },
    );
  }
}

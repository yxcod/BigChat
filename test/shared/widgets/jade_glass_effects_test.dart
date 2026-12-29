import 'package:flutter/material.dart';
import 'package:flutter_base/shared/widgets/jade_glass_effects.dart';
import 'package:flutter_base/shared/widgets/jade_glass_scaffold.dart';
import 'package:flutter_base/shared/widgets/swipe_action_cell.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('JadeLikeBurstButton animates burst and rolls count cleanly', (
    tester,
  ) async {
    var liked = false;
    var count = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => Center(
              child: JadeLikeBurstButton(
                key: const ValueKey('test_like_btn'),
                liked: liked,
                count: count,
                zeroText: '点赞',
                onTap: () => setState(() {
                  liked = !liked;
                  count += liked ? 1 : -1;
                }),
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('点赞'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('test_like_btn')));
    await tester.pump(const Duration(milliseconds: 120));
    await tester.pumpAndSettle();

    expect(find.text('1'), findsOneWidget);
    expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
  });

  testWidgets('JadeDoubleTapHeartOverlay fires callback on double tap', (
    tester,
  ) async {
    var likes = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: JadeDoubleTapHeartOverlay(
              onDoubleTapLike: () => likes++,
              child: const ColoredBox(
                color: Colors.transparent,
                child: SizedBox(
                  key: ValueKey('media_target'),
                  width: 200,
                  height: 200,
                ),
              ),
            ),
          ),
        ),
      ),
    );

    final center = tester.getCenter(find.byKey(const ValueKey('media_target')));
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 200));
    expect(likes, 1);

    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('JadeDislikeShakeButton updates disliked state without overflow', (
    tester,
  ) async {
    var disliked = false;
    var count = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => Center(
              child: SizedBox(
                width: 120,
                child: JadeDislikeShakeButton(
                  key: const ValueKey('test_dislike_btn'),
                  disliked: disliked,
                  count: count,
                  onTap: () => setState(() {
                    disliked = !disliked;
                    count += disliked ? 1 : -1;
                  }),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('踩 0'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('test_dislike_btn')));
    await tester.pumpAndSettle();
    expect(find.text('踩 1'), findsOneWidget);
  });

  testWidgets('JadeAmbientBackdrop renders and animates smoothly when enabled', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: JadeAmbientBackdrop(
              palette: JadeGlassPalette.of(context),
              animateInTests: true,
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
  });

  testWidgets('SwipeActionCell collapseBeforeDelete collapses then invokes onDelete', (
    tester,
  ) async {
    var deleted = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SwipeActionCell(
            collapseBeforeDelete: true,
            onDelete: () => deleted++,
            child: const SizedBox(
              key: ValueKey('swipe_row'),
              height: 72,
              child: Text('可删除项'),
            ),
          ),
        ),
      ),
    );

    await tester.drag(
      find.byKey(const ValueKey('swipe_row')),
      const Offset(-110, 0),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('swipe_delete_action')));
    await tester.pumpAndSettle();
    expect(deleted, 1);
  });
}

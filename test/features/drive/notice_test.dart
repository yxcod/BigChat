import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_base/features/drive/drive.dart';
import 'package:flutter_base/app/theme/app_theme.dart';
import 'package:flutter_base/features/star_shop/skin.dart';
import 'package:flutter_base/utils/gloabl.dart';

void main() {
  for (int suite = 0; suite < 8; suite++) {
    testWidgets('套装$suite 首次阅读逐张到底，后台不计时，确认后同设备不重复', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = suite == 7
          ? const Size(568, 284)
          : const Size(320, 640);
      addTearDown(t.view.reset);
      GlobalUtil().userName = 'old';
      FlutterSecureStorage.setMockInitialValues({
        driveNoticeKey('old').replaceFirst('2027v2', '2026v1'): 'ack',
      });
      final calls = <String>[];
      driveOverride = (r) async {
        calls.add(r['op']);
        return {'code': 100, 'enabled': true};
      };
      addTearDown(() => driveOverride = null);
      Future<void> enter() async {
        await t.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            theme: ShopSkin(
              List.filled(5, suite),
            ).apply(suite.isEven ? AppTheme.dark : AppTheme.light),
            builder: (c, w) => MediaQuery(
              data: MediaQuery.of(
                c,
              ).copyWith(textScaler: TextScaler.linear(suite == 0 ? 1.5 : 1)),
              child: w!,
            ),
            home: const DrivePage(),
          ),
        );
        await t.pump();
        await t.pump();
        await t.pump(const Duration(milliseconds: 400));
      }

      // The drive loading animation runs until the guide is acknowledged.
      Future<void> transition() async {
        await t.pump();
        await t.pump(const Duration(milliseconds: 450));
        await t.pump();
      }

      final button = find.byKey(const Key('drive_notice_ack'));
      bool canAdvance() => t.widget<FilledButton>(button).onPressed != null;
      Future<void> readPage(int page) async {
        final scroll = t
            .state<ScrollableState>(
              find
                  .descendant(
                    of: find.byKey(ValueKey('drive_guide_$page')),
                    matching: find.byType(Scrollable),
                  )
                  .first,
            )
            .position;
        expect(scroll.pixels, 0);
        expect(scroll.maxScrollExtent, greaterThan(0));
        scroll.jumpTo(scroll.maxScrollExtent);
        await t.pump();
        await t.pump();
      }

      await enter();
      await transition();
      expect(find.text('加密传输'), findsOneWidget);
      await t.tapAt(const Offset(4, 4));
      await t.binding.handlePopRoute();
      await t.drag(find.text('云盘安全手册'), const Offset(0, 500));
      await transition();
      expect(find.text('云盘安全手册'), findsOneWidget);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await t.pump(const Duration(seconds: 12));
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await readPage(0);
      expect(canAdvance(), isFalse);
      await t.pump(const Duration(seconds: 2));
      expect(canAdvance(), isTrue);
      await t.tap(button);
      await transition();

      if (suite == 1) {
        await t.tap(find.byTooltip('上一张'));
        await transition();
        expect(find.text('1 / 4'), findsOneWidget);
        await readPage(0);
        expect(canAdvance(), isTrue);
        await t.tap(button);
        await transition();
      }
      for (int page = 1; page <= 3; page++) {
        expect(find.text('${page + 1} / 4'), findsOneWidget);
        if (page == 2) {
          // Time spent on an earlier card never unlocks the next one.
          await t.pump(const Duration(seconds: 15));
          expect(canAdvance(), isFalse);
        }
        await readPage(page);
        if (page != 2) {
          expect(canAdvance(), isFalse);
          await t.pump(Duration(seconds: page == 1 ? 2 : 3));
        }
        await transition();
        expect(canAdvance(), isTrue);
        expect(calls, isEmpty);
        if (page == 3) expect(find.text('我已阅读并了解'), findsOneWidget);
        await t.tap(button);
        await transition();
      }
      expect(calls, ['lockStatus']);
      await enter();
      expect(calls.length, 2);
      FlutterSecureStorage.setMockInitialValues({});
      await enter();
      expect(find.text('云盘安全手册'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      if (suite == 2) {
        // Relaunch after an interruption on a screen that fits a whole card.
        t.view.physicalSize = const Size(600, 1280);
        await enter();
        await transition();
        expect(find.text('1 / 4'), findsOneWidget);
        expect(canAdvance(), isFalse);
        await t.pump(const Duration(seconds: 2));
        expect(canAdvance(), isTrue);
        await t.pumpWidget(const SizedBox());
      }
    });
  }
}

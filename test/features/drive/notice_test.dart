import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_base/features/drive/drive.dart';
import 'package:flutter_base/app/theme/app_theme.dart';
import 'package:flutter_base/features/star_shop/skin.dart';
import 'package:flutter_base/utils/gloabl.dart';

void main() {
  for (int suite = 0; suite < 8; suite++) {
    testWidgets('套装$suite 老账号与新设备必须前台阅读十秒', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 640);
      addTearDown(t.view.reset);
      GlobalUtil().userName = 'old';
      FlutterSecureStorage.setMockInitialValues({});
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

      await enter();
      expect(find.text('请阅读（10秒）'), findsOneWidget);
      await t.tapAt(const Offset(4, 4));
      await t.binding.handlePopRoute();
      await t.pump(const Duration(seconds: 4));
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await t.pump(const Duration(seconds: 12));
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pump(const Duration(seconds: 5));
      expect(find.text('请阅读（1秒）'), findsOneWidget);
      await t.tap(find.text('请阅读（1秒）'));
      expect(calls, isEmpty);
      await t.pump(const Duration(seconds: 1));
      await t.tap(find.text('我已了解'));
      await t.pumpAndSettle();
      expect(calls, ['lockStatus']);
      await enter();
      expect(calls.length, 2);
      FlutterSecureStorage.setMockInitialValues({});
      await enter();
      expect(find.text('私人云盘使用须知'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
  }
}

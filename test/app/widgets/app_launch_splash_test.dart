import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_base/app/widgets/app_launch_splash.dart';
import 'package:flutter_base/features/star_shop/shop.dart';
import 'package:flutter_base/utils/gloabl.dart';
import 'package:flutter_base/utils/storageUtil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await StorageUtil.init();
    await StorageUtil.clear();
    GlobalUtil().userName = 'splash_tester';
    Wardrobe.clear();
  });

  testWidgets('全部 8 套主题启动动画渲染流畅、标语统一且默认主题使用方案A青瓷极简页', (
    tester,
  ) async {
    for (final suite in [0, 1, 2, 3, 4, 5, 6, 7]) {
      await tester.pumpWidget(
        MaterialApp(
          home: AppLaunchSplashScreen(suite: suite, animateInTests: true),
        ),
      );
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(milliseconds: 700));
      expect(find.text('全 信'), findsOneWidget);
      expect(find.text(launchSplashSlogan), findsOneWidget);
      expect(find.text('全信，让你的信息更安全'), findsOneWidget);
      expect(
        find.image(const AssetImage('assets/images/app_icon.png')),
        findsOneWidget,
      );
      if (suite == 0) {
        expect(
          find.image(const AssetImage(defaultSplashWallpaperAsset)),
          findsNothing,
        );
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('AppLaunchGate 首帧即渲染启动动画，初始化完成后平滑淡入首页且只触发一次 onReady', (
    tester,
  ) async {
    final completer = Completer<String>();
    var onReadyCalls = 0;

    await tester.pumpWidget(
      AppLaunchGate<String>(
        initialSuite: 4,
        minSplashDuration: const Duration(milliseconds: 120),
        reducedSplashDuration: const Duration(milliseconds: 60),
        animateInTests: false,
        bootstrap: () => completer.future,
        onReady: (_) => onReadyCalls++,
        builder: (context, res) => MaterialApp(
          home: Scaffold(body: Center(child: Text('主界面:$res'))),
        ),
      ),
    );

    // Frame 1 immediately shows the themed splash instead of a blank white screen
    expect(find.byType(AppLaunchSplashScreen), findsOneWidget);
    expect(find.text('全 信'), findsOneWidget);
    expect(find.text('主界面:ok'), findsNothing);

    completer.complete('ok');
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    expect(find.text('主界面:ok'), findsOneWidget);
    expect(find.byType(AppLaunchSplashScreen), findsNothing);
    expect(onReadyCalls, 1);
    expect(tester.takeException(), isNull);
  });

  test('Wardrobe 启动套装缓存正确持久化与清理', () async {
    expect(Wardrobe.cachedStartupSuite(), 0);
    final shop = ShopSnapshot({
      'catalog': 1,
      'balance': 1000,
      'revision': 2,
      'styles': [7, 7, 7, 7, 7],
      'unlocked': [0, 0, 0, 0, 0, 0, 31],
      'spent': [0, 0, 0, 0, 0, 0, 688],
      'bundles': [588, 688, 628, 728, 698, 658, 688],
      'prices': [218, 168, 128, 138, 108],
      'orders': <Map<String, dynamic>>[],
    });
    Wardrobe.accept('splash_tester', shop);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(Wardrobe.cachedStartupSuite(), 7);

    Wardrobe.clearCachedStartup();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(Wardrobe.cachedStartupSuite(), 0);
  });
}

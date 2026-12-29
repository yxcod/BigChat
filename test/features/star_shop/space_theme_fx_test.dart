import 'package:flutter/material.dart';
import 'package:flutter_base/app/theme/app_theme.dart';
import 'package:flutter_base/features/star_shop/shop.dart';
import 'package:flutter_base/features/star_shop/skin.dart';
import 'package:flutter_base/features/star_shop/space_theme_fx.dart';
import 'package:flutter_base/utils/gloabl.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    GlobalUtil().userName = 'visitor';
    PeerOutfitCache.clear();
  });

  tearDown(() {
    PeerOutfitCache.clear();
  });

  testWidgets('访问好友空间时自动切换为对方的套装主题、暗夜锁定与入场互动特效', (t) async {
    PeerOutfitCache.overrideLoader = (user) async =>
        user == 'star_pilot' ? [4, 4, 4, 4, 4] : null;

    int? observedSuite;
    Brightness? observedBrightness;
    VoidCallback? triggerReplay;

    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: PeerSpaceThemeHost(
          targetUserName: 'star_pilot',
          isOwner: false,
          animateInTests: true,
          builder: (ctx, look, replay) {
            observedSuite = ShopSkin.of(ctx).suite;
            observedBrightness = Theme.of(ctx).brightness;
            triggerReplay = replay;
            return Scaffold(
              body: Center(
                child: SpaceReplayFxPill(
                  suite: ShopSkin.of(ctx).suite,
                  onTap: replay,
                ),
              ),
            );
          },
        ),
      ),
    );

    await t.pump();
    await t.pump(const Duration(milliseconds: 200));

    expect(observedSuite, 4);
    expect(observedBrightness, Brightness.dark);
    expect(find.text('空间特效'), findsOneWidget);
    expect(find.textContaining('已跃迁至「苍穹跃迁」轨道空间'), findsOneWidget);

    // Interactive tap anywhere launches a mini-probe pulse cleanly.
    await t.tapAt(const Offset(180, 260));
    await t.pump(const Duration(milliseconds: 300));

    // Replaying entrance showcase works smoothly.
    triggerReplay?.call();
    await t.pump(const Duration(milliseconds: 400));
    expect(t.takeException(), isNull);
  });

  testWidgets('全部 7 套主题的空间入场特效与常驻互动景观均可流畅绘制无异常', (t) async {
    for (final suite in [1, 2, 3, 4, 5, 6, 7]) {
      final ctrl = SpaceThemeFxController();
      await t.pumpWidget(
        MaterialApp(
          theme: ShopSkin(List.filled(5, suite)).apply(
            isDarkLockedSuite(suite) ? AppTheme.dark : AppTheme.light,
          ),
          home: SpaceThemeStage(
            suite: suite,
            controller: ctrl,
            animateInTests: true,
            child: const Scaffold(body: Center(child: Text('空间内容'))),
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 450));
      await t.tapAt(const Offset(160, 220));
      await t.pump(const Duration(milliseconds: 350));
      ctrl.replayEntrance();
      await t.pump(const Duration(milliseconds: 300));
      ctrl.dispose();
      expect(t.takeException(), isNull);
    }
  });
}

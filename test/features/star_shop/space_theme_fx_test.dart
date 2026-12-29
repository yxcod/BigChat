import 'package:flutter/material.dart';
import 'package:flutter_base/app/theme/app_theme.dart';
import 'package:flutter_base/features/star_shop/shop.dart';
import 'package:flutter_base/features/star_shop/skin.dart';
import 'package:flutter_base/features/star_shop/space_theme_fx.dart';
import 'package:flutter_base/utils/gloabl.dart';
import 'package:flutter_base/utils/storageUtil.dart';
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

  testWidgets('好友换新主题后：预拉取 + 持久化缓存确保进入首帧即展示对方新套装，绝不闪默认主题', (t) async {
    await t.runAsync(() => StorageUtil.init());
    var serverSuite = 4;
    PeerOutfitCache.overrideLoader = (user) async =>
        user == 'star_pilot' ? List.filled(5, serverSuite) : null;

    // 1. Prefetch before navigating -> Frame 1 is ALREADY suite 4 (never suite 0!).
    await t.runAsync(() => PeerOutfitCache.prefetch('star_pilot'));
    final frames = <int>[];
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: PeerSpaceThemeHost(
          targetUserName: 'star_pilot',
          isOwner: false,
          builder: (ctx, look, replay) {
            frames.add(ShopSkin.of(ctx).suite);
            return const Scaffold(body: Text('好友空间'));
          },
        ),
      ),
    );
    expect(frames.first, 4);
    expect(frames.contains(0), isFalse);

    // 2. Friend switches to brand-new suite 6, and app restarts (in-memory cleared).
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    PeerOutfitCache.clear(clearOverride: false);
    // Disk cache immediately restores last known suite 4 (zero default flash even offline!).
    expect(PeerOutfitCache.peek('star_pilot'), const [4, 4, 4, 4, 4]);

    // 3. Prefetch before opening profile/space picks up friend's NEW suite 6 immediately!
    serverSuite = 6;
    await t.runAsync(() => PeerOutfitCache.prefetch('star_pilot'));
    expect(PeerOutfitCache.peek('star_pilot'), const [6, 6, 6, 6, 6]);

    final newFrames = <int>[];
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: PeerSpaceThemeHost(
          key: const ValueKey('revisit'),
          targetUserName: 'star_pilot',
          isOwner: false,
          builder: (ctx, look, replay) {
            newFrames.add(ShopSkin.of(ctx).suite);
            return const Scaffold(body: Text('好友新空间'));
          },
        ),
      ),
    );
    expect(newFrames.first, 6);
    expect(newFrames.contains(0), isFalse);
    expect(t.takeException(), isNull);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_base/app/theme/android_display_polish.dart';
import 'package:flutter_base/app/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => AndroidDisplayPolish.forceAndroidForTest = null);

  test('360dp Android 竖屏归一至 412dp 基准，iOS/平板/横屏保持 1.0 不缩放', () {
    AndroidDisplayPolish.forceAndroidForTest = false;
    expect(AndroidDisplayPolish.computeScale(const Size(360, 800)), 1.0);
    expect(AndroidDisplayPolish.hairlineBorderWidth(), 1.0);

    AndroidDisplayPolish.forceAndroidForTest = true;
    final scale360 = AndroidDisplayPolish.computeScale(const Size(360, 800));
    expect(scale360, closeTo(360 / 412, 0.0001));
    expect(360 / scale360, closeTo(412.0, 0.01));

    // Ultra-narrow phone respects minScale lower bound (0.86)
    expect(
      AndroidDisplayPolish.computeScale(const Size(320, 640)),
      AndroidDisplayPolish.minScale,
    );

    // >= 412dp Android phones & tablets stay at 1.0
    expect(AndroidDisplayPolish.computeScale(const Size(412, 915)), 1.0);
    expect(AndroidDisplayPolish.computeScale(const Size(800, 1280)), 1.0);

    // Landscape stays at 1.0
    expect(AndroidDisplayPolish.computeScale(const Size(800, 360)), 1.0);

    // Hairline border width & shadow softening active on Android
    expect(AndroidDisplayPolish.hairlineBorderWidth(), closeTo(0.72, 0.001));
    final softened = AndroidDisplayPolish.softenShadow(
      const Color(0xFF000000).withValues(alpha: 0.20),
    );
    expect(softened.a, lessThan(0.20));
  });

  testWidgets('AndroidDisplayAdapter 在 360dp 屏幕下等比缩放 MediaQuery 并精确保持点击命中与键盘高度', (
    t,
  ) async {
    AndroidDisplayPolish.forceAndroidForTest = true;
    Size? observedSize;
    EdgeInsets? observedPadding;
    EdgeInsets? observedViewInsets;
    int taps = 0;

    await t.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(360, 800),
          devicePixelRatio: 3.0,
          padding: EdgeInsets.only(top: 34, bottom: 20),
          viewPadding: EdgeInsets.only(top: 34, bottom: 20),
          viewInsets: EdgeInsets.only(bottom: 280),
        ),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: AndroidDisplayAdapter(
            child: Builder(
              builder: (c) {
                final mq = MediaQuery.of(c);
                observedSize = mq.size;
                observedPadding = mq.padding;
                observedViewInsets = mq.viewInsets;
                return Center(
                  child: GestureDetector(
                    onTap: () => taps++,
                    child: const SizedBox(
                      width: 120,
                      height: 48,
                      child: Center(child: Text('点击测试')),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );

    final scale = 360 / 412;
    expect(observedSize!.width, closeTo(412.0, 0.05));
    expect(observedSize!.height, closeTo(800 / scale, 0.05));
    expect(observedPadding!.top * scale, closeTo(34.0, 0.05));
    expect(observedPadding!.bottom * scale, closeTo(20.0, 0.05));
    expect(observedViewInsets!.bottom * scale, closeTo(280.0, 0.05));

    await t.tap(find.text('点击测试'));
    expect(taps, 1);
    expect(t.takeException(), isNull);
  });

  test('AppTheme 统一采用 iOS 排版、轻柔无扩散按压反馈与右滑转场', () {
    AndroidDisplayPolish.forceAndroidForTest = true;
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      expect(theme.splashFactory, same(NoSplash.splashFactory));
      expect(
        theme.pageTransitionsTheme.builders[TargetPlatform.android],
        isA<CupertinoPageTransitionsBuilder>(),
      );
      expect(
        theme.textTheme.bodyMedium?.fontFamilyFallback,
        contains('PingFang SC'),
      );
      expect(
        theme.textTheme.bodyMedium?.fontFamilyFallback,
        contains('MiSans'),
      );
    }
  });
}

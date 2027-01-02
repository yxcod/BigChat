import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

bool get _isFlutterTestProcess {
  if (kIsWeb) return false;
  try {
    return Platform.environment['FLUTTER_TEST'] == 'true';
  } catch (_) {
    return false;
  }
}

/// Cross-platform visual polish utilities that bring Android's logical density,
/// hairline borders, shadow softness, and typography proportions in line with
/// iPhone Pro / Pro Max displays (412–430 pt logical width) without altering
/// iOS, tablets, or existing widget tests.
class AndroidDisplayPolish {
  const AndroidDisplayPolish._();

  /// Target logical width for Android portrait handsets. Sits squarely between
  /// iPhone Pro (393 pt) and iPhone Pro Max (430 pt), giving 360 dp Android
  /// phones the same slender card proportions, badge headroom, and breathing
  /// room as iOS while keeping effective DPR above 2.6x on 1080p+ panels.
  static const double targetLogicalWidth = 412.0;

  /// Lower bound on the uniform viewport scale factor so ultra-narrow phones
  /// remain crisp and legible.
  static const double minScale = 0.86;

  /// Preferred modern Chinese sans-serif fallback chain (clean PingFang-like
  /// proportions on iOS and modern vendor Android ROMs).
  static const List<String> preferredCjkFontFallbacks = <String>[
    'PingFang SC',
    'HarmonyOS Sans SC',
    'MiSans',
    'OPPO Sans',
    'vivo Sans',
    'HONOR Sans',
    'Noto Sans CJK SC',
    'Roboto',
  ];

  @visibleForTesting
  static bool? forceAndroidForTest;

  static bool get isAndroidPolishActive =>
      forceAndroidForTest ??
      (!kIsWeb &&
          defaultTargetPlatform == TargetPlatform.android &&
          !_isFlutterTestProcess);

  /// Computes the uniform viewport scale factor for a given raw [MediaQuery]
  /// logical [size]. Returns `1.0` on iOS, web, landscape, tablets/foldables
  /// (`>= 412 dp`), and non-handset test surfaces.
  static double computeScale(Size size) {
    if (!isAndroidPolishActive) return 1.0;
    if (size.width < 300 || size.width >= targetLogicalWidth) return 1.0;
    if (size.height <= size.width) return 1.0;
    return (size.width / targetLogicalWidth).clamp(minScale, 1.0);
  }

  /// Hairline glass border width: slightly finer on Android so translucent
  /// card rims match iPhone's delicate crisp edges instead of looking chunky.
  static double hairlineBorderWidth({double iosWidth = 1.0}) {
    if (!isAndroidPolishActive) return iosWidth;
    return (iosWidth * 0.72).clamp(0.5, iosWidth);
  }

  /// Softens shadow alpha subtly on Android where blur kernels otherwise
  /// appear darker/heavier than iOS CoreGraphics shadows.
  static Color softenShadow(Color color) {
    if (!isAndroidPolishActive) return color;
    return color.withValues(alpha: (color.a * 0.82).clamp(0.0, 1.0));
  }
}

/// Normalizes narrow Android portrait viewports (e.g. 360 dp vivo/Xiaomi/Huawei)
/// onto a 412 dp logical canvas while inversely adjusting [MediaQuery] padding,
/// viewInsets (keyboard), and DPR so SafeArea, IME keyboard height, and touch
/// hit-testing remain 100% physically exact.
class AndroidDisplayAdapter extends StatelessWidget {
  const AndroidDisplayAdapter({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!AndroidDisplayPolish.isAndroidPolishActive) return child;
    final mq = MediaQuery.of(context);
    final scale = AndroidDisplayPolish.computeScale(mq.size);
    final clampedScaler = mq.textScaler.clamp(
      minScaleFactor: 0.90,
      maxScaleFactor: 1.30,
    );

    if (scale >= 0.999) {
      if (clampedScaler == mq.textScaler) return child;
      return MediaQuery(
        data: mq.copyWith(textScaler: clampedScaler),
        child: child,
      );
    }

    final logicalSize = Size(mq.size.width / scale, mq.size.height / scale);
    final adapted = mq.copyWith(
      size: logicalSize,
      devicePixelRatio: mq.devicePixelRatio * scale,
      textScaler: clampedScaler,
      padding: mq.padding / scale,
      viewPadding: mq.viewPadding / scale,
      viewInsets: mq.viewInsets / scale,
      systemGestureInsets: mq.systemGestureInsets / scale,
    );

    return FittedBox(
      fit: BoxFit.fill,
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: logicalSize.width,
        height: logicalSize.height,
        child: MediaQuery(data: adapted, child: child),
      ),
    );
  }
}

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../features/star_shop/skin.dart';
import '../theme/app_effects_controller.dart';

bool get _isSplashTestEnv {
  if (kIsWeb) return false;
  try {
    return Platform.environment['FLUTTER_TEST'] == 'true';
  } catch (_) {
    return false;
  }
}

/// Legacy constant retained for asset reference compatibility; suite 0 now
/// uses the pure-vector Scheme-A Porcelain Jade Minimal splash instead of a
/// raster landscape wallpaper.
const String defaultSplashWallpaperAsset =
    'assets/images/star_shop/splash_default_uhd.webp';

/// Unified brand slogan displayed on all theme launch splash screens.
const String launchSplashSlogan = '全信，让你的信息更安全';

/// Hosts the animated Scheme-A launch splash screen on Frame 1 while running
/// asynchronous startup initialization in the background, eliminating any blank
/// white wait before entering [MyApp].
class AppLaunchGate<T> extends StatefulWidget {
  const AppLaunchGate({
    super.key,
    required this.initialSuite,
    required this.bootstrap,
    required this.builder,
    this.onReady,
    this.cachedWallpaperFile,
    this.minSplashDuration = const Duration(milliseconds: 1450),
    this.reducedSplashDuration = const Duration(milliseconds: 420),
    this.animateInTests = false,
  });

  final int initialSuite;
  final File? cachedWallpaperFile;
  final Future<T> Function() bootstrap;
  final Widget Function(BuildContext context, T result) builder;
  final void Function(T result)? onReady;
  final Duration minSplashDuration;
  final Duration reducedSplashDuration;
  final bool animateInTests;

  @override
  State<AppLaunchGate<T>> createState() => _AppLaunchGateState<T>();
}

class _AppLaunchGateState<T> extends State<AppLaunchGate<T>> {
  T? _result;
  bool _fadingOut = false;
  bool _splashRemoved = false;

  @override
  void initState() {
    super.initState();
    unawaited(_runBootstrap());
  }

  Future<void> _runBootstrap() async {
    final sw = Stopwatch()..start();
    final res = await widget.bootstrap();
    if (!mounted) return;
    final reduced =
        !AppEffectsController.instance.enabled ||
        MediaQuery.disableAnimationsOf(context);
    final minDur = reduced
        ? widget.reducedSplashDuration
        : widget.minSplashDuration;
    final remaining = minDur - sw.elapsed;
    if (remaining > Duration.zero) {
      await Future<void>.delayed(remaining);
    }
    if (!mounted) return;
    setState(() {
      _result = res;
    });
    // Start smooth dissolve on the next frame after MyApp has mounted cleanly.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.onReady?.call(res);
      setState(() => _fadingOut = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    if (_splashRemoved && result != null) {
      return widget.builder(context, result);
    }
    return Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery.fromView(
        view: View.of(context),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (result != null) widget.builder(context, result),
            if (!_splashRemoved)
              IgnorePointer(
                ignoring: _fadingOut,
                child: AnimatedOpacity(
                  opacity: _fadingOut ? 0.0 : 1.0,
                  duration: const Duration(milliseconds: 420),
                  curve: Curves.easeOutCubic,
                  onEnd: () {
                    if (_fadingOut && mounted) {
                      setState(() => _splashRemoved = true);
                    }
                  },
                  child: AppLaunchSplashScreen(
                    suite: widget.initialSuite,
                    cachedWallpaperFile: widget.cachedWallpaperFile,
                    animateInTests: widget.animateInTests,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Scheme A (粒子汇聚) UHD animated splash screen tailored to all 8 themes
/// (default Jade Mist + 7 Star Shop suites):
/// - Full-resolution 1512×2688 theme wallpaper with cinematic Ken Burns drift
/// - 36 theme-specific particles converging from the edges into the center
/// - Real QuanXin 3D app icon clipped into bespoke per-suite outer silhouettes
/// - Glossy specular sheen sweep, brand title, and suite-specific loader rider
class AppLaunchSplashScreen extends StatefulWidget {
  const AppLaunchSplashScreen({
    super.key,
    required this.suite,
    this.cachedWallpaperFile,
    this.animateInTests = false,
  });

  final int suite;
  final File? cachedWallpaperFile;
  final bool animateInTests;

  @override
  State<AppLaunchSplashScreen> createState() => _AppLaunchSplashScreenState();
}

class _AppLaunchSplashScreenState extends State<AppLaunchSplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock;
  late final DateTime _startedAt;

  @override
  void initState() {
    super.initState();
    _startedAt = DateTime.now();
    _clock = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final shouldTick =
        AppEffectsController.instance.enabled &&
        !MediaQuery.disableAnimationsOf(context) &&
        (!_isSplashTestEnv || widget.animateInTests);
    if (shouldTick) {
      if (!_clock.isAnimating) _clock.repeat();
    } else if (_clock.isAnimating) {
      _clock.stop();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  double get _elapsedSeconds {
    if (!_clock.isAnimating) return 1.5;
    return DateTime.now().difference(_startedAt).inMicroseconds / 1000000.0;
  }

  ImageProvider<Object> _resolveWallpaper() {
    final s = widget.suite;
    if (s <= 0) {
      return const AssetImage(defaultSplashWallpaperAsset);
    }
    final cached = widget.cachedWallpaperFile;
    if (cached != null && cached.existsSync()) {
      return FileImage(cached);
    }
    return wallImageProvider(s);
  }

  static ({String subtitle, String loadingText}) _copyFor(int suite) {
    final pack = suite <= 0 ? 0 : ShopSkin.suiteSpec(suite).iconPack;
    final loadingText = switch (pack) {
      1 => '正在聆听深海回声…',
      2 => '正在连接星河频段…',
      3 => '正在开启云梦樱庭…',
      4 => '正在建立轨道同步连接…',
      5 => '正在展开太阳帆航线…',
      6 => '正在步入盛夏林涧…',
      7 => '正在唤醒晴空蝶梦…',
      _ => 'QUANXIN',
    };
    return (subtitle: launchSplashSlogan, loadingText: loadingText);
  }

  Widget _buildDefaultPorcelainSplash(
    BuildContext context,
    double t,
    ({String subtitle, String loadingText}) copy,
  ) {
    final logoAppear = ((t - 0.14) / 0.44).clamp(0.0, 1.0);
    final logoScale =
        0.86 +
        0.14 * Curves.easeOutCubic.transform(logoAppear) +
        (logoAppear >= 1.0 ? math.sin(t * 1.8) * 0.008 : 0.0);
    final textAlpha = ((t - 0.24) / 0.42).clamp(0.0, 1.0);
    final sweep = ((t * 0.48) % 2.2) - 0.5;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: ColoredBox(
        color: const Color(0xFFF7FBFA),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Layer 0: Scheme A Porcelain Jade Minimal vector optical backdrop
            RepaintBoundary(
              child: CustomPaint(
                painter: _PorcelainJadeBackdropPainter(t: t),
              ),
            ),

            // Layer 1: Centered sculpted 3D QuanXin app icon + brand typography
            Align(
              alignment: const Alignment(0, -0.14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Opacity(
                    opacity: logoAppear,
                    child: Transform.scale(
                      scale: logoScale,
                      child: Container(
                        width: 118,
                        height: 118,
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(30),
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Color(0xF5FFFFFF),
                              Color(0x3810B981),
                            ],
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x3D0C4234),
                              blurRadius: 42,
                              spreadRadius: -10,
                              offset: Offset(0, 22),
                            ),
                            BoxShadow(
                              color: Color(0x1F10B981),
                              blurRadius: 16,
                              offset: Offset(0, 6),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(27),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              const ColoredBox(color: Color(0xFF03083A)),
                              Image.asset(
                                'assets/images/app_icon.png',
                                fit: BoxFit.cover,
                                filterQuality: FilterQuality.high,
                              ),
                              if (sweep > 0 && sweep < 1)
                                CustomPaint(
                                  painter: _GlossSweepPainter(progress: sweep),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 30),
                  Opacity(
                    opacity: textAlpha,
                    child: Transform.translate(
                      offset: Offset(0, (1.0 - textAlpha) * 10),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(left: 8),
                            child: Text(
                              '全 信',
                              style: TextStyle(
                                color: Color(0xFF0D2620),
                                fontSize: 30,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 8,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            copy.subtitle,
                            style: const TextStyle(
                              color: Color(0x9C0F3A30),
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              letterSpacing: 2.0,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Layer 2: Minimalist jade pill progress bar + quiet QUANXIN mark
            Positioned(
              left: 0,
              right: 0,
              bottom: MediaQuery.paddingOf(context).bottom + 42,
              child: Opacity(
                opacity: textAlpha,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 116,
                      height: 6,
                      child: CustomPaint(
                        painter: _PorcelainLoaderPainter(t: t),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      copy.loadingText,
                      style: const TextStyle(
                        color: Color(0x700F3A30),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 2.0,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final suite = widget.suite < 0 ? 0 : widget.suite;
    final spec = ShopSkin.suiteSpec(suite);
    final pack = suite <= 0 ? 0 : spec.iconPack;
    final copy = _copyFor(suite);
    if (suite == 0) {
      return AnimatedBuilder(
        animation: _clock,
        builder: (context, _) =>
            _buildDefaultPorcelainSplash(context, _elapsedSeconds, copy),
      );
    }
    final wallProvider = _resolveWallpaper();
    final isDarkSuite = suite > 0 && spec.darkLocked;

    return ColoredBox(
      color: isDarkSuite ? spec.darkBg : const Color(0xFF061E1A),
      child: AnimatedBuilder(
        animation: _clock,
        builder: (context, _) {
          final t = _elapsedSeconds;
          final kbScale =
              1.035 + (t * 0.016).clamp(0.0, 0.075) + math.sin(t * 0.45) * 0.008;
          final kbDx = math.sin(t * 0.35) * 6.0;
          final kbDy = math.cos(t * 0.30) * 4.5;

          final logoAppear = ((t - 0.58) / 0.52).clamp(0.0, 1.0);
          final logoScale =
              0.70 +
              0.30 * Curves.easeOutBack.transform(logoAppear) +
              (logoAppear >= 1.0 ? math.sin(t * 2.2) * 0.014 : 0.0);
          final textAlpha = ((t - 0.72) / 0.48).clamp(0.0, 1.0);

          return Stack(
            fit: StackFit.expand,
            children: [
              // Layer 0: Full-resolution 1512×2688 UHD suite wallpaper (NO downscaling!)
              Transform.translate(
                offset: Offset(kbDx, kbDy),
                child: Transform.scale(
                  scale: kbScale,
                  child: Image(
                    image: wallProvider,
                    fit: BoxFit.cover,
                    alignment: Alignment.center,
                    filterQuality: FilterQuality.high,
                    gaplessPlayback: true,
                    errorBuilder: (_, _, _) => DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [spec.deep, spec.accentLight, spec.lightBg],
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // Layer 1: Artistic readability vignette preserving full wallpaper clarity
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.0, 0.38, 0.72, 1.0],
                    colors: [
                      Colors.black.withValues(alpha: isDarkSuite ? 0.34 : 0.16),
                      Colors.black.withValues(alpha: 0.06),
                      Colors.black.withValues(alpha: isDarkSuite ? 0.48 : 0.28),
                      Colors.black.withValues(alpha: isDarkSuite ? 0.76 : 0.56),
                    ],
                  ),
                ),
              ),

              // Layer 2: Scheme A 36-Particle Convergence + Convergence Bloom + Orbit
              RepaintBoundary(
                child: CustomPaint(
                  painter: _SplashConvergencePainter(
                    pack: pack,
                    spec: spec,
                    t: t,
                  ),
                ),
              ),

              // Layer 3: Real QuanXin App Icon in Bespoke Per-Suite Silhouette
              Align(
                alignment: const Alignment(0, -0.16),
                child: Opacity(
                  opacity: (logoAppear * 1.4).clamp(0.0, 1.0),
                  child: Transform.scale(
                    scale: logoScale,
                    child: _BespokeSplashIcon(
                      pack: pack,
                      spec: spec,
                      t: t,
                    ),
                  ),
                ),
              ),

              // Layer 4: Brand Title + Suite Subtitle
              Align(
                alignment: const Alignment(0, 0.14),
                child: Opacity(
                  opacity: textAlpha,
                  child: Transform.translate(
                    offset: Offset(0, (1.0 - textAlpha) * 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          '全 信',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 32,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 6,
                            decoration: TextDecoration.none,
                            shadows: [
                              Shadow(
                                color: Color(0x66000000),
                                blurRadius: 14,
                                offset: Offset(0, 3),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          copy.subtitle,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.90),
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                            letterSpacing: 1.4,
                            decoration: TextDecoration.none,
                            shadows: const [
                              Shadow(
                                color: Color(0x55000000),
                                blurRadius: 8,
                                offset: Offset(0, 1),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // Layer 5: Suite-Themed Shimmer Loader + Mini Suite Rider
              Positioned(
                left: 0,
                right: 0,
                bottom: MediaQuery.paddingOf(context).bottom + 42,
                child: Opacity(
                  opacity: textAlpha,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 148,
                        height: 28,
                        child: CustomPaint(
                          painter: _SplashLoaderPainter(
                            pack: pack,
                            spec: spec,
                            t: t,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        copy.loadingText,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.78),
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.8,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Builds the bespoke outer icon silhouette path for each theme suite while
/// preserving the recognizable glowing QuanXin Q-bubble icon inside.
Path _buildSuiteIconPath(int pack, Size size) {
  final cx = size.width / 2;
  final cy = size.height / 2;
  final r = size.shortestSide / 2;
  final p = Path();

  switch (pack) {
    case 1: // #1 浅海鲸歌：晶莹珍珠圆
    case 2: // #2 星环漫游：星球正圆
      p.addOval(Rect.fromCircle(center: Offset(cx, cy), radius: r));
      return p;
    case 3: // #3 樱糖云梦：柔和五瓣樱花云形轮廓
      final baseR = r * 0.90;
      final amp = r * 0.11;
      for (int i = 0; i <= 80; i++) {
        final a = (i / 80) * math.pi * 2 - math.pi / 2;
        final rr = baseR + math.cos(a * 5 + math.pi / 2) * amp;
        final x = cx + math.cos(a) * rr;
        final y = cy + math.sin(a) * rr;
        if (i == 0) {
          p.moveTo(x, y);
        } else {
          p.lineTo(x, y);
        }
      }
      p.close();
      return p;
    case 4: // #4 苍穹跃迁：硬核科幻 45° 切角八边形星舰核心
      final c = r * 0.42;
      p
        ..moveTo(cx - r + c, cy - r)
        ..lineTo(cx + r - c, cy - r)
        ..lineTo(cx + r, cy - r + c)
        ..lineTo(cx + r, cy + r - c)
        ..lineTo(cx + r - c, cy + r)
        ..lineTo(cx - r + c, cy + r)
        ..lineTo(cx - r, cy + r - c)
        ..lineTo(cx - r, cy - r + c)
        ..close();
      return p;
    case 5: // #5 星海晨曦：流线柔角菱形星翼盾徽
      final k = r * 0.44;
      p
        ..moveTo(cx, cy - r)
        ..quadraticBezierTo(cx + k, cy - k, cx + r, cy)
        ..quadraticBezierTo(cx + k, cy + k, cx, cy + r)
        ..quadraticBezierTo(cx - k, cy + k, cx - r, cy)
        ..quadraticBezierTo(cx - k, cy - k, cx, cy - r)
        ..close();
      return p;
    case 6: // #6 夏森幽语：森绿灵叶水滴轮廓（右上微尖、左下温润）
      p
        ..moveTo(cx + r * 0.86, cy - r * 0.86)
        ..cubicTo(
          cx + r * 1.12,
          cy - r * 0.10,
          cx + r * 0.94,
          cy + r * 0.94,
          cx,
          cy + r * 0.98,
        )
        ..cubicTo(
          cx - r * 0.94,
          cy + r * 0.98,
          cx - r * 1.04,
          cy + r * 0.08,
          cx - r * 0.70,
          cy - r * 0.60,
        )
        ..cubicTo(
          cx - r * 0.34,
          cy - r * 1.04,
          cx + r * 0.28,
          cy - r * 1.02,
          cx + r * 0.86,
          cy - r * 0.86,
        )
        ..close();
      return p;
    case 7: // #7 初夏绮梦：少女十二瓣珍珠蕾丝花边徽章
      final baseR = r * 0.94;
      final amp = r * 0.058;
      for (int i = 0; i <= 96; i++) {
        final a = (i / 96) * math.pi * 2;
        final rr = baseR + math.cos(a * 12) * amp;
        final x = cx + math.cos(a) * rr;
        final y = cy + math.sin(a) * rr;
        if (i == 0) {
          p.moveTo(x, y);
        } else {
          p.lineTo(x, y);
        }
      }
      p.close();
      return p;
    default: // #0 默认玉雾青：经典温润方圆（Squircle）
      p.addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 0, size.width, size.height),
          Radius.circular(r * 0.50),
        ),
      );
      return p;
  }
}

class _SplashIconClipper extends CustomClipper<Path> {
  const _SplashIconClipper(this.pack);
  final int pack;

  @override
  Path getClip(Size size) => _buildSuiteIconPath(pack, size);

  @override
  bool shouldReclip(_SplashIconClipper old) => old.pack != pack;
}

class _BespokeSplashIcon extends StatelessWidget {
  const _BespokeSplashIcon({
    required this.pack,
    required this.spec,
    required this.t,
  });

  final int pack;
  final ShopSuiteSpec spec;
  final double t;

  @override
  Widget build(BuildContext context) {
    const iconBox = 104.0;
    const stageBox = 176.0;
    final sweep = ((t * 0.55) % 1.9) - 0.4;

    return SizedBox(
      width: stageBox,
      height: stageBox,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Back halo, orbital rings, pearls, and solar sails behind the icon
          CustomPaint(
            size: const Size.square(stageBox),
            painter: _SplashIconBackPainter(pack: pack, spec: spec, t: t),
          ),
          // Real QuanXin 3D App Icon clipped into the theme's silhouette
          ClipPath(
            clipper: _SplashIconClipper(pack),
            child: SizedBox(
              width: iconBox,
              height: iconBox,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const ColoredBox(color: Color(0xFF03083A)),
                  Transform.scale(
                    scale: (pack == 3 || pack == 5 || pack == 6) ? 1.06 : 1.0,
                    child: Image.asset(
                      'assets/images/app_icon.png',
                      fit: BoxFit.cover,
                      filterQuality: FilterQuality.high,
                    ),
                  ),
                  if (sweep > 0 && sweep < 1)
                    CustomPaint(
                      painter: _GlossSweepPainter(progress: sweep),
                    ),
                ],
              ),
            ),
          ),
          // Front glowing rim tracing the bespoke silhouette + suite crown/brackets/ring
          CustomPaint(
            size: const Size.square(stageBox),
            painter: _SplashIconFrontPainter(
              pack: pack,
              spec: spec,
              t: t,
              iconSize: iconBox,
            ),
          ),
        ],
      ),
    );
  }
}

class _GlossSweepPainter extends CustomPainter {
  const _GlossSweepPainter({required this.progress});
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = -size.width * 0.3 + progress * size.width * 1.6;
    final rect = Rect.fromLTWH(0, 0, size.width, size.height);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment((sx / size.width) * 2 - 1.35, -1),
          end: Alignment((sx / size.width) * 2 - 0.65, 1),
          colors: [
            Colors.transparent,
            Colors.white.withValues(alpha: 0.36),
            Colors.transparent,
          ],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_GlossSweepPainter old) => old.progress != progress;
}

class _SplashIconBackPainter extends CustomPainter {
  const _SplashIconBackPainter({
    required this.pack,
    required this.spec,
    required this.t,
  });

  final int pack;
  final ShopSuiteSpec spec;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final pulse = 0.5 + 0.5 * math.sin(t * 2.4);

    // Soft breathing aura behind the icon
    canvas.drawCircle(
      c,
      size.width * 0.48,
      Paint()
        ..shader = RadialGradient(
          colors: [
            spec.highlight.withValues(alpha: 0.48 + 0.14 * pulse),
            spec.accentLight.withValues(alpha: 0.22),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: c, radius: size.width * 0.48)),
    );

    if (pack == 5) {
      // Golden solar sails extending behind the Silver Aurora diamond crest
      final fill = Paint()
        ..color = const Color(0xFFFDE68A).withValues(alpha: 0.28);
      final stroke = Paint()
        ..color = const Color(0xFFFDE68A).withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3;
      for (final dir in [-1.0, 1.0]) {
        final sail = Path()
          ..moveTo(c.dx + dir * 44, c.dy - 14)
          ..lineTo(c.dx + dir * 78, c.dy - 32)
          ..lineTo(c.dx + dir * 68, c.dy + 12)
          ..lineTo(c.dx + dir * 44, c.dy + 16)
          ..close();
        canvas.drawPath(sail, fill);
        canvas.drawPath(sail, stroke);
      }
    } else if (pack == 1) {
      // Pearl halo ring + 8 orbiting pearls
      final rr = 64.0 + pulse * 2.5;
      canvas.drawCircle(
        c,
        rr,
        Paint()
          ..color = const Color(0xFFCFFAFE).withValues(alpha: 0.58)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3,
      );
      for (int i = 0; i < 8; i++) {
        final a = i * math.pi / 4 + t * 0.22;
        canvas.drawCircle(
          Offset(c.dx + math.cos(a) * rr, c.dy + math.sin(a) * rr),
          2.6,
          Paint()..color = Colors.white.withValues(alpha: 0.82),
        );
      }
    } else if (pack == 4) {
      // Outer sci-fi octagon telemetry ring
      canvas.save();
      canvas.translate(c.dx - 66, c.dy - 66);
      final oct = _buildSuiteIconPath(4, const Size.square(132));
      canvas.drawPath(
        oct,
        Paint()
          ..color = const Color(0xFF38E8FF).withValues(alpha: 0.58)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
      canvas.restore();
    } else if (pack != 2) {
      canvas.drawCircle(
        c,
        66.0 + pulse * 2.5,
        Paint()
          ..color = spec.highlight.withValues(alpha: 0.56)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3,
      );
    }
  }

  @override
  bool shouldRepaint(_SplashIconBackPainter old) =>
      old.t != t || old.pack != pack;
}

class _SplashIconFrontPainter extends CustomPainter {
  const _SplashIconFrontPainter({
    required this.pack,
    required this.spec,
    required this.t,
    required this.iconSize,
  });

  final int pack;
  final ShopSuiteSpec spec;
  final double t;
  final double iconSize;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final half = iconSize / 2;

    // Luminous rim tracing the exact suite silhouette
    canvas.save();
    canvas.translate(c.dx - half, c.dy - half);
    final rimPath = _buildSuiteIconPath(pack, Size.square(iconSize));
    canvas.drawPath(
      rimPath,
      Paint()
        ..color = spec.highlight.withValues(alpha: 0.90)
        ..style = PaintingStyle.stroke
        ..strokeWidth = pack == 4 ? 2.2 : 1.9,
    );
    canvas.restore();

    if (pack == 2) {
      // Tilted rotating golden Saturn ring + orbiting star
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(-0.38 + math.sin(t * 0.7) * 0.08);
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: 158, height: 38),
        Paint()
          ..color = const Color(0xFFFDE68A).withValues(alpha: 0.88)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );
      _drawSplashStar4(
        canvas,
        Offset(79 * math.cos(t * 1.25), 19 * math.sin(t * 1.25)),
        5.5,
        const Color(0xFFFEF08A),
      );
      canvas.restore();
    } else if (pack == 7) {
      // Youthful maiden golden 3-peak star-tiara crown perched on top of the lace medallion
      final topY = c.dy - half - 4;
      final crown = Path()
        ..moveTo(c.dx - 18, topY)
        ..lineTo(c.dx - 22, topY - 15)
        ..lineTo(c.dx - 8, topY - 6)
        ..lineTo(c.dx, topY - 20)
        ..lineTo(c.dx + 8, topY - 6)
        ..lineTo(c.dx + 22, topY - 15)
        ..lineTo(c.dx + 18, topY)
        ..close();
      canvas.drawPath(
        crown,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFEF08A), Color(0xFFF9A8D4)],
          ).createShader(Rect.fromLTWH(c.dx - 24, topY - 22, 48, 24)),
      );
      canvas.drawPath(
        crown,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.92)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1,
      );
      _drawSplashHeart(canvas, Offset(c.dx, topY - 7), 3.8, const Color(0xFFEC4899));
    } else if (pack == 4) {
      // Holographic cyan corner lock-on brackets
      final bp = Paint()
        ..color = const Color(0xFF7DF9FF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round;
      for (final sx in [-1.0, 1.0]) {
        for (final sy in [-1.0, 1.0]) {
          canvas.drawLine(
            Offset(c.dx + sx * 62, c.dy + sy * 46),
            Offset(c.dx + sx * 62, c.dy + sy * 62),
            bp,
          );
          canvas.drawLine(
            Offset(c.dx + sx * 62, c.dy + sy * 62),
            Offset(c.dx + sx * 46, c.dy + sy * 62),
            bp,
          );
        }
      }
    } else if (pack == 3) {
      _drawSplashPetal(
        canvas,
        Offset(c.dx + half - 6, c.dy - half + 8),
        7.5,
        0.5,
        const Color(0xFFFFC1D8),
      );
      _drawSplashPetal(
        canvas,
        Offset(c.dx - half + 8, c.dy + half - 6),
        6.0,
        -0.4,
        const Color(0xFFF472B6),
      );
    } else if (pack == 6) {
      // Luminous morning firefly dewdrop on the pointed leaf tip
      final tip = Offset(c.dx + half * 0.86, c.dy - half * 0.86);
      canvas.drawCircle(
        tip,
        7.5,
        Paint()
          ..color = const Color(0xFFBEF264).withValues(alpha: 0.35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
      canvas.drawCircle(tip, 3.4, Paint()..color = const Color(0xFFFEF9C3));
    }
  }

  @override
  bool shouldRepaint(_SplashIconFrontPainter old) =>
      old.t != t || old.pack != pack;
}

class _SplashConvergencePainter extends CustomPainter {
  const _SplashConvergencePainter({
    required this.pack,
    required this.spec,
    required this.t,
  });

  final int pack;
  final ShopSuiteSpec spec;
  final double t;

  static double _rand(int i, int k) {
    final x = math.sin(i * 127.1 + k * 311.7) * 43758.5453;
    return x - x.floor();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final cx = size.width / 2;
    final cy = size.height * 0.42;
    const count = 36;

    // 36 bespoke suite particles converging into the center, then softly orbiting
    for (int i = 0; i < count; i++) {
      final ang0 = _rand(i, 1) * math.pi * 2;
      final d0 = size.shortestSide * (0.48 + _rand(i, 2) * 0.38);
      final delay = _rand(i, 3) * 0.28;
      final rawK = ((t - delay) / 0.95).clamp(0.0, 1.0);
      final k = Curves.easeOutCubic.transform(rawK);

      final orbitR = 72.0 + _rand(i, 4) * 66.0;
      final orbitA =
          ang0 + t * (0.34 + _rand(i, 5) * 0.36) * (i.isOdd ? 1 : -1);
      final sx = cx + math.cos(ang0) * d0;
      final sy = cy + math.sin(ang0) * d0;
      final ex = cx + math.cos(orbitA) * orbitR;
      final ey = cy + math.sin(orbitA) * orbitR * 0.84;

      final x = sx + (ex - sx) * k;
      final y = sy + (ey - sy) * k;
      final alpha =
          (((t - delay) * 2.2).clamp(0.0, 1.0)) *
          (t > 1.15 ? 0.52 + 0.48 * math.sin(t * 2.1 + i) : 1.0);
      if (alpha <= 0.02) continue;

      _paintParticle(canvas, Offset(x, y), i, alpha.clamp(0.0, 1.0));
    }

    // Soft luminous bloom flash right when the icon converges into view
    final bloom = (1.0 - (t - 0.96).abs() / 0.28).clamp(0.0, 1.0);
    if (bloom > 0.01) {
      final rect = Rect.fromCircle(center: Offset(cx, cy), radius: 145);
      canvas.drawCircle(
        Offset(cx, cy),
        145,
        Paint()
          ..shader = RadialGradient(
            colors: [
              Colors.white.withValues(alpha: 0.45 * bloom),
              spec.highlight.withValues(alpha: 0.22 * bloom),
              Colors.transparent,
            ],
          ).createShader(rect),
      );
    }
  }

  void _paintParticle(Canvas canvas, Offset pos, int i, double a) {
    final sz = 3.2 + _rand(i, 6) * 3.4;
    switch (pack) {
      case 1: // Ocean bubbles
        canvas.drawCircle(
          pos,
          sz,
          Paint()
            ..color = const Color(0xFFCFFAFE).withValues(alpha: 0.82 * a)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.15,
        );
        canvas.drawCircle(
          pos + Offset(-sz * 0.28, -sz * 0.28),
          sz * 0.24,
          Paint()..color = Colors.white.withValues(alpha: 0.9 * a),
        );
      case 2: // Cosmic golden/white 4-point stars
        _drawSplashStar4(
          canvas,
          pos,
          sz,
          (i % 3 == 0 ? Colors.white : const Color(0xFFFDE68A)).withValues(
            alpha: a,
          ),
        );
      case 3: // Sakura petals
        _drawSplashPetal(
          canvas,
          pos,
          sz * 1.15,
          t * 2.0 + i,
          (i.isEven ? const Color(0xFFFFC1D8) : const Color(0xFFF472B6))
              .withValues(alpha: 0.9 * a),
        );
      case 4: // Quantum cyan holographic pixels
        canvas.drawRect(
          Rect.fromCenter(center: pos, width: sz * 0.78, height: sz * 0.78),
          Paint()..color = const Color(0xFF7DF9FF).withValues(alpha: 0.92 * a),
        );
      case 5: // Silver-gold morning stars
        _drawSplashStar4(
          canvas,
          pos,
          sz * 0.92,
          (i.isEven ? const Color(0xFFFDE68A) : const Color(0xFFE0F2FE))
              .withValues(alpha: a),
        );
      case 6: // Forest leaves + warm golden fireflies
        if (i % 3 == 0) {
          _drawSplashPetal(
            canvas,
            pos,
            sz * 1.1,
            t + i,
            const Color(0xFF4ADE80).withValues(alpha: 0.85 * a),
          );
        } else {
          canvas.drawCircle(
            pos,
            sz * 1.35,
            Paint()
              ..color = const Color(0xFFBEF264).withValues(alpha: 0.30 * a),
          );
          canvas.drawCircle(
            pos,
            sz * 0.48,
            Paint()..color = const Color(0xFFFEF9C3).withValues(alpha: a),
          );
        }
      case 7: // Youthful sky-lilac butterflies + rose hearts
        if (i % 3 == 0) {
          _drawSplashHeart(
            canvas,
            pos,
            sz * 0.85,
            const Color(0xFFF472B6).withValues(alpha: 0.9 * a),
          );
        } else {
          final flap = 0.48 + 0.52 * math.cos(t * 16 + i).abs();
          _drawSplashButterfly(
            canvas,
            pos,
            sz * 1.25,
            math.sin(t * 2.4 + i) * 0.28,
            flap,
            (i.isEven ? const Color(0xFF7DD3FC) : const Color(0xFFC084FC))
                .withValues(alpha: 0.9 * a),
            Colors.white.withValues(alpha: 0.92 * a),
          );
        }
      default: // Jade luminous motes
        canvas.drawCircle(
          pos,
          sz * 0.85,
          Paint()
            ..color = (i.isEven
                    ? const Color(0xFFA7F3D0)
                    : const Color(0xFF34D399))
                .withValues(alpha: 0.85 * a),
        );
    }
  }

  @override
  bool shouldRepaint(_SplashConvergencePainter old) =>
      old.t != t || old.pack != pack;
}

class _SplashLoaderPainter extends CustomPainter {
  const _SplashLoaderPainter({
    required this.pack,
    required this.spec,
    required this.t,
  });

  final int pack;
  final ShopSuiteSpec spec;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final trackY = size.height - 5.0;
    final trackRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, trackY - 2, size.width, 4),
      const Radius.circular(2),
    );
    canvas.drawRRect(
      trackRect,
      Paint()..color = Colors.white.withValues(alpha: 0.24),
    );

    final p = (t * 0.55) % 1.0;
    const segW = 54.0;
    final segX = (size.width + segW) * p - segW;
    canvas.save();
    canvas.clipRRect(trackRect);
    canvas.drawRect(
      Rect.fromLTWH(segX, trackY - 2, segW, 4),
      Paint()
        ..shader = LinearGradient(
          colors: [
            spec.highlight.withValues(alpha: 0),
            spec.highlight,
            spec.highlight.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromLTWH(segX, trackY - 2, segW, 4)),
    );
    canvas.restore();

    // Miniature suite mascot gliding softly along the loader track
    final mx = size.width * (0.12 + 0.76 * (0.5 + 0.5 * math.sin(t * 1.8)));
    final rider = Offset(mx, trackY - 11);
    switch (pack) {
      case 4:
      case 5:
        _drawMiniShip(
          canvas,
          rider,
          hull: pack == 4 ? const Color(0xFF0E2A47) : const Color(0xFFF1F5F9),
          trim: pack == 4 ? const Color(0xFF38E8FF) : const Color(0xFF38BDF8),
          flame: spec.highlight,
        );
      case 7:
        _drawSplashButterfly(
          canvas,
          rider,
          6.4,
          0,
          0.5 + 0.5 * math.cos(t * 16).abs(),
          const Color(0xFFC084FC),
          Colors.white,
        );
      case 3:
        _drawSplashPetal(canvas, rider, 5.2, t * 2.8, const Color(0xFFFFC1D8));
      case 1:
        canvas.drawCircle(
          rider,
          4.2,
          Paint()
            ..color = const Color(0xFFCFFAFE)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2,
        );
      case 6:
        canvas.drawCircle(
          rider,
          5.5,
          Paint()..color = const Color(0xFFBEF264).withValues(alpha: 0.35),
        );
        canvas.drawCircle(rider, 2.4, Paint()..color = const Color(0xFFFEF9C3));
      default:
        _drawSplashStar4(canvas, rider, 4.8, spec.highlight);
    }
  }

  @override
  bool shouldRepaint(_SplashLoaderPainter old) =>
      old.t != t || old.pack != pack;
}

class _PorcelainJadeBackdropPainter extends CustomPainter {
  const _PorcelainJadeBackdropPainter({required this.t});
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    // Porcelain jade base gradient (#F7FBFA -> #EEF6F3 -> #E8F2EE)
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: [0.0, 0.56, 1.0],
          colors: [
            Color(0xFFF7FBFA),
            Color(0xFFEEF6F3),
            Color(0xFFE8F2EE),
          ],
        ).createShader(rect),
    );

    final breathe = 1.0 + math.sin(t * 0.9) * 0.035;
    // Soft top-center jade ambient glow
    final topCenter = Offset(size.width * 0.5, size.height * 0.18);
    final topRadius = size.shortestSide * 0.86 * breathe;
    canvas.drawCircle(
      topCenter,
      topRadius,
      Paint()
        ..shader = RadialGradient(
          colors: const [
            Color(0x2110B981),
            Color(0x0A10B981),
            Color(0x0010B981),
          ],
          stops: const [0.0, 0.48, 1.0],
        ).createShader(Rect.fromCircle(center: topCenter, radius: topRadius)),
    );

    // Subtle bottom-right teal mist glow
    final botCenter = Offset(size.width * 0.86, size.height * 0.88);
    final botRadius = size.shortestSide * 0.68;
    canvas.drawCircle(
      botCenter,
      botRadius,
      Paint()
        ..shader = RadialGradient(
          colors: const [
            Color(0x1714B8A6),
            Color(0x0014B8A6),
          ],
        ).createShader(Rect.fromCircle(center: botCenter, radius: botRadius)),
    );

    // Precision twin concentric hairline jade rings behind the centered icon
    final iconCenter = Offset(size.width * 0.5, size.height * 0.43 - 30);
    final innerR = 118.0 * (1.0 + math.sin(t * 1.1) * 0.014);
    final outerR = 168.0 * (1.0 + math.cos(t * 0.85) * 0.014);
    canvas.drawCircle(
      iconCenter,
      innerR,
      Paint()
        ..color = const Color(0x2410B981)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
    canvas.drawCircle(
      iconCenter,
      outerR,
      Paint()
        ..color = const Color(0x1210B981)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
  }

  @override
  bool shouldRepaint(_PorcelainJadeBackdropPainter old) => old.t != t;
}

class _PorcelainLoaderPainter extends CustomPainter {
  const _PorcelainLoaderPainter({required this.t});
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final trackRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, (size.height - 3.5) * 0.5, size.width, 3.5),
      const Radius.circular(99),
    );
    canvas.drawRRect(
      trackRect,
      Paint()..color = const Color(0x1A0F3C30),
    );

    final phase = (t * 0.62) % 1.0;
    final segW = size.width * 0.44;
    final segX = (size.width + segW) * Curves.easeInOutSine.transform(phase) - segW;
    canvas.save();
    canvas.clipRRect(trackRect);
    final segRect = Rect.fromLTWH(segX, 0, segW, size.height);
    canvas.drawRRect(
      RRect.fromRectAndRadius(segRect, const Radius.circular(99)),
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF10B981), Color(0xFF2DD4BF)],
        ).createShader(segRect),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PorcelainLoaderPainter old) => old.t != t;
}

void _drawSplashStar4(Canvas canvas, Offset c, double r, Color col) {
  final n = r * 0.28;
  final p = Path()
    ..moveTo(c.dx, c.dy - r)
    ..lineTo(c.dx + n, c.dy - n)
    ..lineTo(c.dx + r, c.dy)
    ..lineTo(c.dx + n, c.dy + n)
    ..lineTo(c.dx, c.dy + r)
    ..lineTo(c.dx - n, c.dy + n)
    ..lineTo(c.dx - r, c.dy)
    ..lineTo(c.dx - n, c.dy - n)
    ..close();
  canvas.drawPath(p, Paint()..color = col);
}

void _drawSplashPetal(
  Canvas canvas,
  Offset c,
  double r,
  double rot,
  Color col,
) {
  canvas.save();
  canvas.translate(c.dx, c.dy);
  canvas.rotate(rot);
  final p = Path()
    ..moveTo(0, -r)
    ..cubicTo(r * 0.8, -r * 0.4, r * 0.7, r * 0.6, 0, r)
    ..cubicTo(-r * 0.7, r * 0.6, -r * 0.8, -r * 0.4, 0, -r)
    ..close();
  canvas.drawPath(p, Paint()..color = col);
  canvas.restore();
}

void _drawSplashHeart(Canvas canvas, Offset c, double r, Color col) {
  final p = Path()
    ..moveTo(c.dx, c.dy + r * 0.85)
    ..cubicTo(
      c.dx - r * 1.15,
      c.dy + r * 0.15,
      c.dx - r * 0.98,
      c.dy - r * 0.78,
      c.dx,
      c.dy - r * 0.25,
    )
    ..cubicTo(
      c.dx + r * 0.98,
      c.dy - r * 0.78,
      c.dx + r * 1.15,
      c.dy + r * 0.15,
      c.dx,
      c.dy + r * 0.85,
    )
    ..close();
  canvas.drawPath(p, Paint()..color = col);
}

void _drawSplashButterfly(
  Canvas canvas,
  Offset c,
  double r,
  double rot,
  double flap,
  Color wing,
  Color rim,
) {
  canvas.save();
  canvas.translate(c.dx, c.dy);
  canvas.rotate(rot);
  canvas.scale(flap, 1.0);
  final fill = Paint()..color = wing;
  final stroke = Paint()
    ..color = rim
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.85;
  for (final s in [-1.0, 1.0]) {
    final top = Path()
      ..moveTo(0, 0)
      ..cubicTo(s * r * 0.45, -r * 1.15, s * r * 1.35, -r * 0.65, s * r * 0.95, 0)
      ..cubicTo(s * r * 0.6, r * 0.22, s * r * 0.2, r * 0.12, 0, 0)
      ..close();
    final bot = Path()
      ..moveTo(0, 0)
      ..cubicTo(s * r * 0.78, r * 0.18, s * r * 0.68, r * 0.95, s * r * 0.18, r * 0.65)
      ..close();
    canvas.drawPath(top, fill);
    canvas.drawPath(top, stroke);
    canvas.drawPath(bot, fill);
    canvas.drawPath(bot, stroke);
  }
  canvas.restore();
}

void _drawMiniShip(
  Canvas canvas,
  Offset c, {
  required Color hull,
  required Color trim,
  required Color flame,
}) {
  canvas.save();
  canvas.translate(c.dx, c.dy);
  canvas.scale(0.45);
  canvas.drawLine(
    const Offset(-28, 0),
    const Offset(-12, 0),
    Paint()
      ..color = flame.withValues(alpha: 0.82)
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round,
  );
  final ship = Path()
    ..moveTo(20, 0)
    ..lineTo(3, -5)
    ..lineTo(-12, -13)
    ..lineTo(-15, -9)
    ..lineTo(-10, -3)
    ..lineTo(-13, 0)
    ..lineTo(-10, 3)
    ..lineTo(-15, 9)
    ..lineTo(-12, 13)
    ..lineTo(3, 5)
    ..close();
  canvas.drawPath(ship, Paint()..color = hull);
  canvas.drawPath(
    ship,
    Paint()
      ..color = trim
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6,
  );
  canvas.restore();
}

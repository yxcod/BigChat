import 'package:flutter_base/features/star_shop/skin.dart';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme/app_effects_controller.dart';
import 'jade_glass_scaffold.dart';

bool get _isFlutterTestEnvironment {
  if (kIsWeb) return false;
  try {
    return Platform.environment['FLUTTER_TEST'] == 'true';
  } catch (_) {
    return false;
  }
}

/// Returns whether interactive dynamic effects are enabled by both the OS
/// accessibility preference and the in-app "动态特效" toggle.
bool jadeEffectsEnabled(BuildContext context) {
  return AppEffectsController.instance.enabled &&
      !MediaQuery.disableAnimationsOf(context);
}

/// Returns whether continuous ambient/shimmer animations should tick.
///
/// Respects OS Reduce Motion settings, the in-app "动态特效" toggle, and
/// disables infinite tickers during `flutter test` runs so `pumpAndSettle()`
/// never hangs unless explicitly enabled via [animateInTests].
bool jadeContinuousMotionEnabled(
  BuildContext context, {
  bool animateInTests = false,
}) {
  if (!jadeEffectsEnabled(context)) return false;
  if (!animateInTests && _isFlutterTestEnvironment) return false;
  return true;
}

/// Living Jade Mist backdrop with three GPU-composited radial orbs drifting on
/// slow harmonic orbits. Each orb is cached inside its own [RepaintBoundary]
/// so radial gradients are never re-rasterized frame by frame.
class JadeAmbientBackdrop extends StatefulWidget {
  const JadeAmbientBackdrop({
    super.key,
    required this.palette,
    this.intensity = 1.0,
    this.animateInTests = false,
  });

  final JadeGlassPalette palette;
  final double intensity;
  final bool animateInTests;

  @override
  State<JadeAmbientBackdrop> createState() => _JadeAmbientBackdropState();
}

class _JadeAmbientBackdropState extends State<JadeAmbientBackdrop>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static final Map<int, ImageProvider> _cachedWallProviders = {};
  static ImageProvider _wallProviderFor(int suite) =>
      _cachedWallProviders.putIfAbsent(
        suite,
        () => ResizeImage.resizeIfNeeded(640, null, wallImageProvider(suite)),
      );

  late final AnimationController _controller;
  bool _appResumed = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppEffectsController.instance.addListener(_handleEffectsSettingChanged);
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 7500),
    );
  }

  void _handleEffectsSettingChanged() {
    if (!mounted) return;
    _syncTicker();
    setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant JadeAmbientBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animateInTests != widget.animateInTests) {
      _syncTicker();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    if (resumed != _appResumed) {
      _appResumed = resumed;
      _syncTicker();
    }
  }

  void _syncTicker() {
    final shouldRun =
        _appResumed &&
        TickerMode.valuesOf(context).enabled &&
        jadeContinuousMotionEnabled(
          context,
          animateInTests: widget.animateInTests,
        );
    if (shouldRun) {
      if (!_controller.isAnimating) _controller.repeat();
    } else if (_controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    AppEffectsController.instance.removeListener(_handleEffectsSettingChanged);
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  Widget _buildOrb({required double size, required Color color}) {
    final effective = color.withValues(
      alpha: (color.a * widget.intensity).clamp(0.0, 1.0),
    );
    return RepaintBoundary(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            stops: const [0.0, 0.38, 0.72, 1.0],
            colors: [
              effective,
              effective.withValues(alpha: effective.a * 0.62),
              effective.withValues(alpha: effective.a * 0.18),
              effective.withValues(alpha: 0),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final skin = ShopSkin.of(context);
    final suite = skin.suite;
    final spec = skin.spec;
    final palette = widget.palette;
    final dark = palette.isDark;
    final orbs = dark ? spec.orbsDark : spec.orbsLight;
    final mist = dark ? spec.mistDark : spec.mistLight;
    final emeraldColor = orbs[0];
    final aquaColor = orbs[1];
    final tealColor = orbs[2];
    final mintColor = orbs[3];

    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth.isFinite ? constraints.maxWidth : 400.0;
          final h = constraints.maxHeight.isFinite
              ? constraints.maxHeight
              : 840.0;
          final orb1 = _buildOrb(size: w * 0.74, color: emeraldColor);
          final orb2 = _buildOrb(size: w * 0.70, color: aquaColor);
          final orb3 = _buildOrb(size: w * 0.72, color: tealColor);
          final orb4 = _buildOrb(size: w * 0.68, color: mintColor);

          return ClipRect(
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (suite != 0)
                  RepaintBoundary(
                    child: ColoredBox(
                      color: palette.pageBg,
                      child: Opacity(
                        opacity: (dark ? 0.28 : 0.24) *
                            widget.intensity.clamp(0.0, 1.0),
                        child: Image(
                          image: _wallProviderFor(suite),
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                          filterQuality: FilterQuality.medium,
                          isAntiAlias: true,
                        ),
                      ),
                    ),
                  ),
                AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) {
                    final t = _controller.value * 2 * math.pi;

                    final gradX = math.cos(t) * 0.9;
                    final gradY = math.sin(t) * 0.9;

                    final x1 = w * 0.14 + math.sin(t) * (w * 0.40);
                    final y1 = -h * 0.06 + math.cos(t) * (h * 0.09);
                    final s1 = 1.0 + math.sin(t) * 0.14;

                    final x2 = w * 0.16 - math.sin(t + 0.5) * (w * 0.42);
                    final y2 = h * 0.08 + math.cos(t + 1.1) * (h * 0.14);
                    final s2 = 1.0 + math.cos(t + 0.9) * 0.15;

                    final x3 = w * 0.14 + math.cos(t + 2.2) * (w * 0.38);
                    final y3 = h * 0.36 + math.sin(t + 2.0) * (h * 0.14);
                    final s3 = 1.0 + math.sin(t + 2.0) * 0.13;

                    final x4 = w * 0.18 - math.cos(t + 1.6) * (w * 0.38);
                    final y4 = h * 0.64 + math.sin(t + 3.1) * (h * 0.12);
                    final s4 = 1.0 + math.cos(t + 3.2) * 0.14;

                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment(gradX, gradY - 0.4),
                              end: Alignment(-gradX, -gradY + 0.4),
                              colors: [
                                mist[0].withValues(
                                  alpha:
                                      (dark ? 0.50 : 0.62) * widget.intensity,
                                ),
                                mist[1].withValues(
                                  alpha:
                                      (dark ? 0.50 : 0.62) * widget.intensity,
                                ),
                              ],
                            ),
                          ),
                        ),
                        Positioned(
                          left: 0,
                          top: 0,
                          child: Transform.translate(
                            offset: Offset(x1, y1),
                            child: Transform.scale(scale: s1, child: orb1),
                          ),
                        ),
                        Positioned(
                          left: 0,
                          top: 0,
                          child: Transform.translate(
                            offset: Offset(x2, y2),
                            child: Transform.scale(scale: s2, child: orb2),
                          ),
                        ),
                        Positioned(
                          left: 0,
                          top: 0,
                          child: Transform.translate(
                            offset: Offset(x3, y3),
                            child: Transform.scale(scale: s3, child: orb3),
                          ),
                        ),
                        Positioned(
                          left: 0,
                          top: 0,
                          child: Transform.translate(
                            offset: Offset(x4, y4),
                            child: Transform.scale(scale: s4, child: orb4),
                          ),
                        ),
                      ],
                    );
                  },
                ),
                if (suite != 0)
                  ShopSuiteAmbientLayer(
                    suite: suite,
                    intensity: widget.intensity,
                    animateInTests: widget.animateInTests,
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Vertical rolling counter that slides up on increment and down on decrement.
class JadeRollingCount extends StatefulWidget {
  const JadeRollingCount({
    super.key,
    required this.count,
    this.prefix = '',
    this.zeroText,
    required this.style,
  });

  final int count;
  final String prefix;
  final String? zeroText;
  final TextStyle style;

  @override
  State<JadeRollingCount> createState() => _JadeRollingCountState();
}

class _JadeRollingCountState extends State<JadeRollingCount> {
  int _direction = 1;

  @override
  void didUpdateWidget(covariant JadeRollingCount oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.count != oldWidget.count) {
      _direction = widget.count > oldWidget.count ? 1 : -1;
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = widget.count == 0 && widget.zeroText != null
        ? widget.zeroText!
        : '${widget.prefix}${widget.count}';
    if (!jadeEffectsEnabled(context)) {
      return Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: widget.style,
      );
    }
    return ClipRect(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) {
          final isIncoming = child.key == ValueKey<String>(text);
          final beginDy = isIncoming ? (0.55 * _direction) : (-0.55 * _direction);
          return SlideTransition(
            position: Tween<Offset>(
              begin: Offset(0, beginDy),
              end: Offset.zero,
            ).animate(animation),
            child: FadeTransition(opacity: animation, child: child),
          );
        },
        child: Text(
          text,
          key: ValueKey<String>(text),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: widget.style,
        ),
      ),
    );
  }
}

/// Tactile like button with jelly bounce, radial emerald-gold-coral starburst
/// particles, shockwave ring, haptics, and rolling count.
class JadeLikeBurstButton extends StatefulWidget {
  const JadeLikeBurstButton({
    super.key,
    required this.liked,
    required this.count,
    required this.onTap,
    this.icon = Icons.favorite_rounded,
    this.outlineIcon = Icons.favorite_border_rounded,
    this.activeColor = const Color(0xFFFF5B79),
    this.inactiveColor,
    this.activeBackground,
    this.inactiveBackground = Colors.transparent,
    this.prefix = '',
    this.zeroText,
    this.iconSize = 18,
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    this.borderRadius = 14,
    this.burstColors = const [
      Color(0xFF10B981),
      Color(0xFF34D399),
      Color(0xFFF59E0B),
      Color(0xFFFF5B79),
    ],
  });

  final bool liked;
  final int count;
  final VoidCallback onTap;
  final IconData icon;
  final IconData outlineIcon;
  final Color activeColor;
  final Color? inactiveColor;
  final Color? activeBackground;
  final Color inactiveBackground;
  final String prefix;
  final String? zeroText;
  final double iconSize;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final List<Color> burstColors;

  @override
  State<JadeLikeBurstButton> createState() => _JadeLikeBurstButtonState();
}

class _JadeLikeBurstButtonState extends State<JadeLikeBurstButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 560),
    );
  }

  @override
  void didUpdateWidget(covariant JadeLikeBurstButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.liked && widget.liked) {
      _playBurst();
    }
  }

  void _playBurst() {
    if (!mounted || !jadeEffectsEnabled(context)) return;
    _controller.forward(from: 0);
  }

  void _handleTap() {
    if (jadeEffectsEnabled(context)) {
      if (!widget.liked) {
        HapticFeedback.lightImpact();
        _playBurst();
      } else {
        HapticFeedback.selectionClick();
      }
    }
    widget.onTap();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double _bounceScale(double t) {
    if (t <= 0 || t >= 1) return 1.0;
    if (t < 0.18) {
      return 1.0 - (t / 0.18) * 0.24;
    } else if (t < 0.45) {
      final p = (t - 0.18) / 0.27;
      return 0.76 + Curves.easeOutBack.transform(p) * 0.54;
    } else {
      final p = (t - 0.45) / 0.55;
      return 1.30 - Curves.easeOutCubic.transform(p) * 0.30;
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final inactiveColor = widget.inactiveColor ?? palette.textSecondary;
    final color = widget.liked ? widget.activeColor : inactiveColor;
    final bg = widget.liked
        ? (widget.activeBackground ??
              widget.activeColor.withValues(alpha: palette.isDark ? 0.20 : 0.11))
        : widget.inactiveBackground;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(widget.borderRadius),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(widget.borderRadius),
        child: InkWell(
          borderRadius: BorderRadius.circular(widget.borderRadius),
          onTap: _handleTap,
          child: Padding(
            padding: widget.padding,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnimatedBuilder(
                  animation: _controller,
                  builder: (context, child) {
                    final t = _controller.value;
                    return Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.center,
                      children: [
                        if (t > 0 && t < 1)
                          Positioned(
                            width: widget.iconSize * 3.1,
                            height: widget.iconSize * 3.1,
                            child: IgnorePointer(
                              child: CustomPaint(
                                painter: _LikeBurstPainter(
                                  progress: t,
                                  colors: widget.burstColors,
                                ),
                              ),
                            ),
                          ),
                        Transform.scale(scale: _bounceScale(t), child: child),
                      ],
                    );
                  },
                  child: Icon(
                    widget.liked ? widget.icon : widget.outlineIcon,
                    size: widget.iconSize,
                    color: color,
                  ),
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: JadeRollingCount(
                    count: widget.count,
                    prefix: widget.prefix,
                    zeroText: widget.zeroText,
                    style: TextStyle(
                      color: widget.liked ? color : palette.textSecondary,
                      fontSize: 12.5,
                      fontWeight: widget.liked
                          ? FontWeight.w600
                          : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LikeBurstPainter extends CustomPainter {
  const _LikeBurstPainter({required this.progress, required this.colors});

  final double progress;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final maxRadius = size.shortestSide * 0.48;

    // 1. Expanding shockwave ring in the first half of the burst.
    if (progress < 0.62) {
      final ringT = Curves.easeOutCubic.transform((progress / 0.62).clamp(0, 1));
      final ringAlpha = (1 - ringT) * 0.55;
      final ringPaint = Paint()
        ..color = colors.first.withValues(alpha: ringAlpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = (1 - ringT) * 2.4 + 0.6;
      canvas.drawCircle(center, maxRadius * 0.35 + ringT * maxRadius * 0.65, ringPaint);
    }

    // 2. Eight radial star/spark particles.
    final particleT = Curves.easeOutCubic.transform(progress);
    final alpha = progress < 0.25
        ? (progress / 0.25)
        : (1 - ((progress - 0.25) / 0.75)).clamp(0.0, 1.0);
    const count = 8;
    for (var i = 0; i < count; i++) {
      final angle = (i * 2 * math.pi / count) - math.pi / 2 + (i.isEven ? 0.14 : -0.10);
      final distance = maxRadius * (0.28 + particleT * (i.isEven ? 0.76 : 0.62));
      final pos = Offset(
        center.dx + math.cos(angle) * distance,
        center.dy + math.sin(angle) * distance,
      );
      final paint = Paint()
        ..color = colors[i % colors.length].withValues(alpha: alpha);
      final radius = (i.isEven ? 2.8 : 2.1) * (1 - particleT * 0.45);
      if (i.isEven) {
        _drawFourPointStar(canvas, pos, radius * 1.45, paint);
      } else {
        canvas.drawCircle(pos, radius, paint);
      }
    }
  }

  void _drawFourPointStar(
    Canvas canvas,
    Offset center,
    double r,
    Paint paint,
  ) {
    final inner = r * 0.38;
    final path = Path()
      ..moveTo(center.dx, center.dy - r)
      ..lineTo(center.dx + inner, center.dy - inner)
      ..lineTo(center.dx + r, center.dy)
      ..lineTo(center.dx + inner, center.dy + inner)
      ..lineTo(center.dx, center.dy + r)
      ..lineTo(center.dx - inner, center.dy + inner)
      ..lineTo(center.dx - r, center.dy)
      ..lineTo(center.dx - inner, center.dy - inner)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _LikeBurstPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// Dislike button with damped horizontal shake + soft coral halo + rolling count.
class JadeDislikeShakeButton extends StatefulWidget {
  const JadeDislikeShakeButton({
    super.key,
    required this.disliked,
    required this.count,
    required this.onTap,
    this.prefix = '踩 ',
    this.activeColor = const Color(0xFFE5484D),
    this.activeBackground,
  });

  final bool disliked;
  final int count;
  final VoidCallback onTap;
  final String prefix;
  final Color activeColor;
  final Color? activeBackground;

  @override
  State<JadeDislikeShakeButton> createState() => _JadeDislikeShakeButtonState();
}

class _JadeDislikeShakeButtonState extends State<JadeDislikeShakeButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
    );
  }

  @override
  void didUpdateWidget(covariant JadeDislikeShakeButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.disliked && widget.disliked && jadeEffectsEnabled(context)) {
      _controller.forward(from: 0);
    }
  }

  void _handleTap() {
    if (jadeEffectsEnabled(context)) {
      HapticFeedback.selectionClick();
      if (!widget.disliked) {
        _controller.forward(from: 0);
      }
    }
    widget.onTap();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final bg = widget.disliked
        ? (widget.activeBackground ?? palette.dangerTileBg)
        : Colors.transparent;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: _handleTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnimatedBuilder(
                  animation: _controller,
                  builder: (context, child) {
                    final t = _controller.value;
                    final dx = t > 0 && t < 1
                        ? math.sin(t * math.pi * 4) * (1 - t) * 4.5
                        : 0.0;
                    return Transform.translate(offset: Offset(dx, 0), child: child);
                  },
                  child: Icon(
                    widget.disliked
                        ? Icons.thumb_down_rounded
                        : Icons.thumb_down_outlined,
                    size: 17,
                    color: widget.disliked
                        ? palette.dangerFg
                        : widget.activeColor,
                  ),
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: JadeRollingCount(
                    count: widget.count,
                    prefix: widget.prefix,
                    style: TextStyle(
                      color: widget.disliked
                          ? palette.dangerFg
                          : palette.textSecondary,
                      fontSize: 12.5,
                      fontWeight: widget.disliked
                          ? FontWeight.w600
                          : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Wraps media content so double-tapping triggers [onDoubleTapLike] and spawns
/// a translucent glowing floating heart right at the user's tap point.
class JadeDoubleTapHeartOverlay extends StatefulWidget {
  const JadeDoubleTapHeartOverlay({
    super.key,
    required this.child,
    required this.onDoubleTapLike,
  });

  final Widget child;
  final VoidCallback onDoubleTapLike;

  @override
  State<JadeDoubleTapHeartOverlay> createState() =>
      _JadeDoubleTapHeartOverlayState();
}

class _JadeDoubleTapHeartOverlayState extends State<JadeDoubleTapHeartOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Offset? _tapOffset;
  Offset? _lastDownPos;
  DateTime? _lastDownAt;
  double _tilt = 0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 680),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() => _tapOffset = null);
        }
      });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handlePointerDown(PointerDownEvent event) {
    final now = DateTime.now();
    final pos = event.localPosition;
    final lastAt = _lastDownAt;
    final lastPos = _lastDownPos;
    if (lastAt != null &&
        lastPos != null &&
        now.difference(lastAt).inMilliseconds <= 320 &&
        (pos - lastPos).distance <= 32) {
      _lastDownAt = null;
      _lastDownPos = null;
      _tilt = (pos.dx.toInt().isEven ? 1 : -1) * 0.14;
      if (jadeEffectsEnabled(context)) HapticFeedback.lightImpact();
      widget.onDoubleTapLike();
      if (!jadeEffectsEnabled(context)) return;
      setState(() => _tapOffset = pos);
      _controller.forward(from: 0);
    } else {
      _lastDownAt = now;
      _lastDownPos = pos;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!jadeEffectsEnabled(context)) return widget.child;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _handlePointerDown,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          widget.child,
          if (_tapOffset != null)
            Positioned(
              left: _tapOffset!.dx - 38,
              top: _tapOffset!.dy - 38,
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _controller,
                  builder: (context, child) {
                    final t = _controller.value;
                    final scale = t < 0.28
                        ? Curves.easeOutBack.transform(t / 0.28) * 1.15
                        : 1.15 - ((t - 0.28) / 0.72) * 0.15;
                    final dy = -Curves.easeOutCubic.transform(t) * 52;
                    final opacity = t < 0.55
                        ? 1.0
                        : (1 - ((t - 0.55) / 0.45)).clamp(0.0, 1.0);
                    return Opacity(
                      opacity: opacity,
                      child: Transform.translate(
                        offset: Offset(0, dy),
                        child: Transform.rotate(
                          angle: _tilt * (1 - t * 0.4),
                          child: Transform.scale(scale: scale, child: child),
                        ),
                      ),
                    );
                  },
                  child: Container(
                    width: 76,
                    height: 76,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          const Color(0x55FF5B79),
                          const Color(0x00FF5B79),
                        ],
                      ),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.favorite_rounded,
                      size: 52,
                      color: Color(0xF0FF5B79),
                      shadows: [
                        Shadow(
                          color: Color(0x45FF5B79),
                          blurRadius: 16,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Subtle tactile press-down micro-scale for Jade Glass cards.
class JadePressScale extends StatefulWidget {
  const JadePressScale({
    super.key,
    required this.child,
    this.pressedScale = 0.978,
  });

  final Widget child;
  final double pressedScale;

  @override
  State<JadePressScale> createState() => _JadePressScaleState();
}

class _JadePressScaleState extends State<JadePressScale> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    if (!jadeEffectsEnabled(context)) return widget.child;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) {
        if (!_pressed) setState(() => _pressed = true);
      },
      onPointerUp: (_) {
        if (_pressed) setState(() => _pressed = false);
      },
      onPointerCancel: (_) {
        if (_pressed) setState(() => _pressed = false);
      },
      child: AnimatedScale(
        scale: _pressed ? widget.pressedScale : 1.0,
        duration: Duration(milliseconds: _pressed ? 95 : 150),
        curve: _pressed ? Curves.easeOut : Curves.easeOutBack,
        child: widget.child,
      ),
    );
  }
}

/// Lightweight one-shot staggered entrance for list cards (capped at first 6).
class JadeStaggeredEntrance extends StatefulWidget {
  const JadeStaggeredEntrance({
    super.key,
    required this.index,
    required this.child,
    this.offsetY = 14,
  });

  final int index;
  final Widget child;
  final double offsetY;

  @override
  State<JadeStaggeredEntrance> createState() => _JadeStaggeredEntranceState();
}

class _JadeStaggeredEntranceState extends State<JadeStaggeredEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<double> _slide;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _opacity = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _slide = Tween<double>(
      begin: widget.offsetY,
      end: 0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
    if (widget.index > 6 || _isFlutterTestEnvironment) {
      _controller.value = 1;
    } else {
      Future<void>.delayed(Duration(milliseconds: widget.index * 30), () {
        if (mounted) _controller.forward();
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!jadeEffectsEnabled(context) || _controller.value >= 1) {
      return widget.child;
    }
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) => Opacity(
        opacity: _opacity.value,
        child: Transform.translate(
          offset: Offset(0, _slide.value),
          child: child,
        ),
      ),
      child: widget.child,
    );
  }
}

/// Lightweight pop + gentle slide entrance for freshly arrived/sent chat bubbles.
class JadeMessageEntrance extends StatefulWidget {
  const JadeMessageEntrance({
    super.key,
    required this.animate,
    required this.isMe,
    required this.child,
  });

  final bool animate;
  final bool isMe;
  final Widget child;

  @override
  State<JadeMessageEntrance> createState() => _JadeMessageEntranceState();
}

class _JadeMessageEntranceState extends State<JadeMessageEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
      value: widget.animate ? 0 : 1,
    );
    if (widget.animate) _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.animate || !jadeEffectsEnabled(context)) {
      return widget.child;
    }
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = Curves.easeOutCubic.transform(_controller.value);
        final dy = (1 - t) * 12;
        final dx = (1 - t) * (widget.isMe ? 10 : -10);
        final scale = 0.93 + t * 0.07;
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(dx, dy),
            child: Transform.scale(
              scale: scale,
              alignment: widget.isMe
                  ? Alignment.bottomRight
                  : Alignment.bottomLeft,
              child: child,
            ),
          ),
        );
      },
      child: widget.child,
    );
  }
}

/// Pulsing 5-bar emerald (or coral-red when canceling) voice recording waveform.
class JadeEmeraldWaveform extends StatefulWidget {
  const JadeEmeraldWaveform({
    super.key,
    required this.active,
    this.danger = false,
    this.color,
  });

  final bool active;
  final bool danger;
  final Color? color;

  @override
  State<JadeEmeraldWaveform> createState() => _JadeEmeraldWaveformState();
}

class _JadeEmeraldWaveformState extends State<JadeEmeraldWaveform>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    AppEffectsController.instance.addListener(_onEffectsChanged);
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
  }

  void _onEffectsChanged() {
    if (mounted) _sync();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant JadeEmeraldWaveform oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    final run = widget.active && jadeContinuousMotionEnabled(context);
    if (run) {
      if (!_controller.isAnimating) _controller.repeat();
    } else if (_controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    AppEffectsController.instance.removeListener(_onEffectsChanged);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final skin = ShopSkin.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final defaultAccent = skin.suite != 0
        ? skin.spec.accent(isDark)
        : const Color(0xFF34D399);
    final color = widget.danger ? Colors.white : (widget.color ?? defaultAccent);
    const phases = [0.0, 1.1, 2.2, 3.3, 4.4];
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = _controller.value * 2 * math.pi;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < phases.length; i++)
              Container(
                width: 3,
                height: 6 + ((math.sin(t + phases[i]) + 1) * 0.5) * 12,
                margin: const EdgeInsets.symmetric(horizontal: 1.5),
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Jade mist sweeping shimmer placeholder block (safe in `flutter test`).
class JadeShimmerBox extends StatefulWidget {
  const JadeShimmerBox({
    super.key,
    required this.width,
    required this.height,
    this.radius = 10,
  });

  final double width;
  final double height;
  final double radius;

  @override
  State<JadeShimmerBox> createState() => _JadeShimmerBoxState();
}

class _JadeShimmerBoxState extends State<JadeShimmerBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    AppEffectsController.instance.addListener(_onEffectsChanged);
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1450),
    );
  }

  void _onEffectsChanged() {
    if (!mounted) return;
    if (jadeContinuousMotionEnabled(context)) {
      if (!_controller.isAnimating) _controller.repeat();
    } else if (_controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (jadeContinuousMotionEnabled(context)) {
      if (!_controller.isAnimating) _controller.repeat();
    } else if (_controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    AppEffectsController.instance.removeListener(_onEffectsChanged);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final base = palette.isDark
        ? const Color(0x3334D399)
        : const Color(0x2410B981);
    final highlight = palette.isDark
        ? const Color(0x556EE7B7)
        : const Color(0x70FFFFFF);
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final slide = -1.3 + _controller.value * 2.6;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            gradient: LinearGradient(
              begin: Alignment(slide - 0.5, -0.2),
              end: Alignment(slide + 0.5, 0.2),
              colors: [base, highlight, base],
            ),
          ),
        );
      },
    );
  }
}

/// Jade Glass loading skeleton list for Moments / Reviews / Merchants.
class JadeCardListSkeleton extends StatelessWidget {
  const JadeCardListSkeleton({super.key, this.itemCount = 3});

  final int itemCount;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      physics: const NeverScrollableScrollPhysics(),
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
      itemCount: itemCount,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (_, _) => const JadeGlassCard(
        radius: 22,
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                JadeShimmerBox(width: 44, height: 44, radius: 22),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      JadeShimmerBox(width: 118, height: 14, radius: 7),
                      SizedBox(height: 8),
                      JadeShimmerBox(width: 76, height: 11, radius: 6),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: 14),
            JadeShimmerBox(width: double.infinity, height: 13, radius: 7),
            SizedBox(height: 8),
            JadeShimmerBox(width: 210, height: 13, radius: 7),
            SizedBox(height: 14),
            Row(
              children: [
                JadeShimmerBox(width: 84, height: 84, radius: 14),
                SizedBox(width: 8),
                JadeShimmerBox(width: 84, height: 84, radius: 14),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Returns the active suite's primary gradient colors (or Jade Emerald default).
List<Color> jadePrimaryGradientColors(BuildContext context) {
  final skin = ShopSkin.of(context);
  final dark = Theme.of(context).brightness == Brightness.dark;
  if (skin.suite != 0) {
    final spec = skin.spec;
    return [
      spec.accent(dark),
      dark ? spec.accentEndDark : spec.accentEndLight,
    ];
  }
  return dark
      ? const [Color(0xFF10B981), Color(0xFF0D9488)]
      : const [Color(0xFF10B981), Color(0xFF059669)];
}

/// Returns the leading accent color for the active suite or default Jade theme.
Color jadePrimaryAccent(BuildContext context) =>
    jadePrimaryGradientColors(context).first;

/// Unified tactile gradient primary button that adapts to the active Star Shop
/// suite (or falls back to the Jade Emerald gradient).
class JadePrimaryButton extends StatelessWidget {
  const JadePrimaryButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.height = 50,
    this.borderRadius = 16,
    this.padding = const EdgeInsets.symmetric(horizontal: 18),
    this.loading = false,
    this.expand = true,
    this.gradientColors,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final double height;
  final double borderRadius;
  final EdgeInsetsGeometry padding;
  final bool loading;
  final bool expand;
  final List<Color>? gradientColors;

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final colors = gradientColors ?? jadePrimaryGradientColors(context);
    final enabled = onPressed != null && !loading;
    final effectiveColors = enabled
        ? colors
        : colors
            .map((c) => c.withValues(alpha: palette.isDark ? 0.36 : 0.42))
            .toList(growable: false);

    final content = loading
        ? const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              color: Colors.white,
            ),
          )
        : DefaultTextStyle.merge(
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.3,
            ),
            child: IconTheme.merge(
              data: const IconThemeData(color: Colors.white, size: 18),
              child: child,
            ),
          );

    return Semantics(
      button: true,
      enabled: enabled,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        height: height,
        width: expand ? double.infinity : null,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: effectiveColors,
          ),
          borderRadius: BorderRadius.circular(borderRadius),
          border: Border.all(
            color: Colors.white.withValues(alpha: enabled ? 0.28 : 0.12),
            width: 0.9,
          ),
          boxShadow: enabled
              ? [
                  BoxShadow(
                    color: colors.first.withValues(
                      alpha: palette.isDark ? 0.34 : 0.28,
                    ),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ]
              : const [],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(borderRadius),
            onTap: enabled ? onPressed : null,
            child: Padding(
              padding: padding,
              child: Center(widthFactor: expand ? null : 1, child: content),
            ),
          ),
        ),
      ),
    );
  }
}

/// Standard 36x36 Jade Glass circular icon button used in page headers.
class JadeGlassCircleButton extends StatelessWidget {
  const JadeGlassCircleButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.iconSize = 19,
    this.size = 36,
    this.color,
    this.darkOverlay = false,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final double iconSize;
  final double size;
  final Color? color;
  final bool darkOverlay;

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final bg = darkOverlay
        ? Colors.white.withValues(alpha: 0.14)
        : palette.glassCardBg;
    final border = darkOverlay
        ? Colors.white.withValues(alpha: 0.24)
        : palette.glassCardBorder;
    final fg = color ?? (darkOverlay ? Colors.white : palette.textPrimary);

    final button = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        shape: BoxShape.circle,
        border: Border.all(color: border, width: 1),
        boxShadow: darkOverlay
            ? const []
            : [
                BoxShadow(
                  color: palette.glassShadow,
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: Center(
            child: Icon(
              icon,
              size: iconSize,
              color: onPressed == null ? fg.withValues(alpha: 0.45) : fg,
            ),
          ),
        ),
      ),
    );
    if (tooltip == null || tooltip!.isEmpty) return button;
    return Tooltip(message: tooltip!, child: button);
  }
}

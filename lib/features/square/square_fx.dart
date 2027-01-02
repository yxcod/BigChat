part of 'square.dart';

/// Resolves a Star Plaza user's avatar URL cleanly:
/// - Handles server image filenames via authenticated `GlobalUtil().getImageURL`
/// - Preserves full `http(s)://` URLs through `AppConfig.resourceUrl`
/// - Falls back to the signed-in user's local `userInfoModel.avatar` when
///   `a['user'] == _me` and the payload omitted the avatar
/// - Treats default markers (`''`, `'init'`, `'👤'`, `'null'`) as no image
/// - Returns `''` safely when unauthenticated (e.g. in widget tests)
String resolveSquareAvatarUrl(Sq a) {
  final user = (a['user'] ?? '').toString().trim();
  var raw = (a['avatar'] ?? '').toString().trim();
  if (UserAvatar.isDefault(raw) && user.isNotEmpty && user == _me) {
    final local = (GlobalUtil().userInfoModel.avatar ?? '').trim();
    if (!UserAvatar.isDefault(local)) raw = local;
  }
  if (UserAvatar.isDefault(raw)) return '';
  if (raw.startsWith('http://') || raw.startsWith('https://')) {
    return AppConfig.resourceUrl(raw);
  }
  if (user.isEmpty || (GlobalUtil().token ?? '').isEmpty) return '';
  return GlobalUtil().getImageURL(user, raw);
}

/// High-contrast suite-adaptive gradient for filled white-text buttons, active
/// pills, and hero cards. Guarantees >= 4.5:1 contrast across ALL 8 suites
/// including dark-locked suites (2, 4) where `accentDark` is bright pastel.
List<Color> _sqActionGradient(BuildContext c) {
  final skin = ShopSkin.of(c);
  final dark = Theme.of(c).brightness == Brightness.dark;
  if (skin.suite == 0) {
    return dark
        ? const [Color(0xFF059669), Color(0xFF0D9488)]
        : const [Color(0xFF10B981), Color(0xFF059669)];
  }
  final spec = skin.spec;
  if (dark) {
    return [
      Color.lerp(spec.accentLight, spec.deep, 0.08)!,
      Color.lerp(spec.accentEndLight, spec.accentLight, 0.20)!,
    ];
  }
  return [spec.accentLight, spec.accentEndLight];
}

/// High-contrast suite-adaptive foreground color for icons, links, and badges
/// placed on translucent glass surfaces.
Color _sqAccentFg(BuildContext c) {
  final skin = ShopSkin.of(c);
  final dark = Theme.of(c).brightness == Brightness.dark;
  if (skin.suite == 0) return jadePrimaryAccent(c);
  return skin.spec.accent(dark);
}

/// Crisper frosted glass fill for inactive chips & inputs so labels never wash
/// out against bright or colorful suite wallpapers (e.g. suites 3, 5, 7).
Color _sqFrostedFill(BuildContext c) {
  final p = _p(c);
  if (p.isDark) {
    return Color.alphaBlend(
      Colors.white.withValues(alpha: 0.075),
      p.glassCardBg,
    );
  }
  return Color.alphaBlend(
    Colors.white.withValues(alpha: 0.62),
    p.softChipBg,
  );
}

Color _sqFrostedBorder(BuildContext c) {
  final p = _p(c);
  if (p.isDark) return Colors.white.withValues(alpha: 0.14);
  return p.accentIcon.withValues(alpha: 0.20);
}

/// Shared low-cost animation driver for all Star Plaza per-suite effects
/// (avatar sweep rings, card particles, top-edge shimmer ribbons).
/// Automatically pauses when effects are disabled, Reduce Motion is active,
/// or under `FLUTTER_TEST` so `pumpAndSettle()` never hangs.
class _SquarePulseScope extends StatefulWidget {
  const _SquarePulseScope({required this.child});
  final Widget child;

  static Animation<double>? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_SquarePulseInherited>()
        ?.pulse;
  }

  @override
  State<_SquarePulseScope> createState() => _SquarePulseScopeState();
}

class _SquarePulseScopeState extends State<_SquarePulseScope>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _controller;
  bool _resumed = true;
  bool _active = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppEffectsController.instance.addListener(_sync);
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 7800),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    if (resumed != _resumed) {
      _resumed = resumed;
      _sync();
    }
  }

  void _sync() {
    if (!mounted) return;
    final shouldRun =
        _resumed &&
        TickerMode.valuesOf(context).enabled &&
        jadeContinuousMotionEnabled(context);
    if (shouldRun) {
      if (!_controller.isAnimating) _controller.repeat();
    } else if (_controller.isAnimating) {
      _controller.stop();
    }
    if (_active != shouldRun) {
      setState(() => _active = shouldRun);
    }
  }

  @override
  void dispose() {
    AppEffectsController.instance.removeListener(_sync);
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _SquarePulseInherited(
      pulse: _active ? _controller : null,
      child: widget.child,
    );
  }
}

class _SquarePulseInherited extends InheritedWidget {
  const _SquarePulseInherited({required this.pulse, required super.child});
  final Animation<double>? pulse;

  @override
  bool updateShouldNotify(covariant _SquarePulseInherited oldWidget) =>
      oldWidget.pulse != pulse;
}

int _authorSuiteId(Sq a) {
  final palette = _style(a, 'palette');
  if (palette > 0) return palette;
  final frame = _style(a, 'frame');
  if (frame > 0) return frame;
  return _style(a, 'bubble');
}

/// Authenticated Star Plaza avatar with suite-adaptive luminous ring & ornament.
Widget _avatar(BuildContext c, Sq a, {double size = 40}) {
  final p = _p(c);
  final name = (a['name'] ?? '').toString().trim();
  final url = resolveSquareAvatarUrl(a);
  final suiteId = _authorSuiteId(a);
  final frameStyle = _style(a, 'frame');
  final pulse = _SquarePulseScope.maybeOf(c);

  final fallback = DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [p.jadeTileBg, p.tealTileBg],
      ),
    ),
    child: Center(
      child: Text(
        name.isEmpty ? '星' : name.characters.first,
        style: TextStyle(
          color: p.jadeIcon,
          fontSize: (size * 0.42).clamp(11.0, 28.0),
          fontWeight: FontWeight.w800,
        ),
      ),
    ),
  );

  final inner = ClipOval(
    child: SizedBox.square(
      dimension: size,
      child: url.isEmpty
          ? fallback
          : PhotoPreview(
              image: AppImageCache.provider(url),
              placeholder: fallback,
              thumbnailSide: 128,
              maxDecodeSide: 256,
              fit: BoxFit.cover,
              frameBuilder: (_, child, frame, _) =>
                  frame == null ? fallback : child,
              errorBuilder: (_, _, _) => fallback,
            ),
    ),
  );

  if (suiteId > 0) {
    return SizedBox.square(
      dimension: size + 7,
      child: FriendSuiteAvatarFrame(
        suiteId: suiteId,
        frameStyle: frameStyle > 0 ? frameStyle : suiteId,
        cutoutColor: p.glassCardBg,
        pulse: pulse,
        child: inner,
      ),
    );
  }

  return Container(
    width: size + 2,
    height: size + 2,
    padding: const EdgeInsets.all(1),
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: p.glassCardBorder, width: 1.2),
      boxShadow: [
        BoxShadow(
          color: p.accentIcon.withValues(alpha: p.isDark ? 0.14 : 0.10),
          blurRadius: 6,
          offset: const Offset(0, 2),
        ),
      ],
    ),
    child: inner,
  );
}

/// Top luminous shimmer ribbon that moves smoothly along the card edge for
/// equipped Star Shop suites (uses matching alpha-0 color stops for Impeller).
class _SuiteShimmerRibbon extends StatelessWidget {
  const _SuiteShimmerRibbon({
    required this.suiteId,
    required this.isDark,
    this.pulse,
  });

  final int suiteId;
  final bool isDark;
  final Animation<double>? pulse;

  @override
  Widget build(BuildContext context) {
    final spec = ShopSkin.suiteSpec(suiteId);
    final accent = spec.accent(isDark);
    final end = isDark ? spec.accentEndDark : spec.accentEndLight;
    final highlight = spec.highlight;

    Widget buildBar(double t) {
      final shift = (t * 2.4) - 1.2;
      return SizedBox(
        height: 2.5,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment(shift - 0.9, 0),
              end: Alignment(shift + 0.9, 0),
              colors: [
                accent.withValues(alpha: 0),
                accent.withValues(alpha: isDark ? 0.58 : 0.48),
                highlight.withValues(alpha: isDark ? 0.95 : 0.85),
                end.withValues(alpha: isDark ? 0.58 : 0.48),
                end.withValues(alpha: 0),
              ],
            ),
          ),
        ),
      );
    }

    if (pulse == null) return buildBar(0.5);
    return AnimatedBuilder(
      animation: pulse!,
      builder: (_, _) => buildBar(pulse!.value),
    );
  }
}

/// Gradient palette for all 8 Star Plaza / Star Hub cover styles (`0..7`).
List<Color> _sqCoverGradient(BuildContext c, int cover) {
  final p = _p(c);
  final grad = _sqActionGradient(c);
  return switch (cover.clamp(0, _covers.length - 1)) {
    0 => [
      Color.lerp(p.jadeTileBg, grad.first, p.isDark ? 0.26 : 0.14)!,
      Color.lerp(p.tealTileBg, grad.last, p.isDark ? 0.22 : 0.12)!,
    ],
    1 => [
      const Color(0xFF1E3A8A),
      Color.lerp(grad.first, const Color(0xFF7C3AED), 0.35)!,
      grad.last,
    ],
    2 => const [Color(0xFF1E1B4B), Color(0xFF312E81), Color(0xFF0E7490)],
    3 => [
      const Color(0xFF0B1120),
      const Color(0xFF112A3E),
      grad.first.withValues(alpha: 0.78),
    ],
    4 => const [Color(0xFF9D174D), Color(0xFFEC4899), Color(0xFFFDA4AF)],
    5 => const [Color(0xFF450A0A), Color(0xFFB91C1C), Color(0xFFF97316)],
    6 => const [Color(0xFF064E5E), Color(0xFF0284C7), Color(0xFF2DD4BF)],
    _ => const [Color(0xFF1C1917), Color(0xFF78350F), Color(0xFFD97706)],
  };
}

/// Custom layered cover artwork painter for all 8 Star Plaza cover styles
/// (`0: 晨雾`, `1: 极光`, `2: 星轨`, `3: 远征`, `4: 落樱`, `5: 熔岩`, `6: 碧海`, `7: 鎏金`).
class _SqCoverArtPainter extends CustomPainter {
  const _SqCoverArtPainter({
    required this.cover,
    required this.accent,
    required this.accentEnd,
    required this.highlight,
    required this.isDark,
  });

  final int cover;
  final Color accent;
  final Color accentEnd;
  final Color highlight;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = size.width;
    final h = size.height;

    if (cover == 0) {
      final glowCenter = Offset(w * 0.78, h * 0.24);
      canvas.drawCircle(
        glowCenter,
        h * 0.58,
        Paint()
          ..shader = RadialGradient(
            colors: [
              highlight.withValues(alpha: isDark ? 0.34 : 0.42),
              highlight.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: glowCenter, radius: h * 0.58)),
      );
      final ridge1 = Path()
        ..moveTo(0, h)
        ..lineTo(0, h * 0.68)
        ..quadraticBezierTo(w * 0.28, h * 0.40, w * 0.58, h * 0.64)
        ..quadraticBezierTo(w * 0.80, h * 0.80, w, h * 0.52)
        ..lineTo(w, h)
        ..close();
      canvas.drawPath(
        ridge1,
        Paint()..color = accent.withValues(alpha: isDark ? 0.22 : 0.16),
      );
      final ridge2 = Path()
        ..moveTo(0, h)
        ..lineTo(0, h * 0.82)
        ..quadraticBezierTo(w * 0.35, h * 0.56, w * 0.70, h * 0.78)
        ..quadraticBezierTo(w * 0.88, h * 0.88, w, h * 0.70)
        ..lineTo(w, h)
        ..close();
      canvas.drawPath(
        ridge2,
        Paint()..color = accentEnd.withValues(alpha: isDark ? 0.26 : 0.18),
      );
      return;
    }

    if (cover == 1) {
      final ribbon1 = Path()
        ..moveTo(-w * 0.05, h * 0.65)
        ..cubicTo(w * 0.25, h * 0.12, w * 0.55, h * 0.82, w * 1.05, h * 0.24)
        ..lineTo(w * 1.05, h * 0.56)
        ..cubicTo(w * 0.58, h * 1.04, w * 0.26, h * 0.44, -w * 0.05, h * 0.90)
        ..close();
      canvas.drawPath(
        ribbon1,
        Paint()
          ..shader = LinearGradient(
            colors: [
              highlight.withValues(alpha: 0.42),
              accentEnd.withValues(alpha: 0.32),
              accent.withValues(alpha: 0.10),
            ],
          ).createShader(Offset.zero & size),
      );
      final ribbon2 = Path()
        ..moveTo(-w * 0.05, h * 0.28)
        ..cubicTo(w * 0.32, h * 0.52, w * 0.68, h * 0.06, w * 1.05, h * 0.44)
        ..lineTo(w * 1.05, h * 0.64)
        ..cubicTo(w * 0.68, h * 0.28, w * 0.32, h * 0.72, -w * 0.05, h * 0.46)
        ..close();
      canvas.drawPath(
        ribbon2,
        Paint()..color = Colors.white.withValues(alpha: 0.16),
      );
      _drawStars(canvas, size, 10, Colors.white.withValues(alpha: 0.72));
      return;
    }

    if (cover == 2) {
      canvas.save();
      canvas.translate(w * 0.72, h * 0.44);
      canvas.rotate(-0.28);
      for (final r in const [(0.42, 0.18, 0.34), (0.62, 0.28, 0.20)]) {
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset.zero,
            width: w * r.$1,
            height: h * r.$2 * 2.2,
          ),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4
            ..color = Colors.white.withValues(alpha: r.$3),
        );
      }
      canvas.drawCircle(
        Offset.zero,
        14,
        Paint()
          ..shader = RadialGradient(
            colors: [
              Colors.white.withValues(alpha: 0.85),
              highlight.withValues(alpha: 0.35),
              highlight.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: Offset.zero, radius: 14)),
      );
      canvas.restore();
      _drawStars(canvas, size, 14, Colors.white.withValues(alpha: 0.78));
      return;
    }

    if (cover == 3) {
      final stripePaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withValues(alpha: 0),
            highlight.withValues(alpha: 0.22),
            accent.withValues(alpha: 0),
          ],
        ).createShader(Offset.zero & size);
      canvas.drawRect(Offset.zero & size, stripePaint);
      return;
    }

    if (cover == 4) {
      // 落樱: soft sunset bloom + floating sakura petal arcs
      final sun = Offset(w * 0.82, h * 0.26);
      canvas.drawCircle(
        sun,
        h * 0.62,
        Paint()
          ..shader = RadialGradient(
            colors: [
              const Color(0xFFFFF1F2).withValues(alpha: 0.48),
              const Color(0xFFFFF1F2).withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: sun, radius: h * 0.62)),
      );
      final petalPaint = Paint()..color = Colors.white.withValues(alpha: 0.34);
      for (final pt in const [
        (0.18, 0.28, -0.4, 11.0),
        (0.38, 0.68, 0.5, 9.0),
        (0.62, 0.22, -0.2, 12.0),
        (0.76, 0.64, 0.6, 10.0),
        (0.88, 0.36, -0.5, 8.5),
      ]) {
        canvas.save();
        canvas.translate(w * pt.$1, h * pt.$2);
        canvas.rotate(pt.$3);
        canvas.drawOval(
          Rect.fromCenter(center: Offset.zero, width: pt.$4, height: pt.$4 * 0.55),
          petalPaint,
        );
        canvas.restore();
      }
      return;
    }

    if (cover == 5) {
      // 熔岩: diagonal fiery energy strata + ember sparks
      final lava = Path()
        ..moveTo(0, h)
        ..lineTo(0, h * 0.72)
        ..quadraticBezierTo(w * 0.40, h * 0.42, w, h * 0.62)
        ..lineTo(w, h)
        ..close();
      canvas.drawPath(
        lava,
        Paint()
          ..shader = LinearGradient(
            colors: [
              const Color(0xFFFDE047).withValues(alpha: 0.32),
              const Color(0xFFFB923C).withValues(alpha: 0.26),
            ],
          ).createShader(Offset.zero & size),
      );
      _drawStars(canvas, size, 12, const Color(0xFFFDE68A).withValues(alpha: 0.80));
      return;
    }

    if (cover == 6) {
      // 碧海: layered translucent waves + rising pearl bubbles
      final wave = Path()
        ..moveTo(0, h * 0.70)
        ..cubicTo(w * 0.25, h * 0.48, w * 0.62, h * 0.88, w, h * 0.56)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close();
      canvas.drawPath(
        wave,
        Paint()..color = const Color(0xFF99F6E4).withValues(alpha: 0.22),
      );
      final ring = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Colors.white.withValues(alpha: 0.42);
      for (final b in const [(0.22, 0.36, 6.0), (0.70, 0.28, 9.0), (0.82, 0.62, 5.0), (0.52, 0.44, 4.0)]) {
        canvas.drawCircle(Offset(w * b.$1, h * b.$2), b.$3, ring);
      }
      return;
    }

    // 7: 鎏金 — royal geometric sunburst lines + champagne-gold corner crest
    final gold = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..color = const Color(0xFFFDE68A).withValues(alpha: 0.28);
    final pivot = Offset(w * 0.84, h * 0.30);
    for (final r in const [28.0, 52.0, 78.0]) {
      canvas.drawCircle(pivot, r, gold);
    }
    _drawStars(canvas, size, 12, const Color(0xFFFEF08A).withValues(alpha: 0.72));
  }

  void _drawStars(Canvas canvas, Size size, int count, Color color) {
    final p = Paint()..color = color;
    for (int i = 0; i < count; i++) {
      final fx = ((i * 73 + 19) % 97) / 97.0;
      final fy = ((i * 41 + 11) % 79) / 79.0;
      final r = (i % 3 == 0) ? 1.8 : 1.1;
      canvas.drawCircle(Offset(size.width * fx, size.height * fy), r, p);
    }
  }

  @override
  bool shouldRepaint(covariant _SqCoverArtPainter old) =>
      old.cover != cover ||
      old.accent != accent ||
      old.accentEnd != accentEnd ||
      old.isDark != isDark;
}

/// Scheme A Magazine Card shell that adapts visually to an author's or
/// viewer's Star Shop suite with distinct per-suite tinted glass, luminous
/// shimmer ribbon, and animated ambient motif particles.
class _SuiteCardShell extends StatelessWidget {
  const _SuiteCardShell({
    required this.child,
    this.suiteId = 0,
    this.seed = 0,
    this.padding = const EdgeInsets.fromLTRB(15, 14, 15, 8),
    this.borderRadius = 22,
  });

  final Widget child;
  final int suiteId;
  final int seed;
  final EdgeInsetsGeometry padding;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final p = _p(context);
    final dark = p.isDark;
    final pulse = _SquarePulseScope.maybeOf(context);
    final radius = BorderRadius.circular(borderRadius);

    if (suiteId <= 0) {
      return JadeGlassCard(
        radius: borderRadius,
        padding: EdgeInsets.zero,
        child: Stack(
          children: [
            Positioned(
              left: 20,
              right: 20,
              top: 0,
              child: Container(
                height: 1.1,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      p.accentIcon.withValues(alpha: 0),
                      p.accentIcon.withValues(alpha: dark ? 0.28 : 0.20),
                      p.accentIcon.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
            Padding(padding: padding, child: child),
          ],
        ),
      );
    }

    final spec = ShopSkin.suiteSpec(suiteId);
    final accent = spec.accent(dark);
    final accentEnd = dark ? spec.accentEndDark : spec.accentEndLight;
    final tintBg = Color.alphaBlend(
      accent.withValues(alpha: dark ? 0.12 : 0.065),
      p.glassCardBg,
    );
    final tintEnd = Color.alphaBlend(
      accentEnd.withValues(alpha: dark ? 0.10 : 0.048),
      p.glassCardBg,
    );

    return Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [tintBg, p.glassCardBg, tintEnd],
        ),
        border: Border.all(
          color: accent.withValues(alpha: dark ? 0.44 : 0.30),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: dark ? 0.16 : 0.10),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: FriendSuiteRowFxOverlay(
                  suiteId: suiteId,
                  seed: seed,
                  isDark: dark,
                  pulse: pulse,
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: IgnorePointer(
                child: _SuiteShimmerRibbon(
                  suiteId: suiteId,
                  isDark: dark,
                  pulse: pulse,
                ),
              ),
            ),
            Padding(padding: padding, child: child),
          ],
        ),
      ),
    );
  }
}

/// Compact micro pill badge for levels, official titles, floors, roles, and flags.
Widget _sqBadge(
  BuildContext c,
  String text, {
  IconData? icon,
  Color? color,
  Color? bg,
  bool filled = false,
}) {
  final p = _p(c);
  final accent = color ?? _sqAccentFg(c);
  final fill = filled
      ? (color ?? _sqActionGradient(c).first)
      : (bg ?? accent.withValues(alpha: p.isDark ? 0.22 : 0.12));
  final fg = filled ? Colors.white : accent;
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
    decoration: BoxDecoration(
      color: fill,
      borderRadius: BorderRadius.circular(999),
      border: filled
          ? null
          : Border.all(
              color: accent.withValues(alpha: p.isDark ? 0.38 : 0.24),
              width: 0.85,
            ),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 11.5, color: fg),
          const SizedBox(width: 3),
        ],
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: fg,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              height: 1.15,
            ),
          ),
        ),
      ],
    ),
  );
}

/// 3D-feel tactile gradient squircle icon badge with top specular highlight
/// and soft colored halo shadow.
Widget _sqGlowSquircle({
  required IconData icon,
  required Color tint,
  Color? tintEnd,
  double size = 36,
  double iconSize = 18,
  double radius = 11,
}) {
  final end = tintEnd ?? Color.lerp(tint, Colors.black, 0.16)!;
  return Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color.lerp(tint, Colors.white, 0.14)!,
          tint,
          end,
        ],
      ),
      border: Border.all(
        color: Colors.white.withValues(alpha: 0.34),
        width: 0.9,
      ),
      boxShadow: [
        BoxShadow(
          color: tint.withValues(alpha: 0.32),
          blurRadius: 8,
          offset: const Offset(0, 3),
        ),
      ],
    ),
    child: Icon(icon, size: iconSize, color: Colors.white),
  );
}

/// Tactile 38×38 header glass action button with subtle semantic icon tint
/// and specular rim highlight.
Widget _sqHeaderAction(
  BuildContext c, {
  required IconData icon,
  required String tooltip,
  required VoidCallback? onPressed,
  Color? iconTint,
  int badgeCount = 0,
  bool accentRing = false,
}) {
  final p = _p(c);
  final accent = iconTint ?? _sqAccentFg(c);
  final button = Tooltip(
    message: tooltip,
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: p.isDark
                  ? [
                      Color.alphaBlend(
                        accent.withValues(alpha: 0.18),
                        p.glassCardBg,
                      ),
                      p.glassCardBg,
                    ]
                  : [
                      Colors.white.withValues(alpha: 0.94),
                      Color.alphaBlend(
                        accent.withValues(alpha: 0.08),
                        p.softChipBg,
                      ),
                    ],
            ),
            border: Border.all(
              color: accentRing
                  ? accent.withValues(alpha: p.isDark ? 0.58 : 0.45)
                  : _sqFrostedBorder(c),
              width: accentRing ? 1.3 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: accent.withValues(alpha: p.isDark ? 0.18 : 0.12),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Icon(
            icon,
            size: 19.5,
            color: onPressed == null
                ? p.textSecondary.withValues(alpha: 0.45)
                : accent,
          ),
        ),
      ),
    ),
  );
  if (badgeCount <= 0) return button;
  return Badge.count(
    count: badgeCount,
    backgroundColor: const Color(0xFFEF4444),
    textColor: Colors.white,
    offset: const Offset(-2, 2),
    child: button,
  );
}

/// Large, expressive primary channel pill for the Star Plaza feed header.
Widget _sqChannelTab(
  BuildContext c, {
  required String label,
  required IconData icon,
  required Color tint,
  required bool active,
  required VoidCallback onTap,
}) {
  final p = _p(c);
  final grad = _sqActionGradient(c);
  return Material(
    color: Colors.transparent,
    child: InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.symmetric(
          horizontal: active ? 15 : 13,
          vertical: 8.5,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          gradient: active
              ? LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: grad,
                )
              : null,
          color: active ? null : _sqFrostedFill(c),
          border: Border.all(
            color: active
                ? Colors.white.withValues(alpha: p.isDark ? 0.28 : 0.45)
                : _sqFrostedBorder(c),
            width: active ? 1.15 : 1,
          ),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: grad.first.withValues(alpha: p.isDark ? 0.42 : 0.30),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ]
              : [
                  BoxShadow(
                    color: Colors.black.withValues(
                      alpha: p.isDark ? 0.14 : 0.04,
                    ),
                    blurRadius: 5,
                    offset: const Offset(0, 2),
                  ),
                ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: active ? 17 : 16,
              color: active ? Colors.white : tint,
            ),
            const SizedBox(width: 5.5),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: active ? 15.5 : 14.5,
                fontWeight: active ? FontWeight.w900 : FontWeight.w700,
                color: active ? Colors.white : p.textPrimary,
                height: 1.12,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Suite-adaptive pill chip used across channels, tags, hub filters, and forms.
Widget _chip(
  BuildContext c,
  String label,
  VoidCallback onTap, {
  bool active = false,
  IconData? icon,
  Color? iconColor,
  double fontSize = 13.5,
}) {
  final p = _p(c);
  final grad = _sqActionGradient(c);
  final accentFg = iconColor ?? _sqAccentFg(c);
  return Material(
    color: Colors.transparent,
    child: InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: EdgeInsets.symmetric(
          horizontal: icon != null ? 12 : 14,
          vertical: 7.5,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          gradient: active
              ? LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: grad,
                )
              : null,
          color: active ? null : _sqFrostedFill(c),
          border: Border.all(
            color: active
                ? Colors.white.withValues(alpha: p.isDark ? 0.25 : 0.40)
                : _sqFrostedBorder(c),
            width: 1,
          ),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: grad.first.withValues(alpha: p.isDark ? 0.36 : 0.26),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 15.5,
                color: active ? Colors.white : accentFg,
              ),
              const SizedBox(width: 5),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: fontSize,
                  fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                  color: active ? Colors.white : p.textPrimary,
                  height: 1.15,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Visual 8-card cover selector shared by Profile Editor and Hub Editor.
Widget _sqCoverSelector(
  BuildContext c, {
  required int selected,
  required ValueChanged<int> onSelect,
}) {
  final p = _p(c);
  final accent = _sqAccentFg(c);
  final grad = _sqActionGradient(c);
  const icons = [
    Icons.wb_twilight_rounded,
    Icons.auto_awesome_rounded,
    Icons.blur_circular_rounded,
    Icons.rocket_launch_rounded,
    Icons.local_florist_rounded,
    Icons.local_fire_department_rounded,
    Icons.waves_rounded,
    Icons.workspace_premium_rounded,
  ];
  return LayoutBuilder(
    builder: (ctx, box) {
      final cols = box.maxWidth >= 250 ? 4 : 2;
      final itemW = (box.maxWidth - (cols - 1) * 8) / cols;
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (var i = 0; i < _covers.length; i++)
            SizedBox(
              width: itemW,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => onSelect(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: selected == i
                          ? accent.withValues(alpha: p.isDark ? 0.22 : 0.12)
                          : _sqFrostedFill(c),
                      border: Border.all(
                        color: selected == i ? accent : _sqFrostedBorder(c),
                        width: selected == i ? 1.6 : 1,
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: double.infinity,
                          height: 36,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(9),
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: _sqCoverGradient(ctx, i),
                            ),
                          ),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Icon(
                                icons[i],
                                size: 17,
                                color: i == 0
                                    ? accent
                                    : Colors.white.withValues(alpha: 0.92),
                              ),
                              if (selected == i)
                                Positioned(
                                  right: 4,
                                  top: 4,
                                  child: Container(
                                    width: 14,
                                    height: 14,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: grad.first,
                                    ),
                                    child: const Icon(
                                      Icons.check_rounded,
                                      size: 10,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          _covers[i],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: selected == i
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: selected == i ? accent : p.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

final _hubAvatarMemoryCache = <String, Uint8List>{};
final _hubAvatarPending = <String, Future<Uint8List>>{};

Future<Uint8List> _loadHubAvatarBytes(int hubId, Sq avatar) {
  final key = '$hubId:${avatar['key']}';
  final hit = _hubAvatarMemoryCache[key];
  if (hit != null) return Future.value(hit);
  return _hubAvatarPending.putIfAbsent(key, () async {
    try {
      final data = await _bytes(hubId, avatar);
      if (_hubAvatarMemoryCache.length >= 64) {
        _hubAvatarMemoryCache.remove(_hubAvatarMemoryCache.keys.first);
      }
      _hubAvatarMemoryCache[key] = data;
      return data;
    } finally {
      _hubAvatarPending.remove(key);
    }
  });
}

/// Renders a Star Hub's custom uploaded avatar (local file preview or cached
/// chunked server image), gracefully falling back to the stylized emblem.
class _HubAvatar extends StatefulWidget {
  const _HubAvatar({
    required this.hub,
    required this.size,
    required this.radius,
    this.localPath,
  });

  final Sq hub;
  final double size;
  final double radius;
  final String? localPath;

  @override
  State<_HubAvatar> createState() => _HubAvatarState();
}

class _HubAvatarState extends State<_HubAvatar> {
  Future<Uint8List>? _future;
  String _loadedKey = '';

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant _HubAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    if ((widget.localPath ?? '').isNotEmpty) {
      _future = null;
      _loadedKey = '';
      return;
    }
    final av = widget.hub['avatar'];
    final id = widget.hub['id'];
    if (av is Map && id is int && (av['key'] ?? '').toString().isNotEmpty) {
      final k = '$id:${av['key']}';
      if (_loadedKey != k) {
        _loadedKey = k;
        _future = _loadHubAvatarBytes(id, Sq.from(av));
      }
    } else {
      _future = null;
      _loadedKey = '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final grad = _sqActionGradient(context);
    final fallback = Container(
      width: widget.size,
      height: widget.size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(widget.radius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: grad,
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.36),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: grad.first.withValues(alpha: 0.28),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Icon(
        widget.hub['closed'] == true
            ? Icons.lock_rounded
            : widget.hub['category'] == '游戏'
            ? Icons.sports_esports_rounded
            : Icons.hub_rounded,
        color: Colors.white,
        size: widget.size * 0.48,
      ),
    );

    Widget wrapImage(Widget img) => Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(widget.radius),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.55),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.22),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: img,
    );

    final path = widget.localPath ?? '';
    if (path.isNotEmpty) {
      return wrapImage(
        Image.file(
          File(path),
          fit: BoxFit.cover,
          cacheWidth: 256,
          errorBuilder: (_, _, _) => fallback,
        ),
      );
    }

    final future = _future;
    if (future == null) return fallback;

    final av = widget.hub['avatar'];
    final id = widget.hub['id'];
    final cached = (av is Map && id is int)
        ? _hubAvatarMemoryCache['$id:${av['key']}']
        : null;
    if (cached != null) {
      return wrapImage(
        Image.memory(
          cached,
          fit: BoxFit.cover,
          cacheWidth: 256,
          errorBuilder: (_, _, _) => fallback,
        ),
      );
    }

    return FutureBuilder<Uint8List>(
      future: future,
      builder: (_, snap) {
        if (!snap.hasData) return fallback;
        return wrapImage(
          Image.memory(
            snap.data!,
            fit: BoxFit.cover,
            cacheWidth: 256,
            errorBuilder: (_, _, _) => fallback,
          ),
        );
      },
    );
  }
}

/// Floating bottom-right suite-adaptive gradient compose pill FAB with
/// circular luminous icon gem and subtle animated shimmer sheen.
class _SqComposeFab extends StatelessWidget {
  const _SqComposeFab({required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final p = _p(context);
    final skin = ShopSkin.of(context);
    final colors = _sqActionGradient(context);
    final accent = colors.first;
    final pulse = _SquarePulseScope.maybeOf(context);
    final icon = skin.suite > 0
        ? friendSuiteMotifIcon(skin.spec.ambientMotif)
        : Icons.auto_awesome_rounded;

    Widget buildBody(double phase) {
      final sheenPos = (phase * 2.6) - 1.3;
      return Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: colors,
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: p.isDark ? 0.34 : 0.52),
            width: 1.15,
          ),
          boxShadow: [
            BoxShadow(
              color: accent.withValues(alpha: p.isDark ? 0.50 : 0.38),
              blurRadius: 18,
              spreadRadius: 1,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: Stack(
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment(sheenPos - 0.55, -1),
                        end: Alignment(sheenPos + 0.55, 1),
                        colors: [
                          Colors.white.withValues(alpha: 0),
                          Colors.white.withValues(alpha: 0.22),
                          Colors.white.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 9, 18, 9),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.24),
                      ),
                      child: Icon(icon, size: 16, color: Colors.white),
                    ),
                    const SizedBox(width: 7),
                    const Text(
                      '发帖',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(999),
        child: pulse == null
            ? buildBody(0.35)
            : AnimatedBuilder(
                animation: pulse,
                builder: (_, _) => buildBody(pulse.value),
              ),
      ),
    );
  }
}

/// Unified segmented pill switcher matching Boards 2 & 3 with optional icons.
Widget _sqSegmentedBar<T>(
  BuildContext c, {
  required List<(T, String)> items,
  required T selected,
  required ValueChanged<T> onSelect,
  Map<T, IconData>? icons,
}) {
  final p = _p(c);
  final grad = _sqActionGradient(c);
  final accent = _sqAccentFg(c);
  return Container(
    padding: const EdgeInsets.all(3.5),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(999),
      color: _sqFrostedFill(c),
      border: Border.all(color: _sqFrostedBorder(c)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final item in items)
          Flexible(
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () => onSelect(item.$1),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 6.5,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    gradient: selected == item.$1
                        ? LinearGradient(colors: grad)
                        : null,
                    boxShadow: selected == item.$1
                        ? [
                            BoxShadow(
                              color: grad.first.withValues(alpha: 0.28),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (icons != null && icons[item.$1] != null) ...[
                        Icon(
                          icons[item.$1],
                          size: 14,
                          color: selected == item.$1 ? Colors.white : accent,
                        ),
                        const SizedBox(width: 4),
                      ],
                      Flexible(
                        child: Text(
                          item.$2,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: selected == item.$1
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: selected == item.$1
                                ? Colors.white
                                : p.textPrimary.withValues(alpha: 0.78),
                          ),
                        ),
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

/// Scheme A "我的广场" sheet matching Board 2 Right Panel:
/// - Tinted creator header card with avatar, nickname, suite badge & quick profile link
/// - Compact horizontal 2×2 Bento grid (tinted icon badge + title/subtitle)
/// - Cohesive bottom settings card with matching colored icon badges + hairline divider
Future<String?> _showMySquareSheet(BuildContext c) {
  final skin = ShopSkin.of(c);
  final displayName = (GlobalUtil().userInfoModel.nickName ?? '').trim();
  final meAvatar = {
    'user': _me,
    'name': displayName.isEmpty ? _me : displayName,
    'avatar': GlobalUtil().userInfoModel.avatar ?? '',
    'palette': skin.suite,
    'frame': skin.suite,
  };

  Widget bentoTile(
    BuildContext s, {
    required String label,
    required String sub,
    required IconData icon,
    required Color tint,
  }) {
    final sp = _p(s);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => Navigator.pop(s, label),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: _sqFrostedFill(s),
            border: Border.all(
              color: tint.withValues(alpha: sp.isDark ? 0.34 : 0.22),
            ),
          ),
          child: Row(
            children: [
              _sqGlowSquircle(
                icon: icon,
                tint: tint,
                size: 36,
                iconSize: 18,
                radius: 11,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: sp.textPrimary,
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(height: 1.5),
                    Text(
                      sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: sp.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget settingRow(
    BuildContext s, {
    required String label,
    required String sub,
    required IconData icon,
    required Color tint,
  }) {
    final sp = _p(s);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => Navigator.pop(s, label),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Row(
            children: [
              _sqGlowSquircle(
                icon: icon,
                tint: tint,
                size: 32,
                iconSize: 16.5,
                radius: 10,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: sp.textPrimary,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: sp.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 19,
                color: sp.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }

  return showAppSheet<String>(
    context: c,
    builder: (s) {
      final sp = _p(s);
      final accent = _sqAccentFg(s);
      final grad = _sqActionGradient(s);
      return AppSheet(
        title: Row(
          children: [
            Expanded(
              child: Text(
                '我的广场',
                style: TextStyle(
                  color: sp.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            JadeGlassCircleButton(
              icon: Icons.close_rounded,
              size: 32,
              iconSize: 17,
              onPressed: () => Navigator.pop(s),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => Navigator.pop(s, '我的主页'),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        grad.first.withValues(alpha: sp.isDark ? 0.28 : 0.14),
                        grad.last.withValues(alpha: sp.isDark ? 0.16 : 0.08),
                      ],
                    ),
                    border: Border.all(
                      color: accent.withValues(alpha: sp.isDark ? 0.36 : 0.24),
                    ),
                  ),
                  child: Row(
                    children: [
                      _avatar(s, meAvatar, size: 40),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              meAvatar['name'].toString(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: sp.textPrimary,
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 2),
                            if (skin.suite > 0)
                              FriendSuiteBadgePill(
                                suiteId: skin.suite,
                                isDark: sp.isDark,
                              )
                            else
                              Text(
                                '查看作品、装扮与成长',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: sp.textSecondary,
                                  fontSize: 11.5,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '主页',
                        style: TextStyle(
                          color: accent,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 17,
                        color: accent,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 11),
            LayoutBuilder(
              builder: (ctx, box) {
                final cols = box.maxWidth >= 260 ? 2 : 1;
                final w = (box.maxWidth - (cols - 1) * 9) / cols;
                return Wrap(
                  spacing: 9,
                  runSpacing: 9,
                  children: [
                    SizedBox(
                      width: w,
                      child: bentoTile(
                        ctx,
                        label: '我的主页',
                        sub: '作品与装扮',
                        icon: Icons.person_rounded,
                        tint: accent,
                      ),
                    ),
                    SizedBox(
                      width: w,
                      child: bentoTile(
                        ctx,
                        label: '收藏夹',
                        sub: '珍藏灵感帖',
                        icon: Icons.bookmark_rounded,
                        tint: const Color(0xFFF59E0B),
                      ),
                    ),
                    SizedBox(
                      width: w,
                      child: bentoTile(
                        ctx,
                        label: '浏览历史',
                        sub: '最近看过',
                        icon: Icons.history_rounded,
                        tint: const Color(0xFF0EA5E9),
                      ),
                    ),
                    SizedBox(
                      width: w,
                      child: bentoTile(
                        ctx,
                        label: '草稿箱',
                        sub: '继续编辑',
                        icon: Icons.edit_note_rounded,
                        tint: const Color(0xFF8B5CF6),
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 11),
            Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                color: _sqFrostedFill(s),
                border: Border.all(color: _sqFrostedBorder(s)),
              ),
              child: Column(
                children: [
                  settingRow(
                    s,
                    label: '兴趣与隐私',
                    sub: '推荐偏好、同城与屏蔽管理',
                    icon: Icons.tune_rounded,
                    tint: accent,
                  ),
                  Divider(
                    height: 1,
                    indent: 54,
                    endIndent: 12,
                    color: sp.divider,
                  ),
                  settingRow(
                    s,
                    label: '通知设置',
                    sub: '站内提醒与系统推送矩阵',
                    icon: Icons.notifications_active_rounded,
                    tint: const Color(0xFFF97316),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// Sculpted asymmetric "Star-Wing" publish button for SquareComposer's AppBar:
/// leaf-bevel silhouette (18px / 7px opposing corners), 3-stop suite gradient,
/// luminous specular rim, animated metallic sheen, and tilted launch-arrow gem.
class _SqPublishButton extends StatelessWidget {
  const _SqPublishButton({
    required this.label,
    required this.onPressed,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  static const _wingRadius = BorderRadius.only(
    topLeft: Radius.circular(18),
    bottomRight: Radius.circular(18),
    topRight: Radius.circular(7),
    bottomLeft: Radius.circular(7),
  );

  @override
  Widget build(BuildContext context) {
    final p = _p(context);
    final colors = _sqActionGradient(context);
    final skin = ShopSkin.of(context);
    final highlight = skin.spec.highlight;
    final pulse = _SquarePulseScope.maybeOf(context);
    final enabled = onPressed != null && !loading;

    Widget buildShape(double phase) {
      final sheenPos = (phase * 2.8) - 1.4;
      return AnimatedOpacity(
        duration: const Duration(milliseconds: 160),
        opacity: enabled ? 1.0 : 0.56,
        child: Container(
          height: 36,
          decoration: BoxDecoration(
            borderRadius: _wingRadius,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.lerp(colors.first, highlight, 0.14)!,
                colors.first,
                colors.last,
              ],
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: p.isDark ? 0.34 : 0.56),
              width: 1.15,
            ),
            boxShadow: [
              BoxShadow(
                color: colors.first.withValues(alpha: p.isDark ? 0.48 : 0.36),
                blurRadius: 13,
                spreadRadius: 0.5,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: _wingRadius,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment(sheenPos - 0.65, -1),
                          end: Alignment(sheenPos + 0.65, 1),
                          colors: [
                            Colors.white.withValues(alpha: 0),
                            Colors.white.withValues(alpha: 0.28),
                            Colors.white.withValues(alpha: 0),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 10,
                  right: 10,
                  top: 0.8,
                  child: IgnorePointer(
                    child: Container(
                      height: 1.2,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.white.withValues(alpha: 0),
                            Colors.white.withValues(alpha: 0.55),
                            Colors.white.withValues(alpha: 0),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (loading)
                        const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      else
                        Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white.withValues(alpha: 0.22),
                          ),
                          child: Transform.rotate(
                            angle: -0.45,
                            child: const Icon(
                              Icons.send_rounded,
                              size: 11.5,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      const SizedBox(width: 6),
                      Text(
                        label,
                        maxLines: 1,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: enabled ? onPressed : null,
        borderRadius: _wingRadius,
        child: pulse == null
            ? buildShape(0.32)
            : AnimatedBuilder(
                animation: pulse,
                builder: (_, _) => buildShape(pulse.value),
              ),
      ),
    );
  }
}

/// Data descriptor for Scheme A tactile bottom-sheet actions (`帖子选项` / `圈内管理`).
class _SqSheetAction {
  const _SqSheetAction({
    required this.id,
    required this.label,
    required this.icon,
    required this.tint,
    this.subtitle,
    this.danger = false,
  });

  final String id;
  final String label;
  final IconData icon;
  final Color tint;
  final String? subtitle;
  final bool danger;
}

/// Scheme A tactile bottom sheet: top row of 3D colorful squircle quick tiles
/// + bottom frosted safety/danger grouped card. Adapts cleanly across all 8
/// Star Shop suites (dark & light) and 320px narrow accessibility scales.
Future<String?> _showSqActionSheet(
  BuildContext c, {
  required String title,
  required List<_SqSheetAction> quick,
  required List<_SqSheetAction> rows,
}) {
  return showAppSheet<String>(
    context: c,
    builder: (s) {
      final sp = _p(s);
      final allDanger = rows.isNotEmpty && rows.every((r) => r.danger);
      return AppSheet(
        title: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  color: sp.textPrimary,
                  fontSize: 17.5,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            JadeGlassCircleButton(
              icon: Icons.close_rounded,
              size: 32,
              iconSize: 17,
              onPressed: () => Navigator.pop(s),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (quick.isNotEmpty) ...[
              LayoutBuilder(
                builder: (ctx, box) {
                  final count = quick.length;
                  final cols = box.maxWidth < 290 && count > 2 ? 2 : count;
                  const gap = 8.0;
                  final itemW = (box.maxWidth - gap * (cols - 1)) / cols;
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      for (final q in quick)
                        SizedBox(
                          width: itemW,
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: () => Navigator.pop(s, q.id),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 11,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(16),
                                  color: _sqFrostedFill(ctx),
                                  border: Border.all(
                                    color: q.tint.withValues(
                                      alpha: sp.isDark ? 0.30 : 0.20,
                                    ),
                                  ),
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _sqGlowSquircle(
                                      icon: q.icon,
                                      tint: q.tint,
                                      size: 40,
                                      iconSize: 20,
                                      radius: 13,
                                    ),
                                    const SizedBox(height: 7),
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        q.label,
                                        maxLines: 1,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: sp.textPrimary,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
              if (rows.isNotEmpty) const SizedBox(height: 12),
            ],
            if (rows.isNotEmpty)
              Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(17),
                  color: allDanger
                      ? sp.dangerFg.withValues(
                          alpha: sp.isDark ? 0.14 : 0.07,
                        )
                      : _sqFrostedFill(s),
                  border: Border.all(
                    color: allDanger
                        ? sp.dangerFg.withValues(
                            alpha: sp.isDark ? 0.36 : 0.24,
                          )
                        : _sqFrostedBorder(s),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < rows.length; i++) ...[
                      if (i > 0)
                        Divider(
                          height: 1,
                          indent: 54,
                          endIndent: 12,
                          color: sp.divider,
                        ),
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: () => Navigator.pop(s, rows[i].id),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 11,
                            ),
                            child: Row(
                              children: [
                                _sqGlowSquircle(
                                  icon: rows[i].icon,
                                  tint: rows[i].tint,
                                  size: 32,
                                  iconSize: 16,
                                  radius: 10,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        rows[i].label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: rows[i].danger
                                              ? sp.dangerFg
                                              : sp.textPrimary,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 14,
                                        ),
                                      ),
                                      if (rows[i].subtitle != null)
                                        Text(
                                          rows[i].subtitle!,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: sp.textSecondary,
                                            fontSize: 11,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 19,
                                  color: rows[i].danger
                                      ? sp.dangerFg.withValues(alpha: 0.72)
                                      : sp.textSecondary,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      );
    },
  );
}

/// Tactile frosted input box replacing raw bottom-underlined fields.
Widget _sqGlassBox(
  BuildContext c, {
  required Widget child,
  EdgeInsetsGeometry padding = const EdgeInsets.symmetric(
    horizontal: 12,
    vertical: 2,
  ),
  double radius = 16,
}) {
  return Container(
    padding: padding,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      color: _sqFrostedFill(c),
      border: Border.all(color: _sqFrostedBorder(c)),
    ),
    child: child,
  );
}

/// Returns a suite-tinted rounded gradient progress bar (used in Profile & Roster).
Widget _sqProgressBar(BuildContext c, double value) {
  final grad = _sqActionGradient(c);
  final clamped = value.clamp(0.0, 1.0);
  return ClipRRect(
    borderRadius: BorderRadius.circular(999),
    child: Container(
      height: 8,
      color: _sqFrostedFill(c),
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: clamped < 0.04 && clamped > 0 ? 0.04 : clamped,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            gradient: LinearGradient(colors: grad),
          ),
          child: const SizedBox.expand(),
        ),
      ),
    ),
  );
}

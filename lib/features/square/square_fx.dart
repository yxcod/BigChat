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
      border: Border.all(color: p.glassCardBorder, width: 1.1),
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
        height: 2.2,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment(shift - 0.9, 0),
              end: Alignment(shift + 0.9, 0),
              colors: [
                accent.withValues(alpha: 0),
                accent.withValues(alpha: isDark ? 0.55 : 0.45),
                highlight.withValues(alpha: isDark ? 0.92 : 0.80),
                end.withValues(alpha: isDark ? 0.55 : 0.45),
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
      accent.withValues(alpha: dark ? 0.11 : 0.065),
      p.glassCardBg,
    );
    final tintEnd = Color.alphaBlend(
      accentEnd.withValues(alpha: dark ? 0.09 : 0.045),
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
          width: 1.25,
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
  final accent = color ?? p.accentIcon;
  final fill = filled
      ? accent
      : (bg ?? accent.withValues(alpha: p.isDark ? 0.20 : 0.11));
  final fg = filled ? Colors.white : accent;
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
    decoration: BoxDecoration(
      color: fill,
      borderRadius: BorderRadius.circular(999),
      border: filled
          ? null
          : Border.all(
              color: accent.withValues(alpha: p.isDark ? 0.36 : 0.22),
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

/// Suite-adaptive pill chip used across channels, tags, hub filters, and forms.
Widget _chip(
  BuildContext c,
  String label,
  VoidCallback onTap, {
  bool active = false,
  IconData? icon,
}) {
  final p = _p(c);
  final grad = jadePrimaryGradientColors(c);
  final accent = grad.first;
  return Material(
    color: Colors.transparent,
    child: InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: EdgeInsets.symmetric(
          horizontal: icon != null ? 11 : 13,
          vertical: 7,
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
          color: active ? null : p.softChipBg,
          border: Border.all(
            color: active
                ? accent.withValues(alpha: 0.35)
                : p.softChipBorder,
            width: 1,
          ),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: accent.withValues(alpha: p.isDark ? 0.30 : 0.22),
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
                size: 15,
                color: active ? Colors.white : p.accentIcon,
              ),
              const SizedBox(width: 5),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w600,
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

/// Visual 4-card cover selector shared by Profile Editor and Hub Editor.
Widget _sqCoverSelector(
  BuildContext c, {
  required int selected,
  required ValueChanged<int> onSelect,
}) {
  final p = _p(c);
  final accent = jadePrimaryAccent(c);
  final palettes = [
    [p.jadeTileBg, p.tealTileBg],
    [const Color(0xFF1E3A8A).withValues(alpha: 0.72), accent.withValues(alpha: 0.72)],
    [const Color(0xFF312E81).withValues(alpha: 0.78), const Color(0xFF0E7490).withValues(alpha: 0.72)],
    [const Color(0xFF0F172A).withValues(alpha: 0.86), const Color(0xFF115E59).withValues(alpha: 0.78)],
  ];
  const icons = [
    Icons.wb_twilight_rounded,
    Icons.auto_awesome_rounded,
    Icons.blur_circular_rounded,
    Icons.rocket_launch_rounded,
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
                          : p.softChipBg,
                      border: Border.all(
                        color: selected == i ? accent : p.softChipBorder,
                        width: selected == i ? 1.6 : 1,
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: double.infinity,
                          height: 38,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(9),
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: palettes[i],
                            ),
                          ),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Icon(
                                icons[i],
                                size: 18,
                                color: i == 0
                                    ? p.accentIcon
                                    : Colors.white.withValues(alpha: 0.90),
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
                                      color: accent,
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
                            fontSize: 12,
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

/// Floating bottom-right suite-adaptive gradient compose pill FAB.
class _SqComposeFab extends StatelessWidget {
  const _SqComposeFab({required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final p = _p(context);
    final skin = ShopSkin.of(context);
    final colors = jadePrimaryGradientColors(context);
    final accent = colors.first;
    final icon = skin.suite > 0
        ? friendSuiteMotifIcon(skin.spec.ambientMotif)
        : Icons.edit_rounded;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: colors,
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: p.isDark ? 0.24 : 0.42),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: accent.withValues(alpha: p.isDark ? 0.44 : 0.34),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: Colors.white),
              const SizedBox(width: 6),
              const Text(
                '发帖',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Scheme A "我的广场" 2×2 Bento sheet replacing the plain 6-item list.
Future<String?> _showMySquareSheet(BuildContext c) {
  final p = _p(c);
  final accent = jadePrimaryAccent(c);
  final skin = ShopSkin.of(c);
  final meAvatar = {
    'user': _me,
    'name': GlobalUtil().userInfoModel.nickName ?? _me,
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
        borderRadius: BorderRadius.circular(18),
        onTap: () => Navigator.pop(s, label),
        child: Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: sp.softChipBg,
            border: Border.all(color: tint.withValues(alpha: 0.24)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(11),
                  color: tint.withValues(alpha: sp.isDark ? 0.24 : 0.14),
                ),
                child: Icon(icon, size: 19, color: tint),
              ),
              const SizedBox(height: 9),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: sp.textPrimary,
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: sp.textSecondary, fontSize: 11.5),
              ),
            ],
          ),
        ),
      ),
    );
  }

  return showAppSheet<String>(
    context: c,
    builder: (s) => AppSheet(
      title: Row(
        children: [
          _avatar(s, meAvatar, size: 34),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '我的广场',
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (skin.suite > 0)
                  Text(
                    friendSuiteDisplayName(skin.suite),
                    style: TextStyle(
                      color: accent,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          LayoutBuilder(
            builder: (ctx, box) {
              final w = (box.maxWidth - 10) / 2;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  SizedBox(
                    width: w,
                    child: bentoTile(
                      ctx,
                      label: '我的主页',
                      sub: '作品、装扮与成长',
                      icon: Icons.person_rounded,
                      tint: accent,
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: bentoTile(
                      ctx,
                      label: '收藏夹',
                      sub: '珍藏的灵感帖',
                      icon: Icons.bookmark_rounded,
                      tint: const Color(0xFFF59E0B),
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: bentoTile(
                      ctx,
                      label: '浏览历史',
                      sub: '最近看过的内容',
                      icon: Icons.history_rounded,
                      tint: const Color(0xFF0EA5E9),
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: bentoTile(
                      ctx,
                      label: '草稿箱',
                      sub: '继续编辑未发布',
                      icon: Icons.edit_note_rounded,
                      tint: const Color(0xFF8B5CF6),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              color: _p(s).softChipBg,
              border: Border.all(color: _p(s).softChipBorder),
            ),
            child: Column(
              children: [
                for (final item in const [
                  ('兴趣与隐私', Icons.tune_rounded),
                  ('通知设置', Icons.notifications_active_outlined),
                ])
                  ListTile(
                    dense: true,
                    leading: Icon(item.$2, size: 19, color: accent),
                    title: Text(
                      item.$1,
                      style: TextStyle(
                        color: _p(s).textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    trailing: Icon(
                      Icons.chevron_right_rounded,
                      color: _p(s).textSecondary,
                    ),
                    onTap: () => Navigator.pop(s, item.$1),
                  ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        AppModalAction(
          secondary: true,
          onPressed: () => Navigator.pop(s),
          child: const Text('关闭'),
        ),
      ],
    ),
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
  final p = _p(c);
  return Container(
    padding: padding,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      color: p.softChipBg,
      border: Border.all(color: p.softChipBorder),
    ),
    child: child,
  );
}

/// Returns a suite-tinted rounded gradient progress bar (used in Profile & Roster).
Widget _sqProgressBar(BuildContext c, double value) {
  final p = _p(c);
  final grad = jadePrimaryGradientColors(c);
  final clamped = value.clamp(0.0, 1.0);
  return ClipRRect(
    borderRadius: BorderRadius.circular(999),
    child: Container(
      height: 8,
      color: p.softChipBg,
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

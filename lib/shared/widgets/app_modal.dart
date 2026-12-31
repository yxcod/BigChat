import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../features/star_shop/skin.dart';

/// Short decisions use [AppDialog]. Use [AppSheet] for instructions, updates
/// and long content, or [showAppMenu] for choices that return a value.
const appModalBarrier = Color(0x73101418);
const _green = Color(0xff04804a);
const _red = Color(0xffc53240);

class _ModalSuitePalette {
  const _ModalSuitePalette({
    required this.isDark,
    required this.suite,
    required this.spec,
    required this.surfaceTop,
    required this.surfaceBottom,
    required this.borderColor,
    required this.innerHighlight,
    required this.glowColor,
    required this.accent,
    required this.accentEnd,
    required this.primaryGradient,
    required this.primaryForeground,
    required this.secondaryBg,
    required this.secondaryBorder,
    required this.ink,
    required this.body,
    required this.dialogRadius,
    required this.sheetRadius,
  });

  final bool isDark;
  final int suite;
  final ShopSuiteSpec spec;
  final Color surfaceTop;
  final Color surfaceBottom;
  final Color borderColor;
  final Color innerHighlight;
  final Color glowColor;
  final Color accent;
  final Color accentEnd;
  final List<Color> primaryGradient;
  final Color primaryForeground;
  final Color secondaryBg;
  final Color secondaryBorder;
  final Color ink;
  final Color body;
  final double dialogRadius;
  final double sheetRadius;

  factory _ModalSuitePalette.of(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final skin = ShopSkin.of(context);
    final suite = skin.suite;
    final spec = skin.spec;
    final accent = spec.accent(isDark);
    final accentEnd = isDark ? spec.accentEndDark : spec.accentEndLight;

    final Color surfaceTop;
    final Color surfaceBottom;
    if (isDark) {
      if (suite == 0) {
        surfaceTop = const Color(0xFF16241E);
        surfaceBottom = const Color(0xFF0F1915);
      } else {
        surfaceTop = Color.alphaBlend(
          spec.accentLight.withValues(alpha: 0.16),
          spec.darkBg,
        );
        surfaceBottom = Color.alphaBlend(
          spec.deep.withValues(alpha: 0.42),
          spec.darkBg,
        );
      }
    } else {
      if (suite == 0) {
        surfaceTop = const Color(0xFFFAFEFC);
        surfaceBottom = const Color(0xFFF0FAF5);
      } else {
        surfaceTop = Color.alphaBlend(
          spec.lightBg.withValues(alpha: 0.42),
          Colors.white,
        );
        surfaceBottom = Color.alphaBlend(
          spec.lightBg.withValues(alpha: 0.86),
          Colors.white,
        );
      }
    }

    final borderColor = isDark
        ? spec.highlight.withValues(alpha: suite == 0 ? 0.24 : 0.36)
        : spec.accentLight.withValues(alpha: suite == 0 ? 0.16 : 0.28);

    final innerHighlight = isDark
        ? spec.highlight.withValues(alpha: 0.14)
        : Colors.white.withValues(alpha: 0.85);

    final glowColor = isDark
        ? spec.accentDark.withValues(alpha: suite == 0 ? 0.14 : 0.24)
        : spec.accentLight.withValues(alpha: suite == 0 ? 0.12 : 0.20);

    final primaryStart = isDark
        ? Color.lerp(spec.accentLight, spec.accentDark, 0.28)!
        : spec.accentLight;
    final primaryEnd = isDark
        ? Color.lerp(spec.accentEndLight, spec.accentEndDark, 0.24)!
        : spec.accentEndLight;
    final primaryLuminance =
        (primaryStart.computeLuminance() + primaryEnd.computeLuminance()) * 0.5;
    final primaryForeground = primaryLuminance > 0.55
        ? spec.deep
        : Colors.white;

    final secondaryBg = isDark
        ? Color.alphaBlend(
            accent.withValues(alpha: 0.13),
            surfaceBottom,
          )
        : Color.alphaBlend(
            spec.accentLight.withValues(alpha: 0.08),
            Colors.white,
          );
    final secondaryBorder = isDark
        ? spec.highlight.withValues(alpha: 0.20)
        : spec.accentLight.withValues(alpha: 0.18);

    final ink = isDark
        ? const Color(0xFFF1F7FA)
        : Color.lerp(const Color(0xFF131D1A), spec.deep, 0.32)!;
    final body = isDark
        ? const Color(0xFFC7D3DC)
        : Color.lerp(const Color(0xFF475259), spec.deep, 0.20)!;

    final dialogRadius = switch (spec.ambientMotif) {
      ShopAmbientMotif.quantumOrbit => 18.0,
      ShopAmbientMotif.sakuraPetals => 24.0,
      _ => 22.0,
    };
    final sheetRadius = switch (spec.ambientMotif) {
      ShopAmbientMotif.quantumOrbit => 22.0,
      _ => 26.0,
    };

    return _ModalSuitePalette(
      isDark: isDark,
      suite: suite,
      spec: spec,
      surfaceTop: surfaceTop,
      surfaceBottom: surfaceBottom,
      borderColor: borderColor,
      innerHighlight: innerHighlight,
      glowColor: glowColor,
      accent: accent,
      accentEnd: accentEnd,
      primaryGradient: [primaryStart, primaryEnd],
      primaryForeground: primaryForeground,
      secondaryBg: secondaryBg,
      secondaryBorder: secondaryBorder,
      ink: ink,
      body: body,
      dialogRadius: dialogRadius,
      sheetRadius: sheetRadius,
    );
  }
}

Color _modalBarrierFor(BuildContext context) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  final skin = ShopSkin.of(context);
  if (skin.suite == 0) {
    return dark ? const Color(0x96060D0B) : const Color(0x730C1713);
  }
  final spec = skin.spec;
  return Color.alphaBlend(
    spec.deep.withValues(alpha: dark ? 0.56 : 0.40),
    const Color(0xFF0A0E12),
  ).withValues(alpha: dark ? 0.68 : 0.52);
}

Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  Color? barrierColor,
}) => showDialog<T>(
  context: context,
  barrierDismissible: barrierDismissible,
  barrierColor: barrierColor ?? _modalBarrierFor(context),
  builder: builder,
);

Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool useRootNavigator = false,
  bool dismissible = true,
  Color? surface,
}) {
  final customSurface = surface != null;
  final modalPalette = _ModalSuitePalette.of(context);
  final radius = BorderRadius.vertical(
    top: Radius.circular(customSurface ? 24 : modalPalette.sheetRadius),
  );
  return showModalBottomSheet<T>(
    context: context,
    useRootNavigator: useRootNavigator,
    isScrollControlled: true,
    isDismissible: dismissible,
    enableDrag: dismissible,
    useSafeArea: true,
    showDragHandle: false,
    backgroundColor: customSurface ? surface : Colors.transparent,
    barrierColor: _modalBarrierFor(context),
    constraints: const BoxConstraints(maxWidth: 600),
    shape: RoundedRectangleBorder(borderRadius: radius),
    clipBehavior: Clip.antiAlias,
    builder: (context) {
      final keyboard = MediaQuery.viewInsetsOf(context).bottom;
      final palette = _ModalSuitePalette.of(context);
      final sheetContent = Padding(
        padding: EdgeInsets.only(bottom: keyboard),
        child: SafeArea(
          top: false,
          child: LayoutBuilder(
            builder: (context, bounds) {
              final compact = bounds.maxHeight < 360;
              return ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: bounds.maxHeight * (compact ? 1 : .92),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!dismissible)
                      SizedBox(height: compact ? 8 : 16)
                    else if (bounds.maxHeight >= 140)
                      Container(
                        width: customSurface ? 36 : 42,
                        height: 4,
                        margin: EdgeInsets.symmetric(
                          vertical: compact ? 6 : 10,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(4),
                          color: customSurface ? Colors.white30 : null,
                          gradient: customSurface
                              ? null
                              : LinearGradient(
                                  colors: [
                                    palette.accent.withValues(alpha: 0.55),
                                    palette.spec.highlight.withValues(
                                      alpha: 0.85,
                                    ),
                                    palette.accentEnd.withValues(alpha: 0.55),
                                  ],
                                ),
                        ),
                      ),
                    Flexible(
                      child: SizedBox(
                        width: double.infinity,
                        child: Builder(builder: builder),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      );
      if (customSurface) return sheetContent;
      return Container(
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [palette.surfaceTop, palette.surfaceBottom],
          ),
          boxShadow: [
            BoxShadow(
              color: palette.glowColor,
              blurRadius: 28,
              offset: const Offset(0, -6),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _ModalSuiteOrnamentPainter(
                      palette: palette,
                      isSheet: true,
                    ),
                  ),
                ),
              ),
            ),
            sheetContent,
          ],
        ),
      );
    },
  );
}

/// Put the primary action last. A null callback disables the action.
class AppModalAction {
  const AppModalAction({
    this.key,
    required this.onPressed,
    required this.child,
    this.destructive = false,
    this.secondary = false,
    this.color,
  });
  final Key? key;
  final VoidCallback? onPressed;
  final Widget child;
  final bool destructive;
  final bool secondary;
  final Color? color;
}

class AppDialog extends StatelessWidget {
  const AppDialog({
    super.key,
    required this.title,
    this.content,
    required this.actions,
  });
  final Widget title;
  final Widget? content;
  final List<AppModalAction> actions;

  /// Shared surface for dialogs with their own artwork, such as the game HUD.
  static Widget frame({
    required Widget child,
    EdgeInsets insetPadding = const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
    double maxWidth = 356,
    ShapeBorder? shape,
  }) => Dialog(
    insetPadding: insetPadding,
    shape: shape,
    backgroundColor: Colors.transparent,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    constraints: BoxConstraints(maxWidth: maxWidth),
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final palette = _ModalSuitePalette.of(context);
    final radius = BorderRadius.circular(palette.dialogRadius);
    return frame(
      shape: RoundedRectangleBorder(borderRadius: radius),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [palette.surfaceTop, palette.surfaceBottom],
          ),
          border: Border.all(color: palette.borderColor, width: 1.25),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: palette.isDark ? 0.52 : 0.16),
              blurRadius: 28,
              offset: const Offset(0, 14),
            ),
            BoxShadow(
              color: palette.glowColor,
              blurRadius: 22,
              spreadRadius: -2,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _ModalSuiteOrnamentPainter(
                      palette: palette,
                      isSheet: false,
                    ),
                  ),
                ),
              ),
            ),
            _ModalBody(
              title: title,
              content: content,
              actions: actions,
              sheet: false,
            ),
          ],
        ),
      ),
    );
  }
}

class AppSheet extends StatelessWidget {
  const AppSheet({
    super.key,
    required this.title,
    this.content,
    this.list,
    this.actions = const [],
  });

  /// Optional lazy rows below the introduction, sharing the same scroll view.
  final SliverList? list;
  final Widget title;
  final Widget? content;
  final List<AppModalAction> actions;

  @override
  Widget build(BuildContext context) => _ModalBody(
    title: title,
    content: content,
    list: list,
    actions: actions,
    sheet: true,
  );
}

class _ModalBody extends StatelessWidget {
  const _ModalBody({
    required this.title,
    this.content,
    this.list,
    required this.actions,
    required this.sheet,
  });
  final SliverList? list;
  final Widget title;
  final Widget? content;
  final List<AppModalAction> actions;
  final bool sheet;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final typography = theme.textTheme.bodyMedium!;
    final palette = _ModalSuitePalette.of(context);
    final dark = palette.isDark;
    final ink = palette.ink;
    final body = palette.body;
    final btnRadius = BorderRadius.circular(
      palette.spec.ambientMotif == ShopAmbientMotif.quantumOrbit ? 10 : 12,
    );

    return LayoutBuilder(
      builder: (context, bounds) {
        final compact = bounds.maxHeight < 320;
        final horizontal = bounds.maxWidth < 300 ? 17.0 : 22.0;
        final scale = MediaQuery.textScalerOf(context).scale(16);
        final vertical =
            sheet ||
            actions.length > 2 ||
            scale * 13 > bounds.maxWidth - horizontal * 2;

        Widget action(int index) {
          final item = actions[index];
          final primary = !item.secondary && index == actions.length - 1;
          final enabled = item.onPressed != null;
          final defaultPrimary =
              palette.suite != 0 ? palette.spec.accentLight : _green;
          final solidColor =
              item.color ?? (item.destructive ? _red : defaultPrimary);
          final useGradient = primary && enabled && item.color == null;
          final gradientColors = item.destructive
              ? const [Color(0xFFDC3545), Color(0xFFB91C2C)]
              : palette.primaryGradient;
          final primaryFg = item.destructive
              ? Colors.white
              : item.color != null
              ? Colors.white
              : palette.primaryForeground;

          final button = FilledButton(
            key: item.key,
            onPressed: item.onPressed,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 48),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              backgroundColor: useGradient
                  ? Colors.transparent
                  : primary
                  ? solidColor
                  : sheet
                  ? palette.secondaryBg.withValues(alpha: dark ? 0.65 : 0.78)
                  : palette.secondaryBg,
              disabledBackgroundColor: ink.withValues(alpha: 0.10),
              foregroundColor: primary
                  ? primaryFg
                  : item.destructive
                  ? (dark ? const Color(0xffff868b) : _red)
                  : ink,
              disabledForegroundColor: ink.withValues(alpha: 0.38),
              shadowColor: Colors.transparent,
              elevation: 0,
              side: primary
                  ? BorderSide.none
                  : BorderSide(color: palette.secondaryBorder, width: 1),
              textStyle: typography.copyWith(
                letterSpacing: 0,
                fontSize: 16,
                height: 1.35,
                fontWeight: primary ? FontWeight.w600 : FontWeight.w500,
              ),
              shape: RoundedRectangleBorder(borderRadius: btnRadius),
            ),
            child: item.child,
          );

          if (!useGradient) return button;
          return DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: btnRadius,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: gradientColors,
              ),
              boxShadow: [
                BoxShadow(
                  color: (item.destructive ? _red : gradientColors.first)
                      .withValues(alpha: dark ? 0.34 : 0.26),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: button,
          );
        }

        final footer = actions.isEmpty
            ? null
            : Padding(
                padding: EdgeInsets.only(
                  top: compact
                      ? 10
                      : sheet
                      ? 16
                      : 20,
                ),
                child: vertical
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (int i = actions.length - 1; i >= 0; i--) ...[
                            if (i != actions.length - 1)
                              const SizedBox(height: 8),
                            action(i),
                          ],
                        ],
                      )
                    : Row(
                        children: [
                          for (int i = 0; i < actions.length; i++) ...[
                            if (i > 0) const SizedBox(width: 12),
                            Expanded(child: action(i)),
                          ],
                        ],
                      ),
              );

        final copy = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!sheet && !compact) ...[
              Center(child: _ModalSuiteCrest(palette: palette)),
              const SizedBox(height: 12),
            ],
            Semantics(
              header: true,
              namesRoute: true,
              child: DefaultTextStyle(
                textAlign: sheet ? TextAlign.start : TextAlign.center,
                style: typography.copyWith(
                  fontSize: sheet ? 20 : 19,
                  height: 1.42,
                  fontWeight: FontWeight.w600,
                  color: ink,
                ),
                child: title,
              ),
            ),
            if (content != null) ...[
              SizedBox(height: compact ? 9 : 14),
              DefaultTextStyle(
                style: typography.copyWith(
                  fontSize: 15,
                  height: 1.62,
                  color: body,
                ),
                child: ListTileTheme(
                  data: ListTileThemeData(
                    contentPadding: EdgeInsets.zero,
                    minLeadingWidth: 24,
                    horizontalTitleGap: 13,
                    iconColor: palette.accent,
                    titleTextStyle: typography.copyWith(
                      color: ink,
                      fontSize: 16,
                      height: 1.45,
                      fontWeight: FontWeight.w500,
                    ),
                    subtitleTextStyle: typography.copyWith(
                      color: body,
                      fontSize: 14,
                      height: 1.5,
                    ),
                  ),
                  child: content!,
                ),
              ),
            ],
          ],
        );

        // On short landscape screens or with a large IME, scroll the entire
        // panel instead of squeezing the body behind a fixed action area.
        final pin =
            bounds.maxHeight >=
            210 + (vertical ? actions.length : 1) * (scale * 2 + 28);
        final rows = list;
        final scroll = rows == null
            ? SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [copy, if (!pin && footer != null) footer],
                ),
              )
            : CustomScrollView(
                shrinkWrap: true,
                slivers: [
                  SliverToBoxAdapter(child: copy),
                  SliverPadding(
                    padding: const EdgeInsets.only(top: 14),
                    sliver: rows,
                  ),
                  if (!pin && footer != null) SliverToBoxAdapter(child: footer),
                ],
              );
        return Padding(
          padding: EdgeInsets.fromLTRB(
            horizontal,
            sheet
                ? 4
                : compact
                ? 14
                : 18,
            horizontal,
            compact
                ? 10
                : sheet
                ? 14
                : 20,
          ),
          child: pin && footer != null
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Flexible(child: scroll),
                    footer,
                  ],
                )
              : scroll,
        );
      },
    );
  }
}

/// Signature minimal crest centered at the top of [AppDialog] for each suite.
class _ModalSuiteCrest extends StatelessWidget {
  const _ModalSuiteCrest({required this.palette});
  final _ModalSuitePalette palette;

  @override
  Widget build(BuildContext context) {
    final accent = palette.accent;
    final hi = palette.spec.highlight;
    final motif = palette.spec.ambientMotif;

    Widget dot(double size, Color color, {bool diamond = false}) {
      final box = Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color,
          shape: diamond ? BoxShape.rectangle : BoxShape.circle,
          borderRadius: diamond ? BorderRadius.circular(1.2) : null,
        ),
      );
      return diamond ? Transform.rotate(angle: math.pi / 4, child: box) : box;
    }

    final barWidth = motif == ShopAmbientMotif.quantumOrbit ? 44.0 : 36.0;
    final isDiamond =
        motif == ShopAmbientMotif.cosmicStars ||
        motif == ShopAmbientMotif.quantumOrbit ||
        motif == ShopAmbientMotif.silverAurora;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (palette.suite != 0) ...[
          dot(4.5, hi.withValues(alpha: 0.78), diamond: isDiamond),
          const SizedBox(width: 6),
        ],
        Container(
          width: barWidth,
          height: 3.5,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(4),
            gradient: LinearGradient(
              colors: [
                accent.withValues(alpha: 0.45),
                hi,
                palette.accentEnd.withValues(alpha: 0.45),
              ],
            ),
            boxShadow: [
              BoxShadow(
                color: accent.withValues(alpha: palette.isDark ? 0.55 : 0.28),
                blurRadius: 8,
              ),
            ],
          ),
        ),
        if (palette.suite != 0) ...[
          const SizedBox(width: 6),
          dot(4.5, hi.withValues(alpha: 0.78), diamond: isDiamond),
        ],
      ],
    );
  }
}

/// Renders lightweight, suite-specific atmospheric vector ornaments in the
/// upper header & corners of [AppDialog] and [showAppSheet].
class _ModalSuiteOrnamentPainter extends CustomPainter {
  const _ModalSuiteOrnamentPainter({
    required this.palette,
    required this.isSheet,
  });

  final _ModalSuitePalette palette;
  final bool isSheet;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final dark = palette.isDark;
    final accent = palette.accent;
    final hi = palette.spec.highlight;

    // 1. Soft top radial aurora halo common to all suites.
    final haloRect = Rect.fromCenter(
      center: Offset(w * 0.5, -h * 0.08),
      width: w * 1.15,
      height: math.min(h * 0.55, 160),
    );
    final haloPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          hi.withValues(alpha: dark ? 0.16 : 0.22),
          accent.withValues(alpha: dark ? 0.08 : 0.08),
          accent.withValues(alpha: 0),
        ],
        stops: const [0.0, 0.55, 1.0],
      ).createShader(haloRect);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, math.min(h * 0.5, 150)),
      haloPaint,
    );

    // 2. Top inner glass sheen line (and subtle rim stroke for bottom sheets).
    if (isSheet) {
      final r = palette.sheetRadius;
      final borderPath = Path()
        ..moveTo(0.6, h)
        ..lineTo(0.6, r)
        ..quadraticBezierTo(0.6, 0.6, r, 0.6)
        ..lineTo(w - r, 0.6)
        ..quadraticBezierTo(w - 0.6, 0.6, w - 0.6, r)
        ..lineTo(w - 0.6, h);
      canvas.drawPath(
        borderPath,
        Paint()
          ..color = palette.borderColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    }
    final sheenPaint = Paint()
      ..shader = LinearGradient(
        colors: [
          palette.innerHighlight.withValues(alpha: 0),
          palette.innerHighlight,
          palette.innerHighlight.withValues(alpha: 0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, w, 2))
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    canvas.drawLine(Offset(w * 0.12, 1), Offset(w * 0.88, 1), sheenPaint);

    // 3. Suite-specific decorative vector motifs.
    switch (palette.spec.ambientMotif) {
      case ShopAmbientMotif.none:
        _paintJadeMist(canvas, size, accent, hi, dark);
      case ShopAmbientMotif.oceanBubbles:
        _paintOceanBubbles(canvas, size, accent, hi, dark);
      case ShopAmbientMotif.cosmicStars:
        _paintCosmicStars(canvas, size, accent, hi, dark);
      case ShopAmbientMotif.sakuraPetals:
        _paintSakuraPetals(canvas, size, accent, hi, dark);
      case ShopAmbientMotif.quantumOrbit:
        _paintQuantumHud(canvas, size, accent, hi, dark);
      case ShopAmbientMotif.silverAurora:
        _paintSilverAurora(canvas, size, accent, hi, dark);
      case ShopAmbientMotif.summerForest:
        _paintSummerForest(canvas, size, accent, hi, dark);
      case ShopAmbientMotif.youthfulPrism:
        _paintYouthfulPrism(canvas, size, accent, hi, dark);
    }
  }

  void _paintJadeMist(
    Canvas canvas,
    Size size,
    Color accent,
    Color hi,
    bool dark,
  ) {
    final arc = Paint()
      ..color = accent.withValues(alpha: dark ? 0.14 : 0.10)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final path = Path()
      ..moveTo(-10, 38)
      ..quadraticBezierTo(size.width * 0.35, 8, size.width + 10, 30);
    canvas.drawPath(path, arc);
  }

  void _paintOceanBubbles(
    Canvas canvas,
    Size size,
    Color accent,
    Color hi,
    bool dark,
  ) {
    final wavePaint = Paint()
      ..color = accent.withValues(alpha: dark ? 0.18 : 0.13)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final wave = Path()
      ..moveTo(-8, 34)
      ..cubicTo(
        size.width * 0.25,
        14,
        size.width * 0.58,
        46,
        size.width + 8,
        22,
      );
    canvas.drawPath(wave, wavePaint);

    final bubbles = [
      (Offset(size.width - 28, 26), 9.0),
      (Offset(size.width - 46, 17), 4.5),
      (Offset(size.width - 16, 46), 4.0),
      (Offset(24, 24), 6.5),
      (Offset(40, 38), 3.2),
    ];
    for (final (center, r) in bubbles) {
      canvas.drawCircle(
        center,
        r,
        Paint()..color = hi.withValues(alpha: dark ? 0.14 : 0.22),
      );
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..color = accent.withValues(alpha: dark ? 0.36 : 0.24)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.9,
      );
      canvas.drawCircle(
        center + Offset(-r * 0.32, -r * 0.32),
        r * 0.24,
        Paint()..color = Colors.white.withValues(alpha: dark ? 0.5 : 0.75),
      );
    }
  }

  void _paintCosmicStars(
    Canvas canvas,
    Size size,
    Color accent,
    Color hi,
    bool dark,
  ) {
    final orbitPaint = Paint()
      ..color = hi.withValues(alpha: dark ? 0.18 : 0.24)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.save();
    canvas.translate(size.width * 0.84, 18);
    canvas.rotate(-0.32);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: 92, height: 30),
      orbitPaint,
    );
    canvas.restore();

    _drawFourPointStar(
      canvas,
      Offset(size.width - 28, 22),
      7.5,
      hi.withValues(alpha: dark ? 0.65 : 0.55),
    );
    _drawFourPointStar(
      canvas,
      Offset(26, 26),
      5.5,
      accent.withValues(alpha: dark ? 0.55 : 0.45),
    );
    _drawFourPointStar(
      canvas,
      Offset(size.width - 54, 42),
      3.8,
      const Color(0xFFFDE68A).withValues(alpha: dark ? 0.65 : 0.55),
    );
    for (final p in [
      Offset(46, 16),
      Offset(size.width - 70, 18),
      Offset(18, 46),
    ]) {
      canvas.drawCircle(
        p,
        1.5,
        Paint()..color = hi.withValues(alpha: dark ? 0.55 : 0.45),
      );
    }
  }

  void _paintSakuraPetals(
    Canvas canvas,
    Size size,
    Color accent,
    Color hi,
    bool dark,
  ) {
    final ribbon = Paint()
      ..color = accent.withValues(alpha: dark ? 0.18 : 0.12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final path = Path()
      ..moveTo(-10, 26)
      ..cubicTo(
        size.width * 0.28,
        44,
        size.width * 0.72,
        10,
        size.width + 10,
        32,
      );
    canvas.drawPath(path, ribbon);

    final petals = [
      (Offset(size.width - 26, 24), 8.5, 0.45),
      (Offset(size.width - 46, 40), 5.5, -0.6),
      (Offset(26, 24), 7.0, -0.35),
      (Offset(44, 15), 4.5, 0.8),
    ];
    for (final (pos, r, angle) in petals) {
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(angle);
      final p = Path()
        ..moveTo(0, -r)
        ..cubicTo(r * 0.9, -r * 0.6, r * 0.85, r * 0.5, 0, r * 0.95)
        ..cubicTo(-r * 0.85, r * 0.5, -r * 0.9, -r * 0.6, 0, -r)
        ..close();
      canvas.drawPath(
        p,
        Paint()..color = hi.withValues(alpha: dark ? 0.28 : 0.48),
      );
      canvas.drawPath(
        p,
        Paint()
          ..color = accent.withValues(alpha: dark ? 0.36 : 0.24)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8,
      );
      canvas.restore();
    }
  }

  void _paintQuantumHud(
    Canvas canvas,
    Size size,
    Color accent,
    Color hi,
    bool dark,
  ) {
    final bracketPaint = Paint()
      ..color = accent.withValues(alpha: dark ? 0.62 : 0.46)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.square;

    const inset = 10.0;
    const len = 14.0;
    // Top-left & top-right precision HUD corner brackets
    canvas.drawPath(
      Path()
        ..moveTo(inset, inset + len)
        ..lineTo(inset, inset)
        ..lineTo(inset + len, inset),
      bracketPaint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(size.width - inset - len, inset)
        ..lineTo(size.width - inset, inset)
        ..lineTo(size.width - inset, inset + len),
      bracketPaint,
    );
    if (!isSheet) {
      canvas.drawPath(
        Path()
          ..moveTo(inset, size.height - inset - len)
          ..lineTo(inset, size.height - inset)
          ..lineTo(inset + len, size.height - inset),
        bracketPaint,
      );
      canvas.drawPath(
        Path()
          ..moveTo(size.width - inset - len, size.height - inset)
          ..lineTo(size.width - inset, size.height - inset)
          ..lineTo(size.width - inset, size.height - inset - len),
        bracketPaint,
      );
    }

    // Subtle radar arc in upper right
    final radarPaint = Paint()
      ..color = hi.withValues(alpha: dark ? 0.16 : 0.24)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawArc(
      Rect.fromCircle(center: Offset(size.width - 12, 12), radius: 36),
      math.pi * 0.55,
      math.pi * 0.42,
      false,
      radarPaint,
    );
    canvas.drawArc(
      Rect.fromCircle(center: Offset(size.width - 12, 12), radius: 24),
      math.pi * 0.6,
      math.pi * 0.35,
      false,
      radarPaint,
    );
  }

  void _paintSilverAurora(
    Canvas canvas,
    Size size,
    Color accent,
    Color hi,
    bool dark,
  ) {
    final wingPaint = Paint()
      ..shader = LinearGradient(
        colors: [
          accent.withValues(alpha: dark ? 0.26 : 0.20),
          hi.withValues(alpha: dark ? 0.32 : 0.28),
          accent.withValues(alpha: 0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, 48))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3;
    final wing = Path()
      ..moveTo(14, 34)
      ..quadraticBezierTo(size.width * 0.5, 8, size.width - 14, 34);
    canvas.drawPath(wing, wingPaint);

    _drawFourPointStar(
      canvas,
      Offset(size.width - 26, 22),
      6.0,
      hi.withValues(alpha: dark ? 0.62 : 0.55),
    );
    _drawFourPointStar(
      canvas,
      Offset(26, 22),
      4.5,
      accent.withValues(alpha: dark ? 0.48 : 0.38),
    );
  }

  void _paintSummerForest(
    Canvas canvas,
    Size size,
    Color accent,
    Color hi,
    bool dark,
  ) {
    final vine = Paint()
      ..color = accent.withValues(alpha: dark ? 0.22 : 0.14)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25;
    final path = Path()
      ..moveTo(-6, 30)
      ..cubicTo(
        size.width * 0.32,
        10,
        size.width * 0.68,
        42,
        size.width + 6,
        18,
      );
    canvas.drawPath(path, vine);

    final leaves = [
      (Offset(size.width - 26, 22), 8.5, 0.55),
      (Offset(size.width - 42, 34), 6.0, -0.45),
      (Offset(26, 24), 7.2, -0.5),
    ];
    for (final (pos, r, angle) in leaves) {
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(angle);
      final p = Path()
        ..moveTo(0, -r)
        ..cubicTo(r * 0.85, -r * 0.35, r * 0.8, r * 0.5, 0, r)
        ..cubicTo(-r * 0.8, r * 0.5, -r * 0.85, -r * 0.35, 0, -r)
        ..close();
      canvas.drawPath(
        p,
        Paint()..color = hi.withValues(alpha: dark ? 0.28 : 0.38),
      );
      canvas.drawPath(
        p,
        Paint()
          ..color = accent.withValues(alpha: dark ? 0.40 : 0.26)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.85,
      );
      canvas.restore();
    }
    for (final dot in [
      Offset(size.width - 54, 18),
      Offset(46, 16),
      Offset(size.width - 18, 44),
    ]) {
      canvas.drawCircle(
        dot,
        2.2,
        Paint()..color = const Color(0xFFFEF08A).withValues(alpha: dark ? 0.72 : 0.65),
      );
    }
  }

  void _paintYouthfulPrism(
    Canvas canvas,
    Size size,
    Color accent,
    Color hi,
    bool dark,
  ) {
    final ribbon = Paint()
      ..shader = LinearGradient(
        colors: [
          accent.withValues(alpha: dark ? 0.28 : 0.18),
          hi.withValues(alpha: dark ? 0.34 : 0.28),
          palette.accentEnd.withValues(alpha: dark ? 0.24 : 0.16),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, 48))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.35;
    final path = Path()
      ..moveTo(-8, 28)
      ..cubicTo(
        size.width * 0.26,
        10,
        size.width * 0.72,
        42,
        size.width + 8,
        22,
      );
    canvas.drawPath(path, ribbon);

    _drawFourPointStar(
      canvas,
      Offset(size.width - 26, 22),
      6.8,
      hi.withValues(alpha: dark ? 0.72 : 0.62),
    );
    _drawFourPointStar(
      canvas,
      Offset(26, 22),
      5.0,
      accent.withValues(alpha: dark ? 0.56 : 0.42),
    );
    canvas.drawCircle(
      Offset(size.width - 46, 36),
      4.5,
      Paint()
        ..color = hi.withValues(alpha: dark ? 0.36 : 0.42)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9,
    );
  }

  void _drawFourPointStar(
    Canvas canvas,
    Offset c,
    double r,
    Color color,
  ) {
    final inner = r * 0.28;
    final p = Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx + inner * 0.4, c.dy - inner * 0.4, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx + inner * 0.4, c.dy + inner * 0.4, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx - inner * 0.4, c.dy + inner * 0.4, c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx - inner * 0.4, c.dy - inner * 0.4, c.dx, c.dy - r)
      ..close();
    canvas.drawPath(p, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _ModalSuiteOrnamentPainter oldDelegate) =>
      oldDelegate.palette.suite != palette.suite ||
      oldDelegate.palette.isDark != palette.isDark ||
      oldDelegate.isSheet != isSheet ||
      oldDelegate.palette.accent != palette.accent;
}

Future<T?> showAppMenu<T>({
  required BuildContext context,
  required String title,
  required List<Widget> Function(BuildContext) items,
  String cancelText = '取消',
  Key? menuKey,
}) => showAppSheet<T>(
  context: context,
  builder: (sheet) => AppSheet(
    key: menuKey,
    title: Text(title),
    content: Column(mainAxisSize: MainAxisSize.min, children: items(sheet)),
    actions: [
      AppModalAction(
        secondary: true,
        onPressed: () => Navigator.pop(sheet),
        child: Text(cancelText),
      ),
    ],
  ),
);

/// Uses the same bottom sheet for overflow actions as for in-page choices.
class AppMenuButton<T> extends StatelessWidget {
  const AppMenuButton({
    super.key,
    required this.tooltip,
    required this.child,
    required this.items,
    required this.onSelected,
    this.onOpen,
    this.onClose,
    this.enabled = true,
  });
  final String tooltip;
  final Widget child;
  final List<Widget> Function(BuildContext) items;
  final ValueChanged<T> onSelected;
  final VoidCallback? onOpen, onClose;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: !enabled
            ? null
            : () async {
                onOpen?.call();
                final result = await showAppMenu<T>(
                  context: context,
                  title: tooltip,
                  items: items,
                );
                if (!context.mounted) return;
                onClose?.call();
                if (result != null) onSelected(result);
              },
        child: child,
      ),
    ),
  );
}

/// A short list of consequences or steps, with a readable title for each.
class AppGuide extends StatelessWidget {
  const AppGuide(this.steps, {super.key});
  final List<(IconData, String, String)> steps;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final (icon, title, description) in steps)
        ListTile(
          titleAlignment: ListTileTitleAlignment.top,
          leading: Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Icon(icon, size: 22),
          ),
          title: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(description),
          ),
        ),
    ],
  );
}

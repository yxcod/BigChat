import 'package:flutter_base/features/star_shop/skin.dart';
import 'package:flutter_base/features/star_shop/themed_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme/android_display_polish.dart';
import '../../app/theme/app_theme_context.dart';
import 'jade_glass_effects.dart';

class JadeGlassPalette {
  const JadeGlassPalette({
    required this.isDark,
    required this.pageBg,
    required this.glassCardBg,
    required this.glassCardBorder,
    required this.glassShadow,
    required this.ambientGlowLeft,
    required this.ambientGlowRight,
    required this.textPrimary,
    required this.textSecondary,
    required this.divider,
    required this.accentIcon,
    required this.emeraldTileBg,
    required this.tealTileBg,
    required this.tealIcon,
    required this.jadeTileBg,
    required this.jadeIcon,
    required this.slateTileBg,
    required this.slateIcon,
    required this.dangerTileBg,
    required this.dangerFg,
    required this.softChipBg,
    required this.softChipBorder,
  });

  final bool isDark;
  final Color pageBg;
  final Color glassCardBg;
  final Color glassCardBorder;
  final Color glassShadow;
  final Color ambientGlowLeft;
  final Color ambientGlowRight;
  final Color textPrimary;
  final Color textSecondary;
  final Color divider;
  final Color accentIcon;
  final Color emeraldTileBg;
  final Color tealTileBg;
  final Color tealIcon;
  final Color jadeTileBg;
  final Color jadeIcon;
  final Color slateTileBg;
  final Color slateIcon;
  final Color dangerTileBg;
  final Color dangerFg;
  final Color softChipBg;
  final Color softChipBorder;

  factory JadeGlassPalette.of(BuildContext context) {
    final skin = ShopSkin.of(context);
    if (skin.suite != 0) {
      final dark = context.isDarkMode;
      final spec = skin.spec;
      final accent = spec.accent(dark);
      final secondary = dark ? spec.secondaryTintDark : spec.secondaryTintLight;
      final tertiary = dark ? spec.tertiaryTintDark : spec.tertiaryTintLight;
      final surface = context.appSurface;
      final primaryChip = Color.alphaBlend(
        accent.withValues(alpha: dark ? .20 : .12),
        surface,
      );
      final secondaryChip = Color.alphaBlend(
        secondary.withValues(alpha: dark ? .20 : .12),
        surface,
      );
      final tertiaryChip = Color.alphaBlend(
        tertiary.withValues(alpha: dark ? .20 : .12),
        surface,
      );
      return JadeGlassPalette(
        isDark: dark,
        pageBg: context.appPageBackground,
        glassCardBg: surface.withValues(alpha: dark ? .78 : .80),
        glassCardBorder: dark
            ? spec.highlight.withValues(alpha: .22)
            : spec.highlight.withValues(alpha: .55),
        glassShadow: (dark ? Colors.black : spec.accentLight).withValues(
          alpha: dark ? .36 : .11,
        ),
        ambientGlowLeft: accent.withValues(alpha: dark ? .30 : .26),
        ambientGlowRight: secondary.withValues(alpha: dark ? .22 : .20),
        textPrimary: context.appTextPrimary,
        textSecondary: context.appTextSecondary,
        divider: context.appDivider,
        accentIcon: accent,
        emeraldTileBg: primaryChip,
        tealTileBg: secondaryChip,
        tealIcon: secondary,
        jadeTileBg: tertiaryChip,
        jadeIcon: tertiary,
        slateTileBg: primaryChip,
        slateIcon: accent,
        dangerTileBg: dark ? const Color(0x33EF4444) : const Color(0xFFFEF0F0),
        dangerFg: dark ? const Color(0xFFF87171) : const Color(0xFFE5484D),
        softChipBg: primaryChip,
        softChipBorder: accent.withValues(alpha: .24),
      );
    }
    if (context.isDarkMode) {
      return const JadeGlassPalette(
        isDark: true,
        pageBg: Color(0xFF0B1210),
        glassCardBg: Color(0xC7182520),
        glassCardBorder: Color(0x266EE7B7),
        glassShadow: Color(0x3D000000),
        ambientGlowLeft: Color(0x3810B981),
        ambientGlowRight: Color(0x242DD4BF),
        textPrimary: Color(0xFFEDF8F3),
        textSecondary: Color(0xFF89A599),
        divider: Color(0xFF20332B),
        accentIcon: Color(0xFF34D399),
        emeraldTileBg: Color(0x3310B981),
        tealTileBg: Color(0x332DD4BF),
        tealIcon: Color(0xFF5EEAD4),
        jadeTileBg: Color(0x334ADE80),
        jadeIcon: Color(0xFF86EFAC),
        slateTileBg: Color(0x246EE7B7),
        slateIcon: Color(0xFFA7F3D0),
        dangerTileBg: Color(0x33EF4444),
        dangerFg: Color(0xFFF87171),
        softChipBg: Color(0x2410B981),
        softChipBorder: Color(0x2E34D399),
      );
    }
    return const JadeGlassPalette(
      isDark: false,
      pageBg: Color(0xFFF3F8F6),
      glassCardBg: Color(0xBDFFFFFF),
      glassCardBorder: Color(0xFFFFFFFF),
      glassShadow: Color(0x120F4C36),
      ambientGlowLeft: Color(0x4D6EE7B7),
      ambientGlowRight: Color(0x4099F6E4),
      textPrimary: Color(0xFF11241D),
      textSecondary: Color(0xFF677D74),
      divider: Color(0xFFEBF3EF),
      accentIcon: Color(0xFF059669),
      emeraldTileBg: Color(0xFFE6F9F0),
      tealTileBg: Color(0xFFE4F7F5),
      tealIcon: Color(0xFF0D9488),
      jadeTileBg: Color(0xFFE7F8E6),
      jadeIcon: Color(0xFF15803D),
      slateTileBg: Color(0xFFEAF4F0),
      slateIcon: Color(0xFF356354),
      dangerTileBg: Color(0xFFFEF0F0),
      dangerFg: Color(0xFFE5484D),
      softChipBg: Color(0xD9E8F9F1),
      softChipBorder: Color(0x2010B981),
    );
  }
}

class JadeGlassPageScaffold extends StatelessWidget {
  const JadeGlassPageScaffold({
    super.key,
    required this.title,
    required this.body,
    this.leading,
    this.trailing,
    this.onBack,
  });

  final String title;
  final Widget body;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final overlayStyle =
        (palette.isDark
                ? SystemUiOverlayStyle.light
                : SystemUiOverlayStyle.dark)
            .copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: Colors.transparent,
              systemNavigationBarIconBrightness: palette.isDark
                  ? Brightness.light
                  : Brightness.dark,
            );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: Scaffold(
        backgroundColor: palette.pageBg,
        // Keep the full-screen ambient wallpaper/backdrop anchored during
        // keyboard animations so the background image never jumps upward.
        resizeToAvoidBottomInset: false,
        body: Stack(
          children: [
            Positioned.fill(child: JadeAmbientBackdrop(palette: palette)),
            SafeArea(
              bottom: false,
              child: Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.viewInsetsOf(context).bottom,
                ),
                child: Column(
                  children: [
                    _JadeGlassHeader(
                      title: title,
                      leading: leading,
                      trailing: trailing,
                      onBack: onBack,
                      palette: palette,
                    ),
                    Expanded(child: body),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _JadeGlassHeader extends StatelessWidget {
  const _JadeGlassHeader({
    required this.title,
    required this.palette,
    this.leading,
    this.trailing,
    this.onBack,
  });

  final String title;
  final JadeGlassPalette palette;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop() || onBack != null;
    final backTooltip = MaterialLocalizations.of(context).backButtonTooltip;
    return SizedBox(
      height: 52,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (leading != null)
              Align(alignment: Alignment.centerLeft, child: leading!)
            else if (canPop)
              Align(
                alignment: Alignment.centerLeft,
                child: Semantics(
                  button: true,
                  label: backTooltip,
                  child: Tooltip(
                    message: backTooltip,
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: palette.glassCardBg,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: palette.glassCardBorder,
                          width: AndroidDisplayPolish.hairlineBorderWidth(),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: AndroidDisplayPolish.softenShadow(
                              palette.glassShadow,
                            ),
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
                          onTap: onBack ?? () => Navigator.of(context).maybePop(),
                          child: Icon(
                            Icons.arrow_back_ios_new_rounded,
                            size: 16,
                            color: palette.textPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 64),
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.4,
                ),
              ),
            ),
            if (trailing != null)
              Align(alignment: Alignment.centerRight, child: trailing!),
          ],
        ),
      ),
    );
  }
}

class JadeGlassCard extends StatelessWidget {
  const JadeGlassCard({
    super.key,
    required this.child,
    this.radius = 20,
    this.padding,
    this.clipBehavior = Clip.antiAlias,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final Clip clipBehavior;

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: palette.glassCardBg,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: palette.glassCardBorder,
          width: AndroidDisplayPolish.hairlineBorderWidth(),
        ),
        boxShadow: [
          BoxShadow(
            color: AndroidDisplayPolish.softenShadow(palette.glassShadow),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: clipBehavior,
      child: child,
    );
  }
}

class JadeGlassIconBox extends StatelessWidget {
  const JadeGlassIconBox({
    super.key,
    required this.icon,
    required this.background,
    required this.color,
    this.themedIcon,
    this.size = 36,
    this.iconSize = 19,
    this.radius = 11,
  });

  final IconData icon;
  final Color background;
  final Color color;
  final ShopThemedIconKind? themedIcon;
  final double size;
  final double iconSize;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(radius),
      ),
      alignment: Alignment.center,
      child: themedIcon != null
          ? ShopThemedIcon(
              kind: themedIcon!,
              fallback: icon,
              color: color,
              size: iconSize,
            )
          : Icon(icon, color: color, size: iconSize),
    );
  }
}

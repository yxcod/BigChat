import 'package:flutter/material.dart';

import '../../../app/theme/app_effects_controller.dart';
import '../../../app/theme/app_theme_controller.dart';
import '../../../shared/widgets/jade_glass_scaffold.dart';
import '../../star_shop/shop_page.dart';
import '../../star_shop/skin.dart';

class ThemeSettingsPage extends StatelessWidget {
  const ThemeSettingsPage({super.key, required this.controller});

  final AppThemeController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([controller, AppEffectsController.instance]),
      builder: (context, _) {
        final palette = JadeGlassPalette.of(context);
        final skin = ShopSkin.of(context);
        final spec = skin.spec;
        final accent = spec.accent(palette.isDark);
        final accentEnd = palette.isDark
            ? spec.accentEndDark
            : spec.accentEndLight;
        final compact = MediaQuery.sizeOf(context).height < 660;
        final effectsOn = AppEffectsController.instance.enabled;

        return JadeGlassPageScaffold(
          title: '主题设置',
          body: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              14,
              compact ? 6 : 10,
              14,
              MediaQuery.paddingOf(context).bottom + 24,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 2, 4, 10),
                  child: Text(
                    '外观模式',
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: _ThemePreviewCard(
                        key: const Key('light_theme_option'),
                        title: '浅色主题',
                        subtitle: '清透玉璃白昼风格',
                        darkPreview: false,
                        accent: spec.accent(false),
                        accentEnd: spec.accentEndLight,
                        selected: controller.themeMode == ThemeMode.light,
                        palette: palette,
                        compact: compact,
                        onTap: () => controller.setThemeMode(ThemeMode.light),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _ThemePreviewCard(
                        key: const Key('dark_theme_option'),
                        title: '深色主题',
                        subtitle: '静谧深翠夜间护眼',
                        darkPreview: true,
                        accent: spec.accent(true),
                        accentEnd: spec.accentEndDark,
                        selected: controller.themeMode == ThemeMode.dark,
                        palette: palette,
                        compact: compact,
                        onTap: () => controller.setThemeMode(ThemeMode.dark),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 2, 4, 10),
                  child: Text(
                    '个性装扮套装',
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        Color.alphaBlend(
                          accent.withValues(
                            alpha: palette.isDark ? 0.18 : 0.12,
                          ),
                          palette.glassCardBg,
                        ),
                        Color.alphaBlend(
                          accentEnd.withValues(
                            alpha: palette.isDark ? 0.14 : 0.09,
                          ),
                          palette.glassCardBg,
                        ),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: accent.withValues(
                        alpha: palette.isDark ? 0.34 : 0.26,
                      ),
                      width: 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: palette.glassShadow,
                        blurRadius: 16,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => openStarShop(context, settings: true),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 15,
                          vertical: 14,
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [accent, accentEnd],
                                ),
                                borderRadius: BorderRadius.circular(14),
                                boxShadow: [
                                  BoxShadow(
                                    color: accent.withValues(alpha: 0.30),
                                    blurRadius: 10,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.auto_awesome_rounded,
                                color: Colors.white,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    skin.suite == 0
                                        ? '当前套装 · 玉璃默认'
                                        : (spec.badgeLabel.isEmpty
                                              ? '当前套装 · 主题装扮'
                                              : '当前套装 · ${spec.badgeLabel}'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: palette.textPrimary,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '前往我的装扮 / 星贝商城切换更多主题',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: palette.textSecondary,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              color: accent,
                              size: 22,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                JadeGlassCard(
                  radius: 20,
                  child: SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 15,
                      vertical: 4,
                    ),
                    secondary: JadeGlassIconBox(
                      icon: Icons.blur_on_rounded,
                      background: palette.emeraldTileBg,
                      color: palette.accentIcon,
                      size: 38,
                      iconSize: 20,
                      radius: 12,
                    ),
                    title: Text(
                      '界面动态粒子特效',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      '关闭后可进一步降低老机型功耗',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    value: effectsOn,
                    activeThumbColor: Colors.white,
                    activeTrackColor: palette.accentIcon,
                    inactiveThumbColor: Colors.white,
                    inactiveTrackColor: palette.isDark
                        ? const Color(0xFF283C34)
                        : const Color(0xFFD6E3DD),
                    trackOutlineColor: const WidgetStatePropertyAll(
                      Colors.transparent,
                    ),
                    onChanged: (value) =>
                        AppEffectsController.instance.setEnabled(value),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ThemePreviewCard extends StatelessWidget {
  const _ThemePreviewCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.darkPreview,
    required this.accent,
    required this.accentEnd,
    required this.selected,
    required this.palette,
    required this.compact,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool darkPreview;
  final Color accent;
  final Color accentEnd;
  final bool selected;
  final JadeGlassPalette palette;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bgGradient = darkPreview
        ? const [Color(0xFF0D2420), Color(0xFF0F172A), Color(0xFF091318)]
        : const [Color(0xFFDCFCE7), Color(0xFFEFF6FF), Color(0xFFFFFFFF)];
    final leftBubbleBg = darkPreview
        ? Colors.white.withValues(alpha: 0.13)
        : Colors.white.withValues(alpha: 0.94);
    final leftBubbleText = darkPreview
        ? const Color(0xFFE2E8F0)
        : const Color(0xFF0F2C24);
    final dockBg = darkPreview
        ? Colors.white.withValues(alpha: 0.11)
        : Colors.white.withValues(alpha: 0.90);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      decoration: BoxDecoration(
        color: palette.glassCardBg,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: selected ? palette.accentIcon : palette.glassCardBorder,
          width: selected ? 2 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: selected
                ? palette.accentIcon.withValues(alpha: 0.20)
                : palette.glassShadow,
            blurRadius: selected ? 18 : 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(11),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  height: compact ? 156 : 188,
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: bgGradient,
                    ),
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(
                      color: darkPreview
                          ? Colors.white.withValues(alpha: 0.10)
                          : Colors.black.withValues(alpha: 0.06),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 48,
                          height: 10,
                          decoration: BoxDecoration(
                            color: darkPreview
                                ? Colors.white.withValues(alpha: 0.16)
                                : Colors.black.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: leftBubbleBg,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Text(
                            darkPreview ? '晚安～' : '早安！',
                            style: TextStyle(
                              color: leftBubbleText,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.centerRight,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [accent, accentEnd],
                            ),
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Text(
                            darkPreview ? '深翠护眼' : '玉璃浅色',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      const Spacer(),
                      Container(
                        height: 22,
                        decoration: BoxDecoration(
                          color: dockBg,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            Container(
                              width: 11,
                              height: 11,
                              decoration: BoxDecoration(
                                color: accent,
                                shape: BoxShape.circle,
                              ),
                            ),
                            Container(
                              width: 11,
                              height: 11,
                              decoration: BoxDecoration(
                                color: darkPreview
                                    ? Colors.white.withValues(alpha: 0.25)
                                    : Colors.black.withValues(alpha: 0.14),
                                shape: BoxShape.circle,
                              ),
                            ),
                            Container(
                              width: 11,
                              height: 11,
                              decoration: BoxDecoration(
                                color: darkPreview
                                    ? Colors.white.withValues(alpha: 0.25)
                                    : Colors.black.withValues(alpha: 0.14),
                                shape: BoxShape.circle,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: selected
                                  ? palette.accentIcon
                                  : palette.textPrimary,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: palette.textSecondary,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    selected
                        ? Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: palette.accentIcon,
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: const Icon(
                              Icons.check_rounded,
                              color: Colors.white,
                              size: 14,
                            ),
                          )
                        : Container(
                            width: 20,
                            height: 20,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: palette.textSecondary.withValues(
                                  alpha: 0.30,
                                ),
                                width: 1.5,
                              ),
                            ),
                          ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

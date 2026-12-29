import 'package:flutter/material.dart';

import '../../../app/theme/app_theme_controller.dart';
import '../../../shared/widgets/jade_glass_scaffold.dart';

class ThemeSettingsPage extends StatelessWidget {
  const ThemeSettingsPage({super.key, required this.controller});

  final AppThemeController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final palette = JadeGlassPalette.of(context);
        final compact = MediaQuery.sizeOf(context).height < 660;
        final iconBoxSize = compact ? 34.0 : 42.0;
        final iconSize = compact ? 18.0 : 22.0;
        final iconRadius = compact ? 11.0 : 13.0;
        final titleSize = compact ? 14.5 : 16.0;
        final subtitleSize = compact ? 11.5 : 12.5;
        final rowPadding = compact
            ? const EdgeInsets.symmetric(horizontal: 14, vertical: 2)
            : const EdgeInsets.symmetric(horizontal: 16, vertical: 10);
        final dividerIndent = compact ? 60.0 : 72.0;

        return JadeGlassPageScaffold(
          title: '主题设置',
          body: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              12,
              compact ? 4 : 8,
              12,
              MediaQuery.paddingOf(context).bottom + 24,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: compact
                      ? const EdgeInsets.fromLTRB(6, 2, 6, 6)
                      : const EdgeInsets.fromLTRB(8, 4, 8, 9),
                  child: Text(
                    '外观模式',
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: compact ? 12 : 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                JadeGlassCard(
                  radius: 20,
                  child: Material(
                    color: Colors.transparent,
                    child: Column(
                      children: [
                        _ThemeOptionTile(
                          key: const Key('light_theme_option'),
                          title: '浅色主题',
                          subtitle: '清透玉璃白昼风格',
                          icon: Icons.light_mode_rounded,
                          iconBg: palette.emeraldTileBg,
                          iconColor: palette.accentIcon,
                          palette: palette,
                          compact: compact,
                          iconBoxSize: iconBoxSize,
                          iconSize: iconSize,
                          iconRadius: iconRadius,
                          titleSize: titleSize,
                          subtitleSize: subtitleSize,
                          rowPadding: rowPadding,
                          selected: controller.themeMode == ThemeMode.light,
                          onTap: () => controller.setThemeMode(ThemeMode.light),
                        ),
                        Divider(
                          height: 1,
                          indent: dividerIndent,
                          endIndent: 16,
                          color: palette.divider,
                        ),
                        _ThemeOptionTile(
                          key: const Key('dark_theme_option'),
                          title: '深色主题',
                          subtitle: '静谧深翠夜间护眼',
                          icon: Icons.dark_mode_rounded,
                          iconBg: palette.slateTileBg,
                          iconColor: palette.slateIcon,
                          palette: palette,
                          compact: compact,
                          iconBoxSize: iconBoxSize,
                          iconSize: iconSize,
                          iconRadius: iconRadius,
                          titleSize: titleSize,
                          subtitleSize: subtitleSize,
                          rowPadding: rowPadding,
                          selected: controller.themeMode == ThemeMode.dark,
                          onTap: () => controller.setThemeMode(ThemeMode.dark),
                        ),
                      ],
                    ),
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

class _ThemeOptionTile extends StatelessWidget {
  const _ThemeOptionTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.palette,
    required this.compact,
    required this.iconBoxSize,
    required this.iconSize,
    required this.iconRadius,
    required this.titleSize,
    required this.subtitleSize,
    required this.rowPadding,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final JadeGlassPalette palette;
  final bool compact;
  final double iconBoxSize;
  final double iconSize;
  final double iconRadius;
  final double titleSize;
  final double subtitleSize;
  final EdgeInsetsGeometry rowPadding;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: compact,
      visualDensity: compact
          ? const VisualDensity(vertical: -1)
          : VisualDensity.standard,
      horizontalTitleGap: compact ? 12 : 14,
      contentPadding: rowPadding,
      leading: JadeGlassIconBox(
        icon: icon,
        background: selected ? palette.emeraldTileBg : iconBg,
        color: selected ? palette.accentIcon : iconColor,
        size: iconBoxSize,
        iconSize: iconSize,
        radius: iconRadius,
      ),
      title: Text(
        title,
        style: TextStyle(
          color: selected ? palette.accentIcon : palette.textPrimary,
          fontSize: titleSize,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Padding(
        padding: EdgeInsets.only(top: compact ? 0 : 2),
        child: Text(
          subtitle,
          style: TextStyle(
            color: palette.textSecondary,
            fontSize: subtitleSize,
          ),
        ),
      ),
      trailing: selected
          ? Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: palette.accentIcon,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: const Icon(
                Icons.check_rounded,
                color: Colors.white,
                size: 15,
              ),
            )
          : Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: palette.textSecondary.withValues(alpha: 0.28),
                  width: 1.5,
                ),
              ),
            ),
      onTap: onTap,
    );
  }
}

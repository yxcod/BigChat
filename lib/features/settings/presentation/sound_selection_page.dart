import 'dart:async';

import 'package:flutter/material.dart';

import '../../../shared/widgets/jade_glass_scaffold.dart';
import '../application/app_notification_feedback_service.dart';
import '../domain/app_settings.dart';

class SoundSelectionPage extends StatelessWidget {
  const SoundSelectionPage({super.key, required this.selectedSoundId});

  final String selectedSoundId;

  (IconData, Color, Color) _iconSpec(
    String soundId,
    JadeGlassPalette palette,
  ) {
    switch (soundId) {
      case 'tri_tone':
        return (
          Icons.graphic_eq_rounded,
          palette.tealTileBg,
          palette.tealIcon,
        );
      case 'note':
        return (
          Icons.music_note_rounded,
          palette.jadeTileBg,
          palette.jadeIcon,
        );
      case 'glass':
        return (
          Icons.auto_awesome_rounded,
          palette.emeraldTileBg,
          palette.accentIcon,
        );
      case 'bell':
        return (
          Icons.notifications_active_outlined,
          palette.slateTileBg,
          palette.slateIcon,
        );
      default:
        return (
          Icons.notifications_none_rounded,
          palette.emeraldTileBg,
          palette.accentIcon,
        );
    }
  }

  String _soundSubtitle(String soundId) {
    switch (soundId) {
      case 'tri_tone':
        return '清脆三音节提示';
      case 'note':
        return '轻柔单音提示';
      case 'glass':
        return '晶莹玉璃清响';
      case 'bell':
        return '悦耳清脆铃声';
      default:
        return '跟随系统默认通知音效';
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final compact = MediaQuery.sizeOf(context).height < 660;
    final iconBoxSize = compact ? 34.0 : 42.0;
    final iconSize = compact ? 18.0 : 22.0;
    final iconRadius = compact ? 11.0 : 13.0;
    final titleSize = compact ? 14.5 : 16.0;
    final subtitleSize = compact ? 11.5 : 12.5;
    final rowPadding = compact
        ? const EdgeInsets.symmetric(horizontal: 14, vertical: 2)
        : const EdgeInsets.symmetric(horizontal: 16, vertical: 9);
    final dividerIndent = compact ? 60.0 : 72.0;
    final density = compact
        ? const VisualDensity(vertical: -1)
        : VisualDensity.standard;

    return JadeGlassPageScaffold(
      title: '消息提示音',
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
                '选择提示音（点击即试听并应用）',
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
                    for (var i = 0; i < NotificationSound.values.length; i++) ...[
                      if (i > 0)
                        Divider(
                          height: 1,
                          indent: dividerIndent,
                          endIndent: 16,
                          color: palette.divider,
                        ),
                      Builder(
                        builder: (context) {
                          final sound = NotificationSound.values[i];
                          final selected = sound.id == selectedSoundId;
                          final (icon, iconBg, iconColor) = _iconSpec(
                            sound.id,
                            palette,
                          );
                          return ListTile(
                            key: ValueKey('notification_sound_${sound.id}'),
                            dense: compact,
                            visualDensity: density,
                            horizontalTitleGap: compact ? 12 : 14,
                            contentPadding: rowPadding,
                            leading: JadeGlassIconBox(
                              icon: icon,
                              background: selected
                                  ? palette.emeraldTileBg
                                  : iconBg,
                              color: selected ? palette.accentIcon : iconColor,
                              size: iconBoxSize,
                              iconSize: iconSize,
                              radius: iconRadius,
                            ),
                            title: Text(
                              sound.label,
                              style: TextStyle(
                                color: selected
                                    ? palette.accentIcon
                                    : palette.textPrimary,
                                fontSize: titleSize,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Padding(
                              padding: EdgeInsets.only(top: compact ? 0 : 2),
                              child: Text(
                                _soundSubtitle(sound.id),
                                style: TextStyle(
                                  color: palette.textSecondary,
                                  fontSize: subtitleSize,
                                ),
                              ),
                            ),
                            trailing: _JadeSelectionIndicator(
                              selected: selected,
                              palette: palette,
                            ),
                            onTap: () {
                              Navigator.pop(context, sound.id);
                              unawaited(
                                AppNotificationTonePlayer.play(sound.id),
                              );
                            },
                          );
                        },
                      ),
                    ],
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

class _JadeSelectionIndicator extends StatelessWidget {
  const _JadeSelectionIndicator({
    required this.selected,
    required this.palette,
  });

  final bool selected;
  final JadeGlassPalette palette;

  @override
  Widget build(BuildContext context) {
    if (selected) {
      return Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          color: palette.accentIcon,
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: const Icon(Icons.check_rounded, color: Colors.white, size: 15),
      );
    }
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: palette.textSecondary.withValues(alpha: 0.28),
          width: 1.5,
        ),
      ),
    );
  }
}

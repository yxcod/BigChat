import 'package:flutter/material.dart';

import '../../../core/notifications/push_notification_service.dart';
import '../../../shared/widgets/jade_glass_scaffold.dart';
import '../data/app_settings_repository.dart';
import '../domain/app_settings.dart';
import 'sound_selection_page.dart';

class NotificationSettingsPage extends StatefulWidget {
  const NotificationSettingsPage({super.key, required this.repository});

  final AppSettingsRepository repository;

  @override
  State<NotificationSettingsPage> createState() =>
      _NotificationSettingsPageState();
}

class _NotificationSettingsPageState extends State<NotificationSettingsPage> {
  AppSettings _settings = const AppSettings();
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final settings = await widget.repository.load();
    if (!mounted) return;
    setState(() {
      _settings = settings;
      _loading = false;
    });
  }

  Future<void> _update(
    AppSettings settings,
    Future<void> Function() persist,
  ) async {
    setState(() => _settings = settings);
    await persist();
    await PushNotificationService.instance.syncAuthenticatedSession();
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final selectedSound = NotificationSound.byId(_settings.messageSoundId);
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
    final sectionGap = compact ? 12.0 : 18.0;
    final sectionLabelPad = compact
        ? const EdgeInsets.fromLTRB(6, 2, 6, 6)
        : const EdgeInsets.fromLTRB(8, 4, 8, 9);
    final density = compact
        ? const VisualDensity(vertical: -1)
        : VisualDensity.standard;
    final soundEnabled = _settings.messageSoundEnabled;

    return JadeGlassPageScaffold(
      title: '通知',
      body: _loading
          ? Center(
              child: CircularProgressIndicator(color: palette.accentIcon),
            )
          : SingleChildScrollView(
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
                    padding: sectionLabelPad,
                    child: Text(
                      '提醒方式',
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
                          _NotificationSwitchTile(
                            key: const Key('vibration_switch'),
                            title: '震动',
                            subtitle: '收到新消息时震动提醒',
                            icon: Icons.vibration_rounded,
                            iconBg: palette.emeraldTileBg,
                            iconColor: palette.accentIcon,
                            palette: palette,
                            compact: compact,
                            iconBoxSize: iconBoxSize,
                            iconSize: iconSize,
                            iconRadius: iconRadius,
                            titleSize: titleSize,
                            subtitleSize: subtitleSize,
                            value: _settings.vibrationEnabled,
                            onChanged: (value) => _update(
                              _settings.copyWith(vibrationEnabled: value),
                              () =>
                                  widget.repository.setVibrationEnabled(value),
                            ),
                          ),
                          Divider(
                            height: 1,
                            indent: dividerIndent,
                            endIndent: 16,
                            color: palette.divider,
                          ),
                          _NotificationSwitchTile(
                            key: const Key('banner_switch'),
                            title: '横幅',
                            subtitle: '在屏幕顶部弹出消息预览',
                            icon: Icons.notifications_active_outlined,
                            iconBg: palette.tealTileBg,
                            iconColor: palette.tealIcon,
                            palette: palette,
                            compact: compact,
                            iconBoxSize: iconBoxSize,
                            iconSize: iconSize,
                            iconRadius: iconRadius,
                            titleSize: titleSize,
                            subtitleSize: subtitleSize,
                            value: _settings.bannerEnabled,
                            onChanged: (value) => _update(
                              _settings.copyWith(bannerEnabled: value),
                              () => widget.repository.setBannerEnabled(value),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(height: sectionGap),
                  Padding(
                    padding: sectionLabelPad,
                    child: Text(
                      '声音提示',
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
                          _NotificationSwitchTile(
                            key: const Key('message_sound_switch'),
                            title: '消息提示音',
                            subtitle: '开启后播放新消息提示音效',
                            icon: Icons.volume_up_outlined,
                            iconBg: palette.jadeTileBg,
                            iconColor: palette.jadeIcon,
                            palette: palette,
                            compact: compact,
                            iconBoxSize: iconBoxSize,
                            iconSize: iconSize,
                            iconRadius: iconRadius,
                            titleSize: titleSize,
                            subtitleSize: subtitleSize,
                            value: soundEnabled,
                            onChanged: (value) => _update(
                              _settings.copyWith(messageSoundEnabled: value),
                              () => widget.repository.setMessageSoundEnabled(
                                value,
                              ),
                            ),
                          ),
                          Divider(
                            height: 1,
                            indent: dividerIndent,
                            endIndent: 16,
                            color: palette.divider,
                          ),
                          ListTile(
                            key: const Key('message_sound_settings_entry'),
                            dense: compact,
                            visualDensity: density,
                            horizontalTitleGap: compact ? 12 : 14,
                            contentPadding: rowPadding,
                            enabled: soundEnabled,
                            leading: Opacity(
                              opacity: soundEnabled ? 1 : 0.45,
                              child: JadeGlassIconBox(
                                icon: Icons.music_note_rounded,
                                background: palette.slateTileBg,
                                color: palette.slateIcon,
                                size: iconBoxSize,
                                iconSize: iconSize,
                                radius: iconRadius,
                              ),
                            ),
                            title: Text(
                              '消息提示音设置',
                              style: TextStyle(
                                color: soundEnabled
                                    ? palette.textPrimary
                                    : palette.textSecondary,
                                fontSize: titleSize,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Padding(
                              padding: EdgeInsets.only(top: compact ? 0 : 2),
                              child: Text(
                                soundEnabled
                                    ? '自定义收到消息时的提示音效'
                                    : '开启消息提示音后可自定义音效',
                                style: TextStyle(
                                  color: palette.textSecondary.withValues(
                                    alpha: soundEnabled ? 1 : 0.7,
                                  ),
                                  fontSize: subtitleSize,
                                ),
                              ),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: compact ? 8 : 10,
                                    vertical: compact ? 2.5 : 3.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: soundEnabled
                                        ? palette.emeraldTileBg
                                        : palette.slateTileBg.withValues(
                                            alpha: 0.7,
                                          ),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Text(
                                    selectedSound.label,
                                    style: TextStyle(
                                      color: soundEnabled
                                          ? palette.accentIcon
                                          : palette.textSecondary,
                                      fontSize: compact ? 11.5 : 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  color: palette.textSecondary.withValues(
                                    alpha: soundEnabled ? 1 : 0.45,
                                  ),
                                  size: compact ? 20 : 22,
                                ),
                              ],
                            ),
                            onTap: () async {
                              final soundId = await Navigator.push<String>(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => SoundSelectionPage(
                                    selectedSoundId: _settings.messageSoundId,
                                  ),
                                ),
                              );
                              if (soundId == null || !mounted) return;
                              await _update(
                                _settings.copyWith(messageSoundId: soundId),
                                () =>
                                    widget.repository.setMessageSoundId(soundId),
                              );
                            },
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
}

class _NotificationSwitchTile extends StatelessWidget {
  const _NotificationSwitchTile({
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
    required this.value,
    required this.onChanged,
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
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      dense: compact,
      visualDensity: compact
          ? const VisualDensity(vertical: -1)
          : VisualDensity.standard,
      contentPadding: compact
          ? const EdgeInsets.symmetric(horizontal: 14, vertical: 1)
          : const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      secondary: JadeGlassIconBox(
        icon: icon,
        background: iconBg,
        color: iconColor,
        size: iconBoxSize,
        iconSize: iconSize,
        radius: iconRadius,
      ),
      title: Text(
        title,
        style: TextStyle(
          color: palette.textPrimary,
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
      value: value,
      activeThumbColor: Colors.white,
      activeTrackColor: palette.accentIcon,
      inactiveThumbColor: Colors.white,
      inactiveTrackColor: palette.isDark
          ? Colors.white.withValues(alpha: 0.16)
          : const Color(0xFFD6E3DD),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      onChanged: onChanged,
    );
  }
}

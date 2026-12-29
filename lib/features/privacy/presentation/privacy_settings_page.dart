import 'package:flutter/material.dart';

import '../../../shared/widgets/jade_glass_scaffold.dart';
import '../../star_shop/skin.dart';
import '../application/privacy_settings_service.dart';

class PrivacySettingsPage extends StatefulWidget {
  const PrivacySettingsPage({super.key});

  @override
  State<PrivacySettingsPage> createState() => _PrivacySettingsPageState();
}

class _PrivacySettingsPageState extends State<PrivacySettingsPage> {
  final _service = PrivacySettingsService.instance;
  late double _readSeconds;
  late double _unreadSeconds;

  @override
  void initState() {
    super.initState();
    _readSeconds = _service.settings.readDestroySeconds.toDouble();
    _unreadSeconds = _service.settings.unreadDestroySeconds.toDouble();
  }

  Future<void> _saveDelays() async {
    await _service.setDestroyDelays(
      readSeconds: _readSeconds.round(),
      unreadSeconds: _unreadSeconds.round(),
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('隐私参数已保存'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final compact = MediaQuery.sizeOf(context).height < 660;
    final sectionLabelPad = compact
        ? const EdgeInsets.fromLTRB(6, 2, 6, 6)
        : const EdgeInsets.fromLTRB(8, 4, 8, 9);

    return JadeGlassPageScaffold(
      title: '隐私参数设置',
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          12,
          compact ? 4 : 8,
          12,
          MediaQuery.paddingOf(context).bottom + 28,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: sectionLabelPad,
              child: Text(
                '消息自动销毁',
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: compact ? 12 : 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            _DelayCard(
              title: '已读后销毁',
              description: '对方阅读后，双方消息将在设定时间后从内存销毁',
              icon: Icons.timer_outlined,
              iconBg: palette.emeraldTileBg,
              iconColor: palette.accentIcon,
              value: _readSeconds,
              min: 5,
              max: 60,
              divisions: 11,
              compact: compact,
              onChanged: (value) => setState(() => _readSeconds = value),
            ),
            SizedBox(height: compact ? 10 : 14),
            _DelayCard(
              title: '未读消息销毁',
              description: '即使消息一直未读，也会在设定时间后自动销毁',
              icon: Icons.hourglass_bottom_rounded,
              iconBg: palette.tealTileBg,
              iconColor: palette.tealIcon,
              value: _unreadSeconds,
              min: 60,
              max: 300,
              divisions: 24,
              compact: compact,
              onChanged: (value) => setState(() => _unreadSeconds = value),
            ),
            SizedBox(height: compact ? 12 : 18),
            Padding(
              padding: sectionLabelPad,
              child: Text(
                '伪装与解锁',
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: compact ? 12 : 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            JadeGlassCard(
              radius: 20,
              padding: EdgeInsets.all(compact ? 14 : 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      JadeGlassIconBox(
                        icon: Icons.calculate_outlined,
                        background: palette.jadeTileBg,
                        color: palette.jadeIcon,
                        size: compact ? 36 : 42,
                        iconSize: compact ? 19 : 22,
                        radius: compact ? 11 : 13,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          '计算器解锁',
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontSize: compact ? 15 : 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: compact ? 10 : 12),
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.all(compact ? 10 : 13),
                    decoration: BoxDecoration(
                      color: palette.softChipBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: palette.softChipBorder,
                        width: 1,
                      ),
                    ),
                    child: Text(
                      '重新打开全信时，输入手机当前的 4 位时分（24 小时制）。例如上午 8 点 05 分输入 0805。输错请按 C 清空重试。时间可被他人获知，请同时使用手机锁屏保护。',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: compact ? 12.5 : 13.5,
                        height: 1.55,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: compact ? 18 : 24),
            Builder(
              builder: (context) {
                final skin = ShopSkin.of(context);
                final btnGrad = skin.suite != 0
                    ? [skin.spec.accentLight, skin.spec.accentEndLight]
                    : const [Color(0xFF07C160), Color(0xFF10B981)];
                return DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: btnGrad,
                    ),
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: [
                      BoxShadow(
                        color: btnGrad.first.withValues(alpha: 0.24),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(18),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: _saveDelays,
                      child: SizedBox(
                        height: compact ? 46 : 52,
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.check_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                            SizedBox(width: 8),
                            Text(
                              '保存设置',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _DelayCard extends StatelessWidget {
  const _DelayCard({
    required this.title,
    required this.description,
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.compact,
    required this.onChanged,
  });

  final String title;
  final String description;
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final bool compact;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return JadeGlassCard(
      radius: 20,
      padding: EdgeInsets.fromLTRB(
        16,
        compact ? 14 : 16,
        16,
        compact ? 10 : 14,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              JadeGlassIconBox(
                icon: icon,
                background: iconBg,
                color: iconColor,
                size: compact ? 36 : 42,
                iconSize: compact ? 19 : 22,
                radius: compact ? 11 : 13,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: compact ? 15 : 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      description,
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: compact ? 11.5 : 12.5,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 9 : 11,
                  vertical: compact ? 3.5 : 4.5,
                ),
                decoration: BoxDecoration(
                  color: palette.emeraldTileBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  '${value.round()} 秒',
                  style: TextStyle(
                    color: palette.accentIcon,
                    fontSize: compact ? 12 : 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: compact ? 6 : 10),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: palette.accentIcon,
              inactiveTrackColor: palette.softChipBg,
              thumbColor: palette.accentIcon,
              overlayColor: palette.accentIcon.withValues(alpha: 0.16),
              valueIndicatorColor: palette.accentIcon,
              valueIndicatorTextStyle: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
              trackHeight: 5,
              activeTickMarkColor: Colors.white.withValues(alpha: 0.45),
              inactiveTickMarkColor: Colors.transparent,
            ),
            child: Slider(
              value: value,
              min: min,
              max: max,
              divisions: divisions,
              label: '${value.round()} 秒',
              onChanged: onChanged,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${min.round()}秒',
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  '${max.round()}秒',
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

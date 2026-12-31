import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme/app_effects_controller.dart';
import '../../shared/widgets/app_modal.dart';
import '../../shared/widgets/jade_glass_scaffold.dart';
import '../star_shop/skin.dart';
import 'spark_model.dart';

bool get _isSparkTestEnv {
  if (kIsWeb) return false;
  try {
    return Platform.environment['FLUTTER_TEST'] == 'true';
  } catch (_) {
    return false;
  }
}

/// Animated, suite-aware procedural Spark Emblem faithfully rendering all 8
/// BigChat suites across Lv.1~Lv.6 + `warn` + `decayed` states.
class SparkEmblem extends StatefulWidget {
  const SparkEmblem({
    super.key,
    required this.level,
    this.state = 'active',
    this.size = 24,
    this.skinOverride,
    this.animateInTests = false,
  });

  final int level;
  final String state;
  final double size;
  final ShopSkin? skinOverride;
  final bool animateInTests;

  @override
  State<SparkEmblem> createState() => _SparkEmblemState();
}

class _SparkEmblemState extends State<SparkEmblem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  bool get _shouldAnimate {
    if (!AppEffectsController.instance.enabled) return false;
    if (_isSparkTestEnv && !widget.animateInTests) return false;
    return true;
  }

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    );
    if (_shouldAnimate) _ctrl.repeat();
    AppEffectsController.instance.addListener(_onFxToggle);
  }

  void _onFxToggle() {
    if (!mounted) return;
    if (_shouldAnimate) {
      if (!_ctrl.isAnimating) _ctrl.repeat();
    } else {
      _ctrl.stop();
    }
    setState(() {});
  }

  @override
  void dispose() {
    AppEffectsController.instance.removeListener(_onFxToggle);
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final skin = widget.skinOverride ?? ShopSkin.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final theme = SparkVisualTheme.fromSkin(skin, dark: dark);
    final lv = widget.level.clamp(0, sparkMaxLevel);

    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (_, _) => CustomPaint(
          painter: _SparkEmblemPainter(
            theme: theme,
            level: lv,
            state: widget.state,
            timeSec: _ctrl.value * 6.0,
          ),
        ),
      ),
    );
  }
}

class _SparkEmblemPainter extends CustomPainter {
  const _SparkEmblemPainter({
    required this.theme,
    required this.level,
    required this.state,
    required this.timeSec,
  });

  final SparkVisualTheme theme;
  final int level;
  final String state;
  final double timeSec;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w * 0.5;
    final cy = h * 0.54;
    final s = math.min(w, h) * 0.34;
    final t = math.max(0.0, timeSec);
    final effLv = level <= 0 ? 1 : level;

    final isWarn = state == 'warn';
    final isDecayed = state == 'decayed';
    final isPending = state == 'pending' && level == 0;

    final Color c1 = isWarn
        ? const Color(0xFF38BDF8)
        : isDecayed
        ? const Color(0xFFF43F5E)
        : theme.primary;
    final Color c2 = isWarn
        ? const Color(0xFF64748B)
        : isDecayed
        ? const Color(0xFF881337)
        : theme.secondary;
    final Color c3 = isWarn
        ? const Color(0xFFE0F2FE)
        : isDecayed
        ? const Color(0xFFFECDD3)
        : theme.highlight;

    final pulse = 1.0 + math.sin(t * (2.5 + effLv * 0.5)) * (0.035 + effLv * 0.007);
    final sway = math.sin(t * 3.1) * s * 0.06;
    final baseAlpha = isPending ? 0.58 : 1.0;

    // 1. Ambient glow halo (Lv.2+)
    if (effLv >= 2 && !isPending) {
      final haloR = math.max(2.0, s * (1.06 + effLv * 0.11) * pulse);
      canvas.drawCircle(
        Offset(cx, cy),
        haloR,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(cx, cy),
            haloR,
            [
              c1.withValues(alpha: 0.52),
              c2.withValues(alpha: 0.18),
              Colors.transparent,
            ],
            const [0.0, 0.55, 1.0],
          ),
      );
    }

    // 2. Orbital halo rings (Lv.4+)
    if (effLv >= 4 && !isPending) {
      canvas.save();
      canvas.translate(cx, cy);
      canvas.rotate(t * 0.9);
      final ringPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.0, s * 0.07)
        ..color = c3.withValues(alpha: 0.72);
      canvas.save();
      canvas.rotate(0.35);
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: s * 2.24, height: s * 0.88),
        ringPaint,
      );
      final ang = t * 2.6;
      canvas.drawCircle(
        Offset(math.cos(ang) * s * 1.12, math.sin(ang) * s * 0.44),
        math.max(1.2, s * 0.11),
        Paint()..color = Colors.white,
      );
      canvas.restore();
      if (effLv >= 5) {
        canvas.save();
        canvas.rotate(-0.45);
        canvas.drawOval(
          Rect.fromCenter(center: Offset.zero, width: s * 2.32, height: s * 0.92),
          ringPaint..color = c1.withValues(alpha: 0.65),
        );
        canvas.restore();
      }
      canvas.restore();
    }

    // 3. Suite-Specific Silhouette
    canvas.save();
    canvas.translate(cx, cy);
    canvas.scale(pulse, pulse);
    final fillPaint = Paint()
      ..shader = ui.Gradient.linear(
        Offset(0, -s * 1.1),
        Offset(0, s * 0.85),
        [
          c3.withValues(alpha: baseAlpha),
          c2.withValues(alpha: baseAlpha),
          c1.withValues(alpha: baseAlpha),
        ],
        const [0.0, 0.45, 1.0],
      );

    if (theme.motif == SparkMotifKind.quantum && !isWarn && !isDecayed) {
      final hex = Path();
      for (int k = 0; k < 6; k++) {
        final a = k * math.pi / 3 - math.pi / 2 + math.sin(t * 2) * 0.08;
        final r = s * (k.isEven ? 0.98 : 0.72);
        final pt = Offset(math.cos(a) * r, math.sin(a) * r);
        if (k == 0) {
          hex.moveTo(pt.dx, pt.dy);
        } else {
          hex.lineTo(pt.dx, pt.dy);
        }
      }
      hex.close();
      canvas.drawPath(hex, fillPaint);
    } else if (theme.motif == SparkMotifKind.nebula && !isWarn && !isDecayed) {
      final star = Path();
      for (int k = 0; k < 8; k++) {
        final a = k * math.pi / 4 - math.pi / 2;
        final r = k.isEven ? s * (k == 0 ? 1.18 : 0.92) : s * 0.36;
        final px = math.cos(a) * r + (k == 0 ? sway : 0);
        final py = math.sin(a) * r;
        if (k == 0) {
          star.moveTo(px, py);
        } else {
          star.lineTo(px, py);
        }
      }
      star.close();
      canvas.drawPath(star, fillPaint);
    } else if (theme.motif == SparkMotifKind.youth && !isWarn && !isDecayed) {
      final wing = Path()
        ..moveTo(0, s * 0.72)
        ..cubicTo(-s * 1.15, s * 0.35, -s * 1.05, -s * 0.75, sway * 0.5, -s * 1.05)
        ..cubicTo(s * 1.05, -s * 0.75, s * 1.15, s * 0.35, 0, s * 0.72)
        ..close();
      canvas.drawPath(wing, fillPaint);
      final dotPaint = Paint()..color = c3.withValues(alpha: 0.78 * baseAlpha);
      canvas.save();
      canvas.translate(-s * 0.40, -s * 0.10);
      canvas.rotate(-0.45);
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: s * 0.44, height: s * 0.68),
        dotPaint,
      );
      canvas.restore();
      canvas.save();
      canvas.translate(s * 0.40, -s * 0.10);
      canvas.rotate(0.45);
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: s * 0.44, height: s * 0.68),
        dotPaint,
      );
      canvas.restore();
    } else {
      final hScale = 0.86 + effLv * 0.055;
      final flame = Path()
        ..moveTo(sway, -s * 1.08 * hScale)
        ..cubicTo(s * 0.62, -s * 0.42, s * 0.92, s * 0.18, s * 0.52, s * 0.68)
        ..quadraticBezierTo(0, s * 0.95, -s * 0.52, s * 0.68)
        ..cubicTo(-s * 0.92, s * 0.18, -s * 0.62, -s * 0.42, sway, -s * 1.08 * hScale)
        ..close();
      canvas.drawPath(flame, fillPaint);

      if (effLv >= 3 && !isPending) {
        final tonguePaint = Paint()
          ..color = c2.withValues(alpha: 0.80);
        final left = Path()
          ..moveTo(-s * 0.46, -s * 0.48)
          ..quadraticBezierTo(-s * 0.95, s * 0.12, -s * 0.42, s * 0.62)
          ..quadraticBezierTo(-s * 0.28, s * 0.15, -s * 0.46, -s * 0.48);
        final right = Path()
          ..moveTo(s * 0.46, -s * 0.44)
          ..quadraticBezierTo(s * 0.95, s * 0.15, s * 0.42, s * 0.62)
          ..quadraticBezierTo(s * 0.28, s * 0.15, s * 0.46, -s * 0.44);
        canvas.drawPath(left, tonguePaint);
        canvas.drawPath(right, tonguePaint);
      }
    }

    // 4. Inner Luminous Core (Lv.2+)
    if (effLv >= 2 && !isPending) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(0, s * 0.16), width: s * 0.68, height: s * 0.98),
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(0, s * 0.18),
            math.max(2.0, s * 0.50),
            [Colors.white, c3.withValues(alpha: 0.85), Colors.transparent],
            const [0.0, 0.55, 1.0],
          ),
      );
    }

    // 5. Mythic Crown (Lv.6)
    if (effLv >= 6 && !isWarn && !isDecayed && !isPending) {
      canvas.save();
      canvas.translate(sway * 0.6, -s * 1.24);
      final crown = Path()
        ..moveTo(-s * 0.38, s * 0.18)
        ..lineTo(-s * 0.44, -s * 0.16)
        ..lineTo(-s * 0.16, s * 0.02)
        ..lineTo(0, -s * 0.26)
        ..lineTo(s * 0.16, s * 0.02)
        ..lineTo(s * 0.44, -s * 0.16)
        ..lineTo(s * 0.38, s * 0.18)
        ..close();
      canvas.drawPath(crown, Paint()..color = const Color(0xFFFDE047));
      canvas.drawPath(
        crown,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(0.8, s * 0.05)
          ..color = Colors.white,
      );
      canvas.restore();
    }
    canvas.restore();

    // 6. Floating Micro-Particles (Lv.3+)
    if (effLv >= 3 && !isPending) {
      final count = effLv >= 5 ? 6 : 4;
      for (int i = 0; i < count; i++) {
        final cyc = (t * 0.55 + i / count) % 1.0;
        final px = cx + math.sin(i * 2.4 + t * 2.8) * s * 0.82;
        final py = cy + s * 0.5 - cyc * s * 1.9;
        final op = math.sin(cyc * math.pi).clamp(0.0, 1.0) * 0.90;
        final pr = math.max(0.9, s * 0.095 * (1 - cyc * 0.4));
        canvas.drawCircle(
          Offset(px, py),
          pr,
          Paint()..color = (i.isEven ? c3 : Colors.white).withValues(alpha: op),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SparkEmblemPainter old) =>
      old.timeSec != timeSec ||
      old.level != level ||
      old.state != state ||
      old.theme.motif != theme.motif ||
      old.theme.primary != theme.primary;
}

/// Compact badge rendered next to a friend's nickname in the Chat List.
class SparkMiniBadge extends StatelessWidget {
  const SparkMiniBadge({
    super.key,
    required this.spark,
    this.skinOverride,
    this.animateInTests = false,
  });

  final FriendSpark spark;
  final ShopSkin? skinOverride;
  final bool animateInTests;

  @override
  Widget build(BuildContext context) {
    if (!spark.isVisibleInList) return const SizedBox.shrink();
    final skin = skinOverride ?? ShopSkin.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final theme = SparkVisualTheme.fromSkin(skin, dark: dark);

    final Color fg;
    final Color bg;
    final String label;
    if (spark.isWarn) {
      fg = const Color(0xFF0284C7);
      bg = const Color(0xFF38BDF8).withValues(alpha: dark ? 0.24 : 0.16);
      label = spark.level > 0 ? 'Lv.${spark.level}' : '';
    } else if (spark.isDecayed) {
      fg = const Color(0xFFE11D48);
      bg = const Color(0xFFF43F5E).withValues(alpha: dark ? 0.26 : 0.16);
      label = spark.level > 0 ? 'Lv.${spark.level}' : '';
    } else if (spark.level == 0 && spark.isPending) {
      fg = dark ? theme.highlight : theme.primary;
      bg = theme.primary.withValues(alpha: dark ? 0.20 : 0.12);
      label = '';
    } else {
      fg = dark ? theme.highlight : theme.primary;
      bg = theme.primary.withValues(alpha: dark ? 0.24 : 0.14);
      label = 'Lv.${spark.level}';
    }

    return Container(
      padding: EdgeInsets.fromLTRB(
        4,
        1.5,
        label.isEmpty ? 4 : 6.5,
        1.5,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: fg.withValues(alpha: 0.36), width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SparkEmblem(
            level: spark.level,
            state: spark.state,
            size: 15,
            skinOverride: skin,
            animateInTests: animateInTests,
          ),
          if (label.isNotEmpty) ...[
            const SizedBox(width: 2.5),
            Text(
              label,
              style: TextStyle(
                color: fg,
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                height: 1.15,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Interactive pill placed inside the single-chat header next to distance info.
class SparkHeaderCapsule extends StatelessWidget {
  const SparkHeaderCapsule({
    super.key,
    required this.spark,
    required this.onTap,
    this.skinOverride,
    this.animateInTests = false,
  });

  final FriendSpark spark;
  final VoidCallback onTap;
  final ShopSkin? skinOverride;
  final bool animateInTests;

  @override
  Widget build(BuildContext context) {
    final skin = skinOverride ?? ShopSkin.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final theme = SparkVisualTheme.fromSkin(skin, dark: dark);

    final List<Color> gradColors;
    final String label;
    if (spark.isWarn) {
      gradColors = const [Color(0xFF0284C7), Color(0xFF475569)];
      label = '临断·${spark.days}天';
    } else if (spark.isDecayed) {
      gradColors = const [Color(0xFFE11D48), Color(0xFF881337)];
      label = '降Lv.${spark.level}';
    } else if (spark.level == 0) {
      gradColors = [
        theme.primary.withValues(alpha: 0.72),
        theme.secondary.withValues(alpha: 0.72),
      ];
      label = spark.isPending ? '等回复点亮' : '互聊点亮';
    } else {
      gradColors = [theme.primary, theme.secondary];
      label = 'Lv.${spark.level}·${spark.days}天';
    }

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(5, 2, 8.5, 2),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: gradColors),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.42),
            width: 0.85,
          ),
          boxShadow: [
            BoxShadow(
              color: gradColors.first.withValues(alpha: 0.30),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SparkEmblem(
              level: spark.level,
              state: spark.state,
              size: 16,
              skinOverride: skin,
              animateInTests: animateInTests,
            ),
            const SizedBox(width: 3),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                height: 1.15,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Interactive Glass Bottom Sheet showing spark level progress, suite motif,
/// asymmetric decay rules, and a quick "remind to renew spark" action.
Future<void> showSparkDetailSheet(
  BuildContext context, {
  required FriendSpark spark,
  required String peerName,
  VoidCallback? onSendReminder,
}) {
  return showAppSheet<void>(
    context: context,
    builder: (ctx) {
      final p = JadeGlassPalette.of(ctx);
      final skin = ShopSkin.of(ctx);
      final dark = p.isDark;
      final theme = SparkVisualTheme.fromSkin(skin, dark: dark);
      final isMax = spark.level >= sparkMaxLevel;
      final String todayText;
      if (spark.renewedToday) {
        todayText = '✅ 双方今日已完成互聊续火';
      } else if (spark.iSpokeToday && !spark.peerSpokeToday) {
        todayText = '⏳ 你已发言，等 $peerName 回复即刻续火';
      } else if (!spark.iSpokeToday && spark.peerSpokeToday) {
        todayText = '💬 $peerName 今天已发来消息，快回复点亮！';
      } else if (spark.isDecayed) {
        todayText = '🚨 已断聊 ${spark.missedDays} 天（Lv.${spark.decayedFrom}→Lv.${spark.level}），今天快续火止损！';
      } else if (spark.isWarn) {
        todayText = '⚠️ 20:00 临断预警！今天再不互聊明天降 ${spark.nextDrop} 级';
      } else {
        todayText = '💬 今天互发一条消息即可点亮/续火';
      }

      return AppSheet(
        title: Row(
          children: [
            Expanded(
              child: Text(
                '与 $peerName 的好友火花',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (skin.suite > 0) Charm(skin.suite, size: 16),
          ],
        ),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    theme.primary.withValues(alpha: dark ? 0.24 : 0.13),
                    theme.secondary.withValues(alpha: dark ? 0.14 : 0.10),
                  ],
                ),
                border: Border.all(
                  color: theme.primary.withValues(alpha: 0.34),
                ),
              ),
              child: Row(
                children: [
                  SparkEmblem(
                    level: spark.level,
                    state: spark.state,
                    size: 56,
                    skinOverride: skin,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          spark.level == 0
                              ? '尚未点亮火花'
                              : 'Lv.${spark.level} ${spark.levelTitle} · ${spark.days} 天',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: p.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '当前套装形态：${theme.title}',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: p.textSecondary,
                          ),
                        ),
                        if (spark.bestDays > 0) ...[
                          const SizedBox(height: 2),
                          Text(
                            '历史最高连续 ${spark.bestDays} 天 · 空间添柴 ${spark.stokeTotal} 次',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: p.textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  isMax
                      ? '已达最高 Lv.6 神话羁绊'
                      : '距离下一级 Lv.${spark.nextLevel} ${sparkLevelTitles[spark.nextLevel]}',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: p.textPrimary,
                  ),
                ),
                Text(
                  isMax
                      ? '${spark.days} 天 MAX'
                      : '${spark.days} / ${spark.nextLevelDays} 天',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: theme.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: spark.progressToNext,
                minHeight: 8,
                backgroundColor: p.glassCardBorder,
                valueColor: AlwaysStoppedAnimation<Color>(theme.primary),
              ),
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                color: p.glassCardBg,
                border: Border.all(color: p.glassCardBorder),
              ),
              child: Text(
                todayText,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: p.textPrimary,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                color: const Color(0xFFF43F5E).withValues(alpha: dark ? 0.18 : 0.08),
                border: Border.all(
                  color: const Color(0xFFF43F5E).withValues(alpha: 0.30),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '⚡ 升级与断火加速降级规则',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: dark ? const Color(0xFFFDA4AF) : const Color(0xFFBE123C),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '• 升级：互聊第 1 天即点亮 Lv.1，3/7/18/45/100 天依次升至 Lv.6。\n'
                    '• 特权：Lv.3 解锁连聊流光，Lv.4 解锁好友空间双人入场特效与添柴互动。\n'
                    '• 断火雪崩：断聊 1 天降 1 级，连断 2 天再降 2 级，连断 3 天直接熄灭！',
                    style: TextStyle(
                      fontSize: 11.8,
                      height: 1.5,
                      color: p.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            if (onSendReminder != null && !spark.renewedToday) ...[
              const SizedBox(height: 14),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [theme.primary, theme.secondary],
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    shadowColor: Colors.transparent,
                    minimumSize: const Size(double.infinity, 46),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: () {
                    Navigator.pop(ctx);
                    onSendReminder();
                  },
                  icon: const Icon(Icons.local_fire_department_rounded),
                  label: Text(
                    spark.level == 0 ? '发消息和 TA 点亮今日火花' : '提醒 $peerName 快来续火 🔥',
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    },
  );
}

/// Overlay that plays suite-themed particle celebrations for spark ignition,
/// daily renewal, level-up milestones, high-level dual space entrances, and
/// space stoking ("添柴充能").
class SparkCelebrationOverlay extends StatefulWidget {
  const SparkCelebrationOverlay({
    super.key,
    required this.event,
    required this.onCompleted,
    this.skinOverride,
    this.peerInitial = '友',
    this.myInitial = '我',
  });

  final SparkRealtimeEvent event;
  final VoidCallback onCompleted;
  final ShopSkin? skinOverride;
  final String peerInitial;
  final String myInitial;

  @override
  State<SparkCelebrationOverlay> createState() =>
      _SparkCelebrationOverlayState();
}

class _SparkCelebrationOverlayState extends State<SparkCelebrationOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  bool get _isBig =>
      widget.event.kind == 'levelUp' || widget.event.kind == 'dualEntrance';

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: _isBig ? 2600 : 1750),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          widget.onCompleted();
        }
      });
    if (_isBig) {
      HapticFeedback.heavyImpact();
    } else {
      HapticFeedback.mediumImpact();
    }
    _ctrl.forward();
  }

  @override
  void didUpdateWidget(covariant SparkCelebrationOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.event, widget.event)) {
      _ctrl.duration = Duration(milliseconds: _isBig ? 2600 : 1750);
      if (_isBig) {
        HapticFeedback.heavyImpact();
      } else {
        HapticFeedback.mediumImpact();
      }
      _ctrl.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final skin = widget.skinOverride ?? ShopSkin.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final theme = SparkVisualTheme.fromSkin(skin, dark: dark);

    return IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _ctrl,
          builder: (_, _) => CustomPaint(
            key: ValueKey('spark_celebration_${widget.event.kind}'),
            size: Size.infinite,
            painter: _SparkCelebrationPainter(
              progress: _ctrl.value,
              event: widget.event,
              theme: theme,
              peerInitial: widget.peerInitial,
              myInitial: widget.myInitial,
            ),
          ),
        ),
      ),
    );
  }
}

class _SparkCelebrationPainter extends CustomPainter {
  const _SparkCelebrationPainter({
    required this.progress,
    required this.event,
    required this.theme,
    required this.peerInitial,
    required this.myInitial,
  });

  final double progress;
  final SparkRealtimeEvent event;
  final SparkVisualTheme theme;
  final String peerInitial;
  final String myInitial;

  double _rand(int i, int k) {
    final v = math.sin(i * 127.1 + k * 311.7) * 43758.5453;
    return v - v.floorToDouble();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress.clamp(0.0, 1.0);
    final fade = p < 0.12
        ? p / 0.12
        : p > 0.78
        ? ((1 - p) / 0.22).clamp(0.0, 1.0)
        : 1.0;
    if (fade <= 0.01) return;

    final w = size.width;
    final h = size.height;
    final isLevelUp = event.kind == 'levelUp';
    final isDualEntrance = event.kind == 'dualEntrance';
    final isStoke = event.kind == 'stoke';

    if (isLevelUp || isDualEntrance) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = const Color(0xFF060B18).withValues(alpha: 0.34 * fade),
      );
    }

    // Shockwave ring for levelUp / stoke
    if (isLevelUp || isStoke) {
      final center = Offset(w * 0.5, isLevelUp ? h * 0.42 : h * 0.24);
      final ringR = math.max(2.0, 18 + math.pow(p, 0.55).toDouble() * w * 0.62);
      canvas.drawCircle(
        center,
        ringR,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = isLevelUp ? 3.2 : 2.2
          ..color = theme.secondary.withValues(alpha: (1 - p) * 0.85),
      );
    }

    // Dual Companion Squadron / Twin Emblems flying across screen for high-level Space Entrance!
    if (isDualEntrance) {
      for (int k = 0; k < 2; k++) {
        final prog = ((p - k * 0.08) / 0.84).clamp(0.0, 1.0);
        if (prog <= 0 || prog >= 1) continue;
        final x = -40 + prog * (w + 80);
        final y = h * 0.38 + (k == 0 ? -34 : 34) - math.sin(prog * math.pi) * 86;
        final tail = Offset(x - 110, y + 22);
        final head = Offset(x, y);
        final col = k == 0 ? theme.primary : theme.secondary;
        canvas.drawLine(
          tail,
          head,
          Paint()
            ..shader = ui.Gradient.linear(tail, head, [
              col.withValues(alpha: 0),
              col.withValues(alpha: 0.92 * fade),
            ])
            ..strokeWidth = 6.0
            ..strokeCap = StrokeCap.round,
        );
        canvas.drawCircle(head, 16, Paint()..color = Colors.white.withValues(alpha: fade));
        canvas.drawCircle(head, 13, Paint()..color = col.withValues(alpha: fade));
        final tp = TextPainter(
          text: TextSpan(
            text: k == 0 ? peerInitial : myInitial,
            style: TextStyle(
              color: Colors.white.withValues(alpha: fade),
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(x - tp.width / 2, y - tp.height / 2));
      }
    }

    // Suite-themed celebratory particles
    final origin = Offset(
      w * 0.5,
      isLevelUp
          ? h * 0.42
          : isDualEntrance
          ? h * 0.38
          : h * 0.22,
    );
    final count = isLevelUp ? 48 : 30;
    final dt = p * (isLevelUp || isDualEntrance ? 2.6 : 1.75);
    for (int i = 0; i < count; i++) {
      final ang = (math.pi * 2 * i / count) + (_rand(i, 1) - 0.5) * 0.45;
      final spd = (isLevelUp ? 115.0 : 82.0) + _rand(i, 2) * 145.0;
      final px = origin.dx + math.cos(ang) * spd * dt;
      final py = origin.dy + math.sin(ang) * spd * dt - 42 * dt + 145 * dt * dt;
      final r = math.max(1.2, (3.2 + _rand(i, 3) * 4.2) * (1 - p * 0.45));
      final color = i % 3 == 0
          ? theme.primary
          : i % 3 == 1
          ? theme.secondary
          : theme.highlight;
      canvas.drawCircle(
        Offset(px, py),
        r,
        Paint()..color = color.withValues(alpha: fade * 0.92),
      );
    }

    // Floating Banner Card
    final title = switch (event.kind) {
      'ignited' => '🔥 好友火花已点亮 · Lv.1',
      'levelUp' => '🎉 火花升级至 Lv.${event.spark.level} ${event.spark.levelTitle}！',
      'dualEntrance' => '✨ ${theme.dualEntranceTitle}',
      'stoke' => '🔥 添柴充能成功！火花更旺啦',
      _ => '🔥 今日续火成功 · 连续 ${event.spark.days} 天',
    };
    final subtitle = switch (event.kind) {
      'levelUp' => '已解锁「${theme.title}」高阶形态 · 连续 ${event.spark.days} 天',
      'dualEntrance' => 'Lv.${event.spark.level} 双人羁绊专属空间入场（${event.spark.days} 天）',
      'ignited' => '持续互聊可不断升级，记得每天保持联系哦',
      _ => '',
    };

    final cy = isLevelUp
        ? h * 0.42
        : isDualEntrance
        ? h * 0.52
        : h * 0.22;
    final scale = p < 0.16
        ? 0.78 + (p / 0.16) * 0.26
        : 1.04 - math.min(0.04, (p - 0.16) * 0.2);

    canvas.save();
    canvas.translate(w * 0.5, cy);
    canvas.scale(scale, scale);

    final titleTp = TextPainter(
      text: TextSpan(
        text: title,
        style: TextStyle(
          color: Colors.white.withValues(alpha: fade),
          fontSize: 14.5,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: w - 64);

    TextPainter? subTp;
    if (subtitle.isNotEmpty) {
      subTp = TextPainter(
        text: TextSpan(
          text: subtitle,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.90 * fade),
            fontSize: 11.5,
            fontWeight: FontWeight.w500,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: w - 64);
    }

    final bw = math.max(titleTp.width, subTp?.width ?? 0) + 34;
    final bh = subTp == null ? 44.0 : 66.0;
    final rect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: bw, height: bh),
      const Radius.circular(20),
    );
    canvas.drawRRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(-bw / 2, 0),
          Offset(bw / 2, 0),
          [
            theme.primary.withValues(alpha: 0.94 * fade),
            theme.secondary.withValues(alpha: 0.94 * fade),
          ],
        ),
    );
    canvas.drawRRect(
      rect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..color = Colors.white.withValues(alpha: 0.62 * fade),
    );

    if (subTp == null) {
      titleTp.paint(canvas, Offset(-titleTp.width / 2, -titleTp.height / 2));
    } else {
      titleTp.paint(canvas, Offset(-titleTp.width / 2, -bh / 2 + 12));
      subTp.paint(canvas, Offset(-subTp.width / 2, -bh / 2 + 36));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SparkCelebrationPainter old) =>
      old.progress != progress;
}

/// Interactive Spark Bond Banner shown at the top of a friend's Space page.
class SparkSpaceBondBanner extends StatelessWidget {
  const SparkSpaceBondBanner({
    super.key,
    required this.spark,
    required this.onStoke,
    this.skinOverride,
    this.animateInTests = false,
  });

  final FriendSpark spark;
  final VoidCallback onStoke;
  final ShopSkin? skinOverride;
  final bool animateInTests;

  @override
  Widget build(BuildContext context) {
    if (!spark.unlocksSpaceBadge) return const SizedBox.shrink();
    final skin = skinOverride ?? ShopSkin.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final theme = SparkVisualTheme.fromSkin(skin, dark: dark);

    return GestureDetector(
      onTap: onStoke,
      child: Container(
        padding: const EdgeInsets.fromLTRB(7, 5, 12, 5),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              theme.primary.withValues(alpha: 0.90),
              theme.secondary.withValues(alpha: 0.90),
            ],
          ),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.48),
            width: 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: theme.primary.withValues(alpha: 0.34),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SparkEmblem(
              level: spark.level,
              state: spark.state,
              size: 20,
              skinOverride: skin,
              animateInTests: animateInTests,
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                spark.iStokedToday
                    ? '双人羁绊 Lv.${spark.level} · ${spark.days}天 · 今日已添柴'
                    : '双人羁绊 Lv.${spark.level} · ${spark.days}天 · 点我添柴🔥',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

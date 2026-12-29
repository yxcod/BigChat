import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

double _rand(int i, [int k = 1]) {
  final x = math.sin(i * 127.1 + k * 311.7) * 43758.5453;
  return x - x.floorToDouble();
}

void _drawStar4(Canvas canvas, Offset c, double r, Color color) {
  final n = r * 0.28;
  final path = Path()
    ..moveTo(c.dx, c.dy - r)
    ..lineTo(c.dx + n, c.dy - n)
    ..lineTo(c.dx + r, c.dy)
    ..lineTo(c.dx + n, c.dy + n)
    ..lineTo(c.dx, c.dy + r)
    ..lineTo(c.dx - n, c.dy + n)
    ..lineTo(c.dx - r, c.dy)
    ..lineTo(c.dx - n, c.dy - n)
    ..close();
  canvas.drawPath(path, Paint()..color = color);
}

void _drawCloudScroll(
  Canvas canvas,
  double x,
  double y,
  double s,
  double alpha,
  Color tint,
) {
  if (alpha <= 0.01) return;
  canvas.save();
  canvas.translate(x, y);
  canvas.scale(s, s);

  final halo = Paint()
    ..shader = ui.Gradient.radial(
      Offset.zero,
      56,
      [
        tint.withValues(alpha: 0.28 * alpha),
        const Color(0xFFFEF3C7).withValues(alpha: 0.12 * alpha),
        Colors.transparent,
      ],
      const [0.0, 0.6, 1.0],
    );
  canvas.drawCircle(Offset.zero, 56, halo);

  final body = Path()
    ..moveTo(-42, 10)
    ..cubicTo(-50, 10, -52, -4, -36, -6)
    ..cubicTo(-34, -20, -14, -22, -6, -10)
    ..cubicTo(2, -25, 26, -22, 29, -6)
    ..cubicTo(44, -8, 48, 8, 36, 10)
    ..close();
  canvas.drawPath(
    body,
    Paint()
      ..shader = ui.Gradient.linear(
        const Offset(-44, -18),
        const Offset(44, 16),
        [
          const Color(0xFFFFFBEB).withValues(alpha: 0.42 * alpha),
          tint.withValues(alpha: 0.42 * alpha),
          const Color(0xFFD97706).withValues(alpha: 0.14 * alpha),
        ],
        const [0.0, 0.5, 1.0],
      ),
  );

  final rim = Path()
    ..moveTo(-36, 7)
    ..cubicTo(-44, 7, -44, -3, -31, -4)
    ..cubicTo(-27, -16, -10, -16, -4, -6)
    ..cubicTo(5, -19, 23, -17, 25, -4)
    ..cubicTo(38, -4, 40, 7, 30, 7);
  final stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.4
    ..strokeCap = StrokeCap.round
    ..color = const Color(0xFFFEF08A).withValues(alpha: 0.72 * alpha);
  canvas.drawPath(rim, stroke);
  canvas.drawArc(
    Rect.fromCircle(center: const Offset(-29, 2), radius: 4.0),
    math.pi * 0.25,
    math.pi * 1.45,
    false,
    stroke,
  );
  canvas.drawArc(
    Rect.fromCircle(center: const Offset(21, 2), radius: 3.8),
    -math.pi * 0.65,
    math.pi * 1.5,
    false,
    stroke,
  );
  canvas.restore();
}

void _drawComicText(
  Canvas canvas,
  String text,
  Offset center, {
  required double fontSize,
  required Color fillColor,
  required Color strokeColor,
  double strokeWidth = 4.5,
  double alpha = 1.0,
}) {
  if (alpha <= 0.01) return;
  final strokePainter = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontSize: fontSize,
        fontWeight: FontWeight.w900,
        foreground: Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeJoin = StrokeJoin.round
          ..color = strokeColor.withValues(alpha: alpha),
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  final fillPainter = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontSize: fontSize,
        fontWeight: FontWeight.w900,
        color: fillColor.withValues(alpha: alpha),
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  final offset = Offset(
    center.dx - fillPainter.width / 2,
    center.dy - fillPainter.height / 2,
  );
  strokePainter.paint(canvas, offset);
  fillPainter.paint(canvas, offset);
}

// =============================================================================
// 1. 金龙腾云 (3D 鎏金东方神龙 + 56层实时游动变形 + 龙珠光环 + 祥云穿插)
// =============================================================================
class GoldenDragonPainter extends CustomPainter {
  const GoldenDragonPainter(this.progress, this.dragonImage);

  final double progress;
  final ui.Image? dragonImage;

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress.clamp(0.0, 1.0);
    final t = p * 3.4;
    final fadeIn = (p / 0.14).clamp(0.0, 1.0);
    final fadeOut = p > 0.78 ? ((1 - p) / 0.22).clamp(0.0, 1.0) : 1.0;
    final fade = fadeIn * fadeOut;
    if (fade <= 0.01) return;

    final w = size.width;
    final h = size.height;
    final glowPulse = 0.88 + 0.12 * math.sin(t * 5.2);

    // 1. Imperial warm golden radial mist
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(w * 0.50, h * 0.48),
          w * 0.72,
          [
            const Color(0xFFFDE047).withValues(alpha: 0.28 * fade * glowPulse),
            const Color(0xFFF59E0B).withValues(alpha: 0.14 * fade),
            const Color(0xFF10B981).withValues(alpha: 0.08 * fade),
            Colors.transparent,
          ],
          const [0.0, 0.45, 0.75, 1.0],
        ),
    );

    // 2. Arrival golden shockwave rings
    if (t < 1.15) {
      final sp = (t / 1.15).clamp(0.0, 1.0);
      final ease = 1 - math.pow(1 - sp, 2.6).toDouble();
      for (var k = 0; k < 2; k++) {
        final r = math.max(1.0, 18.0 + ease * (w * 0.48 + k * 42));
        canvas.drawCircle(
          Offset(w * 0.50, h * 0.48),
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = k == 0 ? 2.6 : 1.4
            ..color = (k == 0
                    ? const Color(0xFFFEF08A)
                    : const Color(0xFF34D399))
                .withValues(alpha: (1 - sp) * 0.68),
        );
      }
    }

    // 3. Background auspicious clouds
    _drawCloudScroll(canvas, w * 0.19 + t * 14, h * 0.72, 1.15, fade * 0.90, const Color(0xFF10B981));
    _drawCloudScroll(canvas, w * 0.85 - t * 12, h * 0.30, 1.12, fade * 0.88, const Color(0xFFF59E0B));
    _drawCloudScroll(canvas, w * 0.22 + t * 9, h * 0.20, 0.88, fade * 0.78, const Color(0xFF34D399));

    // 4. Sweeping golden energy ribbon coiling behind dragon
    final ribPath = Path();
    final rProg = (p * 1.55).clamp(0.0, 1.0);
    for (var i = 0; i <= 38; i++) {
      final f = i / 38.0;
      if (f > rProg) break;
      final rx = w * (0.14 + f * 0.74) + math.sin(f * 6.5 - t * 4.5) * 44;
      final ry = h * (0.86 - f * 0.72) + math.cos(f * 5.2 - t * 3.8) * 20;
      if (i == 0) {
        ribPath.moveTo(rx, ry);
      } else {
        ribPath.lineTo(rx, ry);
      }
    }
    canvas.drawPath(
      ribPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.4
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4)
        ..shader = ui.Gradient.linear(
          Offset(0, h * 0.85),
          Offset(w, h * 0.15),
          [
            const Color(0xFFEA580C).withValues(alpha: 0),
            const Color(0xFFF59E0B).withValues(alpha: 0.58 * fade),
            const Color(0xFFFEF08A).withValues(alpha: 0.76 * fade),
            const Color(0xFF34D399).withValues(alpha: 0),
          ],
          const [0.0, 0.35, 0.70, 1.0],
        ),
    );

    // 5. Living 3D Imperial Golden Dragon (56-slice real-time undulating wave!)
    final img = dragonImage;
    if (img != null) {
      final enterP = (p / 0.22).clamp(0.0, 1.0);
      final enterEase = 1 - math.pow(1 - enterP, 3).toDouble();
      final exitP = p > 0.76 ? ((p - 0.76) / 0.24).clamp(0.0, 1.0) : 0.0;
      final exitEase = exitP * exitP;

      final baseScale =
          (0.64 + enterEase * 0.36 + math.sin(t * 3.2) * 0.018) *
          (1 + exitEase * 0.08);
      final drawH = math.min(h * 0.82, w * 1.56) * baseScale;
      final drawW = drawH * (img.width / img.height);
      final cx = w * 0.51 + math.sin(t * 2.1) * 5;
      final cy =
          h * (0.50 + (1 - enterEase) * 0.30 - exitEase * 0.28) +
          math.cos(t * 2.6) * 6;
      final dx0 = cx - drawW * 0.5;
      final dy0 = cy - drawH * 0.5;

      const slices = 56;
      final srcH = img.height / slices;
      final dstH = drawH / slices;
      final imgPaint = Paint()
        ..filterQuality = FilterQuality.high
        ..color = Colors.white.withValues(alpha: fade);

      for (var s = 0; s < slices; s++) {
        final frac = s / slices;
        final amp =
            (1.6 + math.pow(frac, 1.35).toDouble() * 9.5) *
            (0.85 + 0.15 * math.sin(t * 4.0));
        final waveX = math.sin(frac * 6.8 - t * 5.2) * amp;
        final srcRect = Rect.fromLTWH(
          0,
          s * srcH,
          img.width.toDouble(),
          math.min(srcH + 1.0, img.height - s * srcH),
        );
        final dstRect = Rect.fromLTWH(
          dx0 + waveX,
          dy0 + s * dstH,
          drawW,
          dstH + 0.8,
        );
        canvas.drawImageRect(img, srcRect, dstRect, imgPaint);
      }

      // Pulsing emerald-gold energy rings centered over the Flaming Dragon Pearl
      final pearlX = dx0 + drawW * 0.805 + math.sin(0.15 * 6.8 - t * 5.2) * 2.5;
      final pearlY = dy0 + drawH * 0.165;
      canvas.save();
      canvas.translate(pearlX, pearlY);
      canvas.drawCircle(
        Offset.zero,
        38 * baseScale,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset.zero,
            38 * baseScale,
            [
              Colors.white.withValues(alpha: 0.45 * fade * glowPulse),
              const Color(0xFF34D399).withValues(alpha: 0.34 * fade * glowPulse),
              Colors.transparent,
            ],
            const [0.0, 0.4, 1.0],
          ),
      );
      canvas.rotate(t * 3.8);
      canvas.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: 22 * baseScale),
        0,
        math.pi * 1.15,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = const Color(0xFFFEF08A).withValues(alpha: 0.76 * fade),
      );
      canvas.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: 28 * baseScale),
        math.pi * 0.65,
        math.pi * 1.15,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = const Color(0xFF34D399).withValues(alpha: 0.78 * fade),
      );
      canvas.restore();
    }

    // 6. Foreground auspicious clouds veiling lower coils
    _drawCloudScroll(canvas, w * 0.22 + math.sin(t * 1.4) * 14, h * 0.76, 1.06, fade * 0.92, const Color(0xFFFBBF24));
    _drawCloudScroll(canvas, w * 0.82 - math.sin(t * 1.2) * 12, h * 0.66, 0.92, fade * 0.86, const Color(0xFF34D399));

    // 7. Rising golden embers & emerald 4-point stars
    for (var i = 0; i < 28; i++) {
      final fx = w * _rand(i, 1) + math.sin(t * 2.6 + i) * 18;
      final fy = h * (1.0 - ((_rand(i, 2) + p * 0.58) % 1.0));
      final r = 2.8 + _rand(i, 3) * 3.8;
      final c = i % 4 == 0
          ? const Color(0xFF34D399)
          : i % 3 == 0
          ? const Color(0xFFFB923C)
          : const Color(0xFFFEF08A);
      _drawStar4(canvas, Offset(fx, fy), r, c.withValues(alpha: 0.90 * fade));
    }
  }

  @override
  bool shouldRepaint(covariant GoldenDragonPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.dragonImage != dragonImage;
}

// =============================================================================
// 2. 暴富金币雨 (42枚立体旋转金币 + 真实落地弹跳 + 金辉星芒)
// =============================================================================
class GoldCoinsRainPainter extends CustomPainter {
  const GoldCoinsRainPainter(this.progress);

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress.clamp(0.0, 1.0);
    final t = p * 3.0;
    final fade = p > 0.82 ? ((1 - p) / 0.18).clamp(0.0, 1.0) : 1.0;
    final w = size.width;
    final h = size.height;

    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(w * 0.5, h * 0.88),
          w * 0.62,
          [const Color(0xFFFBBF24).withValues(alpha: 0.34 * fade), Colors.transparent],
        ),
    );

    for (var i = 0; i < 42; i++) {
      final delay = _rand(i, 1) * 0.9;
      final lt = t - delay;
      if (lt <= 0) continue;
      final x0 = 18 + _rand(i, 2) * (w - 36);
      final vx = (_rand(i, 3) - 0.5) * 32;
      final g = 760 + _rand(i, 4) * 320;
      var y = -24 + 0.5 * g * lt * lt;
      final floor = h - 72 - _rand(i, 5) * 52;
      if (y > floor) {
        final hitT = math.sqrt(2 * (floor + 24) / g);
        final bt = lt - hitT;
        final vBounce = g * hitT * 0.42;
        y = floor - math.max(0.0, vBounce * bt - 0.5 * g * bt * bt);
      }
      final x = x0 + vx * lt;
      final spin = math.cos(lt * (7 + _rand(i, 6) * 6) + i).abs().clamp(0.22, 1.0);
      final r = 10.5 + _rand(i, 7) * 5.5;

      canvas.save();
      canvas.translate(x, y);
      canvas.scale(spin, 1);
      canvas.drawCircle(
        Offset.zero,
        r,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(-r, -r),
            Offset(r, r),
            [
              const Color(0xFFFEF08A).withValues(alpha: fade),
              const Color(0xFFF59E0B).withValues(alpha: fade),
              const Color(0xFFD97706).withValues(alpha: fade),
            ],
            const [0.0, 0.5, 1.0],
          ),
      );
      canvas.drawCircle(
        Offset.zero,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = const Color(0xFFFFFBEB).withValues(alpha: fade),
      );
      canvas.drawRect(
        Rect.fromCenter(center: Offset.zero, width: r * 0.62, height: r * 0.62),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = const Color(0xFFFFFBEB).withValues(alpha: 0.85 * fade),
      );
      canvas.restore();
    }

    for (var i = 0; i < 18; i++) {
      final sx = w * _rand(i, 8);
      final sy = h * (0.18 + _rand(i, 9) * 0.68);
      final sr = 3.5 + 2.8 * math.sin(t * 5 + i).abs();
      _drawStar4(canvas, Offset(sx, sy), sr, const Color(0xFFFEF08A).withValues(alpha: 0.9 * fade));
    }
  }

  @override
  bool shouldRepaint(covariant GoldCoinsRainPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

// =============================================================================
// 3. 蝶梦花舞 (幻彩星纱丝带 + 18只双螺旋振翅琉璃彩蝶 + 虹彩泡泡)
// =============================================================================
class ButterflyDancePainter extends CustomPainter {
  const ButterflyDancePainter(this.progress);

  final double progress;

  void _drawButterfly(
    Canvas canvas,
    double x,
    double y,
    double r,
    double rot,
    double flap,
    Color fill,
    Color rim,
  ) {
    canvas.save();
    canvas.translate(x, y);
    canvas.rotate(rot);
    canvas.scale(flap, 1);
    final fp = Paint()..color = fill;
    final sp = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9
      ..color = rim;
    for (final s in const [-1.0, 1.0]) {
      final upper = Path()
        ..moveTo(0, 0)
        ..cubicTo(s * r * 0.45, -r * 1.15, s * r * 1.35, -r * 0.65, s * r * 0.95, 0)
        ..cubicTo(s * r * 0.6, r * 0.22, s * r * 0.2, r * 0.12, 0, 0)
        ..close();
      canvas.drawPath(upper, fp);
      canvas.drawPath(upper, sp);
      final lower = Path()
        ..moveTo(0, 0)
        ..cubicTo(s * r * 0.78, r * 0.18, s * r * 0.68, r * 0.95, s * r * 0.18, r * 0.65)
        ..close();
      canvas.drawPath(lower, fp);
      canvas.drawPath(lower, sp);
    }
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress.clamp(0.0, 1.0);
    final t = p * 3.1;
    final fade = p < 0.12
        ? p / 0.12
        : p > 0.78
        ? ((1 - p) / 0.22).clamp(0.0, 1.0)
        : 1.0;
    final w = size.width;
    final h = size.height;

    final rib = Path();
    final prog = (p * 1.45).clamp(0.0, 1.0);
    for (var i = 0; i <= 36; i++) {
      final f = i / 36.0;
      if (f > prog) break;
      final x = w * f;
      final y = h * (0.72 - f * 0.44) + math.sin(f * 6.5 + t * 3.8) * 34;
      if (i == 0) {
        rib.moveTo(x, y);
      } else {
        rib.lineTo(x, y);
      }
    }
    canvas.drawPath(
      rib,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.5
        ..strokeCap = StrokeCap.round
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(w, h * 0.6),
          [
            const Color(0xFF7DD3FC).withValues(alpha: 0.74 * fade),
            const Color(0xFFC084FC).withValues(alpha: 0.80 * fade),
            const Color(0xFFF472B6).withValues(alpha: 0.74 * fade),
          ],
          const [0.0, 0.5, 1.0],
        ),
    );

    const colors = [Color(0xFF7DD3FC), Color(0xFFC084FC), Color(0xFFF472B6)];
    for (var i = 0; i < 18; i++) {
      final delay = _rand(i, 1) * 0.45;
      final lp = ((t - delay) / 2.6).clamp(0.0, 1.0);
      if (lp <= 0) continue;
      final ease = 1 - math.pow(1 - lp, 2.2).toDouble();
      final ang = i * 0.68 + lp * 2.4;
      final rad = 20 + ease * (w * 0.30 + _rand(i, 2) * w * 0.34);
      final x = w * 0.5 + math.cos(ang) * rad;
      final y = h * (0.56 - ease * 0.34) + math.sin(ang) * rad * 0.62;
      final flap = 0.44 + 0.56 * math.cos(t * 20 + i * 1.3).abs();
      final op = math.sin(lp * math.pi) * fade;
      _drawButterfly(
        canvas,
        x,
        y,
        9.5 + _rand(i, 3) * 6.0,
        math.cos(ang) * 0.32,
        flap,
        colors[i % 3].withValues(alpha: 0.92 * op),
        const Color(0xFFFFFBEB).withValues(alpha: op),
      );
    }

    for (var i = 0; i < 16; i++) {
      final bx = w * _rand(i, 4) + math.sin(t * 2 + i) * 14;
      final by = h * (0.95 - ((p + _rand(i, 5) * 0.4) % 1.0) * 0.9);
      final br = 4.5 + _rand(i, 6) * 7.5;
      canvas.drawCircle(
        Offset(bx, by),
        br,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = (i.isOdd ? const Color(0xFFE0F2FE) : const Color(0xFFFDE68A))
              .withValues(alpha: 0.74 * fade),
      );
      canvas.drawCircle(
        Offset(bx - br * 0.3, by - br * 0.3),
        br * 0.22,
        Paint()..color = Colors.white.withValues(alpha: 0.85 * fade),
      );
    }
  }

  @override
  bool shouldRepaint(covariant ButterflyDancePainter oldDelegate) =>
      oldDelegate.progress != progress;
}

// =============================================================================
// 4. 雷霆一击 · 碎屏炸场 (乌云聚能 + 多分支分形雷电 + 真实钢化玻璃碎屏 + 飞溅玻璃碎片 + 量子修复)
// =============================================================================
class ThunderShatterPainter extends CustomPainter {
  const ThunderShatterPainter(this.progress);

  final double progress;

  static const _rings = <double>[26, 62, 114, 182];

  List<Offset> _buildBolt(
    Offset a,
    Offset b,
    int seed,
    double jitter,
    int steps,
  ) {
    final pts = <Offset>[a];
    final dx = b.dx - a.dx;
    final dy = b.dy - a.dy;
    final len = math.sqrt(dx * dx + dy * dy);
    final nx = len > 0 ? -dy / len : 0.0;
    final ny = len > 0 ? dx / len : 1.0;
    for (var i = 1; i < steps; i++) {
      final f = i / steps;
      final env = math.sin(f * math.pi);
      final off = (_rand(i, seed) - 0.5) * jitter * (0.45 + 0.85 * env);
      pts.add(Offset(a.dx + dx * f + nx * off, a.dy + dy * f + ny * off));
    }
    pts.add(b);
    return pts;
  }

  void _strokePoly(
    Canvas canvas,
    List<Offset> pts,
    double width,
    Color color,
    double alpha, {
    double blur = 0,
  }) {
    if (alpha <= 0.01 || pts.length < 2) return;
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length; i++) {
      path.lineTo(pts[i].dx, pts[i].dy);
    }
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color.withValues(alpha: alpha.clamp(0.0, 1.0));
    if (blur > 0) paint.maskFilter = MaskFilter.blur(BlurStyle.normal, blur);
    canvas.drawPath(path, paint);
  }

  void _drawFractalBolt(
    Canvas canvas,
    Offset start,
    Offset end,
    int seed,
    double scale,
    double alpha,
    int forks,
  ) {
    final main = _buildBolt(start, end, seed, 58 * scale, 11);
    _strokePoly(canvas, main, 12.5 * scale, const Color(0xFF6366F1), alpha * 0.36, blur: 8);
    _strokePoly(canvas, main, 6.4 * scale, const Color(0xFF38E8FF), alpha * 0.74, blur: 5);
    _strokePoly(canvas, main, 2.6 * scale, Colors.white, alpha * 0.98, blur: 1.5);

    for (var f = 0; f < forks; f++) {
      final idx = 2 + (_rand(f, seed + 13) * (main.length - 4)).floor();
      final o = main[idx];
      final dir = (f.isEven ? 1 : -1) * (0.45 + _rand(f, seed + 17) * 0.65);
      final fLen = (54 + _rand(f, seed + 23) * 84) * scale;
      final endFork = Offset(
        o.dx + math.sin(dir) * fLen,
        o.dy + math.cos(dir * 0.55) * fLen * 0.95,
      );
      final sub = _buildBolt(o, endFork, seed + f * 7 + 31, 26 * scale, 5);
      _strokePoly(canvas, sub, 4.2 * scale, const Color(0xFF818CF8), alpha * 0.46, blur: 4);
      _strokePoly(canvas, sub, 1.6 * scale, const Color(0xFFE0F2FE), alpha * 0.90, blur: 1);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    const dur = 3.1;
    final p = progress.clamp(0.0, 1.0);
    final t = p * dur;
    const hitT = 0.22;
    final healProg = t > dur - 0.58 ? ((t - (dur - 0.58)) / 0.58).clamp(0.0, 1.0) : 0.0;
    final w = size.width;
    final h = size.height;
    final impact = Offset(w * 0.50, h * 0.45);

    // 1. Storm vignette
    final dim = p < 0.08 ? p / 0.08 : (1 - healProg);
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF040A1C).withValues(alpha: 0.44 * dim),
    );

    // 2. Blinding impact flashes
    final flash1 = (1 - (t - hitT).abs() / 0.13).clamp(0.0, 1.0);
    final flash2 = (1 - (t - 0.56).abs() / 0.11).clamp(0.0, 1.0) * 0.68;
    final flash = math.max(flash1, flash2);
    if (flash > 0.01) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = const Color(0xFFE0F2FE).withValues(alpha: 0.36 * flash),
      );
    }

    // 3. Roiling thunderclouds at top
    final cloudSpecs = [
      (0.14, 0.05, 0.32, 0.08),
      (0.50, 0.03, 0.38, 0.09),
      (0.86, 0.05, 0.32, 0.08),
      (0.32, 0.09, 0.26, 0.06),
      (0.68, 0.09, 0.28, 0.06),
    ];
    for (var i = 0; i < cloudSpecs.length; i++) {
      final c = cloudSpecs[i];
      final cx = w * c.$1 + math.sin(t * 1.4 + i) * 10;
      final cy = h * c.$2;
      final rx = w * c.$3;
      final ry = h * c.$4;
      final lit = flash * (0.45 + 0.55 * _rand(i, (t * 18).floor()));
      canvas.drawOval(
        Rect.fromCenter(center: Offset(cx, cy), width: rx * 2, height: ry * 2),
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(cx, cy),
            rx,
            [
              (lit > 0.35 ? const Color(0xFF38E8FF) : const Color(0xFF312E81))
                  .withValues(alpha: (0.42 + lit * 0.42) * dim),
              const Color(0xFF1E1B4B).withValues(alpha: 0.62 * dim),
              Colors.transparent,
            ],
            const [0.0, 0.55, 1.0],
          ),
      );
    }

    // 4. Pre-strike electromagnetic reticle
    if (t < hitT + 0.06) {
      final cp = (t / hitT).clamp(0.0, 1.0);
      final r = math.max(2.0, 52 * (1 - cp * 0.72));
      canvas.save();
      canvas.translate(impact.dx, impact.dy);
      canvas.rotate(t * 9);
      canvas.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: r),
        0,
        math.pi * 1.4,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0
          ..color = const Color(0xFF38E8FF).withValues(alpha: 0.85 * cp),
      );
      canvas.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: r * 0.62),
        math.pi * 0.5,
        math.pi * 1.35,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8
          ..color = const Color(0xFFA78BFA).withValues(alpha: 0.75 * cp),
      );
      canvas.restore();
    }

    // Build deterministic 14-ray spiderweb fracture geometry scaled to screen
    final maxReachBase = math.max(w, h) * 0.72;
    final rayAngles = <double>[];
    final rayPoints = <List<(Offset, double)>>[];
    for (var i = 0; i < 14; i++) {
      final baseAng = (i / 14.0) * math.pi * 2 + (_rand(i, 41) - 0.5) * 0.24;
      rayAngles.add(baseAng);
      final maxLen = maxReachBase * (0.55 + _rand(i, 42) * 0.55);
      final pts = <(Offset, double)>[(impact, 0.0)];
      var curAng = baseAng;
      for (var s = 1; s <= 6; s++) {
        final dist = (s / 6.0) * maxLen;
        curAng += (_rand(i * 11 + s, 43) - 0.5) * 0.26;
        pts.add((
          Offset(impact.dx + math.cos(curAng) * dist, impact.dy + math.sin(curAng) * dist),
          dist,
        ));
      }
      rayPoints.add(pts);
    }

    // 5. SHATTERED GLASS SCREEN + FLYING 3D SHARDS
    final dt = t - hitT;
    final glassAlpha = (1 - healProg).clamp(0.0, 1.0);
    if (dt > 0 && glassAlpha > 0.01) {
      final spread = (dt / 0.17).clamp(0.0, 1.0);
      final spreadEase = 1 - math.pow(1 - spread, 2.2).toDouble();
      final maxReach = maxReachBase * spreadEase;

      // Prismatic specular broken glass facets around crater
      if (spreadEase > 0.25) {
        for (var i = 0; i < 14; i += 2) {
          final a1 = rayAngles[i];
          final a2 = rayAngles[(i + 1) % 14];
          final rIdx = i % 3;
          final r1 = _rings[rIdx] * spreadEase;
          final r2 = _rings[math.min(3, rIdx + 1)] * spreadEase;
          final p1 = Offset(impact.dx + math.cos(a1) * r1, impact.dy + math.sin(a1) * r1);
          final p2 = Offset(impact.dx + math.cos(a1) * r2, impact.dy + math.sin(a1) * r2);
          final p3 = Offset(impact.dx + math.cos(a2) * r2, impact.dy + math.sin(a2) * r2);
          final p4 = Offset(impact.dx + math.cos(a2) * r1, impact.dy + math.sin(a2) * r1);
          final shimmer = 0.08 + 0.12 * math.sin(t * 3.8 + i * 1.4).abs();
          final facet = Path()
            ..moveTo(p1.dx, p1.dy)
            ..lineTo(p2.dx, p2.dy)
            ..lineTo(p3.dx, p3.dy)
            ..lineTo(p4.dx, p4.dy)
            ..close();
          canvas.drawPath(
            facet,
            Paint()
              ..shader = ui.Gradient.linear(
                p1,
                p3,
                [
                  Colors.white.withValues(alpha: shimmer * 1.5 * glassAlpha),
                  (i % 4 == 0 ? const Color(0xFF38E8FF) : const Color(0xFFC4B5FD))
                      .withValues(alpha: shimmer * glassAlpha),
                  Colors.transparent,
                ],
                const [0.0, 0.5, 1.0],
              ),
          );
        }
      }

      Path buildCrackPath(double ox, double oy, double reach) {
        final path = Path();
        for (var i = 0; i < 14; i++) {
          final pts = rayPoints[i];
          var prev = pts.first;
          path.moveTo(prev.$1.dx + ox, prev.$1.dy + oy);
          for (var s = 1; s < pts.length; s++) {
            final cur = pts[s];
            if (cur.$2 <= reach) {
              path.lineTo(cur.$1.dx + ox, cur.$1.dy + oy);
              prev = cur;
            } else {
              final segF = ((reach - prev.$2) / math.max(1.0, cur.$2 - prev.$2)).clamp(0.0, 1.0);
              path.lineTo(
                prev.$1.dx + (cur.$1.dx - prev.$1.dx) * segF + ox,
                prev.$1.dy + (cur.$1.dy - prev.$1.dy) * segF + oy,
              );
              break;
            }
          }
          // Side fork crack
          if (i.isEven || _rand(i, 44) > 0.45) {
            final bIdx = 2 + (i % 2);
            final origin = pts[bIdx];
            if (reach > origin.$2 + 10) {
              final fAng = rayAngles[i] + (i.isEven ? 1 : -1) * (0.42 + _rand(i, 45) * 0.38);
              final fLen = 48 + _rand(i, 46) * 86;
              path.moveTo(origin.$1.dx + ox, origin.$1.dy + oy);
              path.lineTo(
                origin.$1.dx + math.cos(fAng + 0.14) * fLen * 0.52 + ox,
                origin.$1.dy + math.sin(fAng + 0.14) * fLen * 0.52 + oy,
              );
              path.lineTo(
                origin.$1.dx + math.cos(fAng) * fLen + ox,
                origin.$1.dy + math.sin(fAng) * fLen + oy,
              );
            }
          }
        }
        // Concentric spiderweb rings
        for (var rIdx = 0; rIdx < _rings.length; rIdx++) {
          final ringR = _rings[rIdx];
          if (reach < ringR * 1.05) continue;
          for (var i = 0; i < 14; i++) {
            if (rIdx >= 2 && _rand(i, rIdx + 71) > 0.72) continue;
            final a1 = rayAngles[i] + (_rand(i, rIdx + 51) - 0.5) * 0.08;
            final a2 = rayAngles[(i + 1) % 14] + (_rand(i + 1, rIdx + 51) - 0.5) * 0.08;
            final rad1 = ringR * (0.86 + _rand(i, rIdx + 61) * 0.28);
            final rad2 = ringR * (0.86 + _rand(i + 1, rIdx + 61) * 0.28);
            path.moveTo(impact.dx + math.cos(a1) * rad1 + ox, impact.dy + math.sin(a1) * rad1 + oy);
            path.lineTo(impact.dx + math.cos(a2) * rad2 + ox, impact.dy + math.sin(a2) * rad2 + oy);
          }
        }
        return path;
      }

      // Pass 1: Dark glass refraction shadow
      canvas.drawPath(
        buildCrackPath(1.4, 1.6, maxReach),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = const Color(0xFF020617).withValues(alpha: 0.76 * glassAlpha),
      );
      // Pass 2: Electric cyan glow bleeding inside cracks
      final electricPulse =
          (1 - dt / 1.45).clamp(0.0, 1.0) * 0.85 + 0.25 * math.sin(t * 22).abs();
      canvas.drawPath(
        buildCrackPath(0, 0, maxReach * 0.84),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.3
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4)
          ..color = const Color(0xFF38E8FF)
              .withValues(alpha: math.min(0.88, electricPulse) * glassAlpha),
      );
      // Pass 3: Razor-sharp white fractured glass rim
      canvas.drawPath(
        buildCrackPath(0, 0, maxReach),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = const Color(0xFFF5FCFF).withValues(alpha: 0.95 * glassAlpha),
      );
      // Pass 4: Crushed impact crater core
      canvas.drawCircle(
        impact,
        28,
        Paint()
          ..shader = ui.Gradient.radial(
            impact,
            28,
            [
              Colors.white.withValues(alpha: 0.92 * glassAlpha),
              const Color(0xFF38E8FF).withValues(alpha: 0.52 * glassAlpha),
              const Color(0xFF0F172A).withValues(alpha: 0.32 * glassAlpha),
              Colors.transparent,
            ],
            const [0.0, 0.32, 0.68, 1.0],
          ),
      );

      // 22 Detached 3D-tumbling glass shards bursting & falling!
      for (var i = 0; i < 22; i++) {
        final ang = _rand(i, 81) * math.pi * 2;
        final speed = 64 + _rand(i, 82) * 165;
        final vx = math.cos(ang) * speed;
        final vy = math.sin(ang) * speed - 52;
        final grav = 460 + _rand(i, 83) * 180;
        final sx = impact.dx + vx * dt;
        final sy = impact.dy + vy * dt + 0.5 * grav * dt * dt;
        if (sy > h + 30 || sx < -30 || sx > w + 30) continue;
        final shardA = ((2.25 - dt) / 0.55).clamp(0.0, 1.0) * glassAlpha;
        if (shardA <= 0.01) continue;

        final sz = 6.0 + _rand(i, 84) * 10.5;
        final rot = _rand(i, 85) * 6.28 +
            dt * (_rand(i, 86) > 0.5 ? 1 : -1) * (4.5 + _rand(i, 87) * 6.5);
        final tumble = 0.28 + 0.72 * math.cos(dt * (6 + _rand(i, 88) * 6) + i).abs();

        canvas.save();
        canvas.translate(sx, sy);
        canvas.rotate(rot);
        canvas.scale(tumble, 1);
        final shard = Path()
          ..moveTo(0, -sz)
          ..lineTo(sz * 0.78, -sz * 0.12)
          ..lineTo(sz * 0.22, sz * 0.88)
          ..lineTo(-sz * 0.66, sz * 0.25)
          ..close();
        final glint = 0.45 + 0.55 * math.sin(dt * 12 + i * 2.1).abs();
        canvas.drawPath(
          shard,
          Paint()
            ..color = (i % 3 == 0 ? const Color(0xFFE0F2FE) : const Color(0xFFC4B5FD))
                .withValues(alpha: (0.44 + 0.34 * glint) * shardA),
        );
        canvas.drawPath(
          shard,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.15
            ..color = Colors.white.withValues(alpha: 0.94 * shardA),
        );
        canvas.restore();
      }
    }

    // 6. Multi-forked Fractal Lightning Bolts slamming from clouds into crater
    if (t >= hitT - 0.04 && t < 1.38) {
      final boltDecay = t < 0.72 ? 1.0 : ((1.38 - t) / 0.66).clamp(0.0, 1.0);
      final flicker = 0.62 + 0.38 * math.sin(t * 52).abs();
      final boltA = boltDecay * flicker;
      final seed = (t * 16).floor() + 1;
      _drawFractalBolt(canvas, Offset(w * 0.48, 8), impact, seed, 1.08, boltA, 5);
      if (t < 0.96) {
        _drawFractalBolt(
          canvas,
          Offset(w * 0.16, 12),
          Offset(impact.dx - 8, impact.dy - 6),
          seed + 29,
          0.62,
          boltA * 0.82,
          2,
        );
        _drawFractalBolt(
          canvas,
          Offset(w * 0.84, 10),
          Offset(impact.dx + 10, impact.dy - 4),
          seed + 53,
          0.60,
          boltA * 0.78,
          2,
        );
      }
    }

    // 7. Residual crackling electric arcs running down cracks
    if (t > hitT + 0.12 && healProg < 0.85) {
      final arcA =
          (1 - (t - hitT) / 2.2).clamp(0.0, 1.0) *
          (0.55 + 0.45 * math.sin(t * 36)) *
          (1 - healProg);
      final arcSeed = (t * 12).floor();
      for (var k = 0; k < 4; k++) {
        final ray = rayPoints[(arcSeed * 3 + k * 4) % 14];
        final pEnd = ray[math.min(4, ray.length - 1)].$1;
        final arcPts = _buildBolt(impact, pEnd, arcSeed + k * 17, 14, 5);
        _strokePoly(canvas, arcPts, 3.2, const Color(0xFF38E8FF), arcA * 0.55, blur: 4);
        _strokePoly(canvas, arcPts, 1.2, Colors.white, arcA * 0.92, blur: 1);
      }
    }

    // 8. Triple Expanding EMP Shockwaves + 40 Sparks
    if (t > hitT) {
      final sp = ((t - hitT) / 1.25).clamp(0.0, 1.0);
      final ease = 1 - math.pow(1 - sp, 2.5).toDouble();
      for (var k = 0; k < 3; k++) {
        final r = math.max(1.0, 14.0 + ease * (w * 0.48 + k * 48));
        canvas.drawCircle(
          impact,
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = k == 0 ? 3.2 : (k == 1 ? 2.0 : 1.3)
            ..color = (k == 0
                    ? Colors.white
                    : k == 1
                    ? const Color(0xFF38E8FF)
                    : const Color(0xFF818CF8))
                .withValues(alpha: (1 - sp) * (k == 0 ? 0.90 : 0.72)),
        );
      }
      for (var i = 0; i < 40; i++) {
        final ang = _rand(i, 1) * math.pi * 2;
        final dist = 10 + ease * (72 + _rand(i, 2) * w * 0.48);
        final sx = impact.dx + math.cos(ang) * dist;
        final sy = impact.dy + math.sin(ang) * dist + sp * sp * 36;
        final len = 8 + _rand(i, 3) * 10;
        canvas.drawLine(
          Offset(sx, sy),
          Offset(sx - math.cos(ang) * len, sy - math.sin(ang) * len),
          Paint()
            ..strokeWidth = 1.6
            ..strokeCap = StrokeCap.round
            ..color = (i % 3 == 0
                    ? Colors.white
                    : i.isOdd
                    ? const Color(0xFF38E8FF)
                    : const Color(0xFFC4B5FD))
                .withValues(alpha: (1 - sp) * 0.95),
        );
      }
    }

    // 9. Quantum Repair Scanline healing the shattered screen!
    if (healProg > 0.01 && healProg < 0.99) {
      final sy = h * healProg;
      canvas.drawRect(
        Rect.fromLTWH(0, sy - 28, w, 42),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, sy - 28),
            Offset(0, sy + 14),
            [
              Colors.transparent,
              const Color(0xFF38E8FF).withValues(alpha: 0.48 * (1 - healProg * 0.5)),
              Colors.transparent,
            ],
            const [0.0, 0.65, 1.0],
          ),
      );
      canvas.drawRect(
        Rect.fromLTWH(0, sy - 1, w, 2),
        Paint()..color = Colors.white.withValues(alpha: 0.85 * (1 - healProg * 0.5)),
      );
    }
  }

  @override
  bool shouldRepaint(covariant ThunderShatterPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

// =============================================================================
// 5. 极光初雪 (极夜流动极光幕布 + 36枚旋转六角雪晶 + 霜雾)
// =============================================================================
class AuroraSnowPainter extends CustomPainter {
  const AuroraSnowPainter(this.progress);

  final double progress;

  void _drawSnowflake(Canvas canvas, Offset c, double r, double rot, Color col) {
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(rot);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round
      ..color = col;
    for (var i = 0; i < 6; i++) {
      canvas.rotate(math.pi / 3);
      canvas.drawLine(Offset.zero, Offset(0, -r), p);
      canvas.drawLine(Offset(0, -r * 0.55), Offset(-r * 0.26, -r * 0.78), p);
      canvas.drawLine(Offset(0, -r * 0.55), Offset(r * 0.26, -r * 0.78), p);
    }
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress.clamp(0.0, 1.0);
    final t = p * 3.2;
    final fade = p < 0.15
        ? p / 0.15
        : p > 0.80
        ? ((1 - p) / 0.20).clamp(0.0, 1.0)
        : 1.0;
    final w = size.width;
    final h = size.height;

    const bands = [
      (Color(0xFF34D399), 0.16, 26.0, 0.0),
      (Color(0xFF38BDF8), 0.24, 30.0, 1.8),
      (Color(0xFFA78BFA), 0.30, 22.0, 3.4),
    ];
    for (final b in bands) {
      final path = Path()..moveTo(0, 0);
      for (double x = 0; x <= w + 14; x += 14) {
        final y = h * b.$2 +
            math.sin(x * 0.02 + t * 1.9 + b.$4) * b.$3 +
            math.cos(x * 0.01 - t) * 10;
        path.lineTo(x, y);
      }
      path
        ..lineTo(w, h * (b.$2 + 0.28))
        ..lineTo(0, h * (b.$2 + 0.28))
        ..close();
      canvas.drawPath(
        path,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset.zero,
            Offset(0, h * (b.$2 + 0.26)),
            [
              Colors.transparent,
              b.$1.withValues(alpha: 0.30 * fade),
              Colors.transparent,
            ],
            const [0.0, 0.45, 1.0],
          ),
      );
    }

    for (var i = 0; i < 36; i++) {
      final cyc = (p * (0.65 + _rand(i, 1) * 0.55) + _rand(i, 2)) % 1.0;
      final x = w * _rand(i, 3) + math.sin(t * 1.6 + i) * 18;
      final y = -16 + cyc * (h + 32);
      final r = 4.6 + _rand(i, 4) * 6.2;
      final op = math.sin(cyc * math.pi) * 0.92 * fade;
      _drawSnowflake(
        canvas,
        Offset(x, y),
        r,
        t * (0.8 + _rand(i, 5)) * (i.isOdd ? 1 : -1),
        (i % 3 == 0 ? const Color(0xFFE0F2FE) : Colors.white).withValues(alpha: op),
      );
    }

    canvas.drawRect(
      Rect.fromLTWH(0, h * 0.78, w, h * 0.22),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, h * 0.78),
          Offset(0, h),
          [Colors.transparent, const Color(0xFFBAE6FD).withValues(alpha: 0.28 * fade)],
        ),
    );
  }

  @override
  bool shouldRepaint(covariant AuroraSnowPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

// =============================================================================
// 6. 满屏烂番茄 (6颗番茄连环砸屏爆浆 + 番茄汁缓缓下淌 + 玻璃刮水器清理)
// =============================================================================
class TomatoSplatPainter extends CustomPainter {
  const TomatoSplatPainter(this.progress);

  final double progress;

  static const _hits = [
    (0.28, 0.32, 0.22, 38.0, 11),
    (0.72, 0.27, 0.42, 35.0, 23),
    (0.50, 0.49, 0.62, 46.0, 37),
    (0.23, 0.63, 0.82, 34.0, 49),
    (0.76, 0.59, 1.02, 38.0, 61),
    (0.46, 0.31, 1.22, 42.0, 73),
  ];

  void _drawSplat(Canvas canvas, double cx, double cy, double r, double dt, int seed) {
    canvas.save();
    final pop = (dt / 0.11).clamp(0.0, 1.0);
    final scale = 0.72 + 0.36 * math.sin(pop * math.pi * 0.5) - math.max(0.0, pop - 0.7) * 0.08;
    final drip = math.max(0.0, dt - 0.08) * 38;

    // Oozing vertical tomato juice drips
    final dripPaint = Paint()..color = const Color(0xFFDC2626).withValues(alpha: 0.86);
    for (var d = 0; d < 4; d++) {
      final dx = cx + (_rand(d, seed + 5) - 0.5) * r * 1.3;
      final dLen = math.min(150.0, drip * (0.45 + _rand(d, seed + 9) * 0.95));
      final dw = 3.5 + _rand(d, seed + 13) * 3.6;
      if (dLen > 3) {
        final dp = Path()
          ..moveTo(dx - dw * 0.5, cy + r * 0.3)
          ..lineTo(dx + dw * 0.5, cy + r * 0.3)
          ..lineTo(dx + dw * 0.35, cy + r * 0.3 + dLen)
          ..lineTo(dx - dw * 0.35, cy + r * 0.3 + dLen)
          ..close();
        canvas.drawPath(dp, dripPaint);
        canvas.drawCircle(Offset(dx, cy + r * 0.3 + dLen), dw * 0.55, dripPaint);
      }
    }

    // Chunky organic splat blob
    canvas.translate(cx, cy);
    canvas.scale(scale, scale);
    final blob = Path();
    const lobes = 14;
    for (var i = 0; i <= lobes; i++) {
      final a = (i / lobes) * math.pi * 2;
      final rr = r * (0.68 + _rand(i, seed) * 0.52);
      final px = math.cos(a) * rr;
      final py = math.sin(a) * rr;
      if (i == 0) {
        blob.moveTo(px, py);
      } else {
        final prevA = ((i - 0.5) / lobes) * math.pi * 2;
        final midR = r * (0.55 + _rand(i, seed + 3) * 0.65);
        blob.quadraticBezierTo(math.cos(prevA) * midR, math.sin(prevA) * midR, px, py);
      }
    }
    blob.close();
    canvas.drawPath(
      blob,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(-r * 0.2, -r * 0.2),
          r * 1.25,
          const [Color(0xFFF87171), Color(0xFFDC2626), Color(0xFF991B1B)],
          const [0.0, 0.55, 1.0],
        ),
    );

    // Outer splash droplets
    for (var k = 0; k < 8; k++) {
      final a = _rand(k, seed + 19) * math.pi * 2;
      final dist = r * (1.15 + _rand(k, seed + 23) * 0.72) * math.min(1.0, dt * 7);
      final dr = 2.6 + _rand(k, seed + 29) * 4.4;
      canvas.save();
      canvas.translate(math.cos(a) * dist, math.sin(a) * dist);
      canvas.rotate(a);
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: dr * 2.6, height: dr * 1.6),
        Paint()..color = const Color(0xFFEF4444).withValues(alpha: 0.88),
      );
      canvas.restore();
    }

    // Wet highlight
    canvas.save();
    canvas.translate(-r * 0.28, -r * 0.24);
    canvas.rotate(-0.45);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: r * 0.68, height: r * 0.32),
      Paint()..color = const Color(0xFFFEE2E2).withValues(alpha: 0.42),
    );
    canvas.restore();

    // Yellow tomato seeds
    for (var s = 0; s < 6; s++) {
      final sa = _rand(s, seed + 31) * math.pi * 2;
      final sr = r * (0.22 + _rand(s, seed + 37) * 0.48);
      canvas.save();
      canvas.translate(math.cos(sa) * sr, math.sin(sa) * sr);
      canvas.rotate(sa + 0.6);
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: 6.4, height: 3.4),
        Paint()..color = const Color(0xFFFEF08A).withValues(alpha: 0.94),
      );
      canvas.restore();
    }

    // Squashed green 5-point calyx leaf
    final calyx = Path();
    for (var p = 0; p < 5; p++) {
      final a = p * (math.pi * 2 / 5) + seed;
      final tip = Offset(math.cos(a) * 13, math.sin(a) * 13);
      final mid = Offset(math.cos(a + 0.32) * 4.5, math.sin(a + 0.32) * 4.5);
      if (p == 0) {
        calyx.moveTo(tip.dx, tip.dy);
      } else {
        calyx.lineTo(tip.dx, tip.dy);
      }
      calyx.lineTo(mid.dx, mid.dy);
    }
    calyx.close();
    canvas.drawPath(calyx, Paint()..color = const Color(0xFF15803D));
    canvas.drawPath(
      calyx,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = const Color(0xFF86EFAC).withValues(alpha: 0.7),
    );
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    const dur = 3.2;
    final t = progress.clamp(0.0, 1.0) * dur;
    final w = size.width;
    final h = size.height;
    const wipeStart = dur - 0.52;
    final wipeProg = t > wipeStart ? ((t - wipeStart) / 0.46).clamp(0.0, 1.0) : 0.0;
    final wiperY = wipeProg * (h + 28) - 14;

    canvas.save();
    if (wipeProg > 0) {
      canvas.clipRect(Rect.fromLTWH(0, wiperY, w, h - wiperY + 24));
    }
    for (final hit in _hits) {
      final tx = w * hit.$1;
      final ty = h * hit.$2;
      const flyDur = 0.22;
      if (t >= hit.$3 - flyDur && t < hit.$3) {
        final fp = (t - (hit.$3 - flyDur)) / flyDur;
        final x = w * 0.5 + (tx - w * 0.5) * fp;
        final y = h + 30 + (ty - (h + 30)) * fp - math.sin(fp * math.pi) * 76;
        final tr = 11 + fp * 24;
        canvas.save();
        canvas.translate(x, y);
        canvas.rotate(fp * 5.2 + hit.$5);
        canvas.drawCircle(
          Offset.zero,
          tr,
          Paint()
            ..shader = ui.Gradient.radial(
              Offset(-tr * 0.3, -tr * 0.3),
              tr,
              const [Color(0xFFFCA5A5), Color(0xFFEF4444), Color(0xFF991B1B)],
              const [0.0, 0.45, 1.0],
            ),
        );
        canvas.drawCircle(Offset(0, -tr * 0.72), tr * 0.26, Paint()..color = const Color(0xFF16A34A));
        canvas.restore();
      } else if (t >= hit.$3) {
        _drawSplat(canvas, tx, ty, hit.$4, t - hit.$3, hit.$5);
      }
    }
    canvas.restore();

    // Cute glass squeegee wiping clean!
    if (wipeProg > 0 && wipeProg < 1) {
      canvas.drawRect(
        Rect.fromLTWH(0, wiperY - 18, w, 18),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, wiperY - 18),
            Offset(0, wiperY),
            [Colors.transparent, const Color(0xFFE0F2FE).withValues(alpha: 0.46)],
          ),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(12, wiperY - 5, w - 24, 9), const Radius.circular(4)),
        Paint()..color = const Color(0xFF0284C7),
      );
      canvas.drawRect(Rect.fromLTWH(12, wiperY - 5, w - 24, 3), Paint()..color = const Color(0xFF38BDF8));
      canvas.drawRect(Rect.fromLTWH(12, wiperY + 4, w - 24, 3), Paint()..color = const Color(0xFF0F172A));
    }
  }

  @override
  bool shouldRepaint(covariant TomatoSplatPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

// =============================================================================
// 7. 黄金便便雨 (圣光皇冠大金便便降落伞空投 + 22颗Q弹笑脸便便 + 苍蝇臭气线)
// =============================================================================
class GoldenPoopRainPainter extends CustomPainter {
  const GoldenPoopRainPainter(this.progress);

  final double progress;

  void _drawPoop(
    Canvas canvas,
    double x,
    double y,
    double r,
    double sx,
    double sy,
    bool isGold,
    double alpha,
    double t,
    int seed,
  ) {
    canvas.save();
    canvas.translate(x, y);
    canvas.scale(sx, sy);

    final cTop = (isGold ? const Color(0xFFFEF08A) : const Color(0xFFA16207)).withValues(alpha: alpha);
    final cMid = (isGold ? const Color(0xFFF59E0B) : const Color(0xFF854D0E)).withValues(alpha: alpha);
    final cBot = (isGold ? const Color(0xFFB45309) : const Color(0xFF5C3317)).withValues(alpha: alpha);
    final outline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = (isGold ? const Color(0xFFFEF9C3) : const Color(0xFF451A03)).withValues(alpha: alpha);

    final tiers = [
      (r * 0.42, r * 0.98, r * 0.44, cBot),
      (r * 0.02, r * 0.74, r * 0.38, cMid),
      (-r * 0.34, r * 0.48, r * 0.30, cTop),
    ];
    for (final tr in tiers) {
      final rect = Rect.fromCenter(center: Offset(0, tr.$1), width: tr.$2 * 2, height: tr.$3 * 2);
      canvas.drawOval(rect, Paint()..color = tr.$4);
      canvas.drawOval(rect, outline);
    }

    // Swirl tip
    final tip = Path()
      ..moveTo(-r * 0.24, -r * 0.52)
      ..quadraticBezierTo(0, -r * 1.08, r * 0.32, -r * 0.78)
      ..quadraticBezierTo(r * 0.14, -r * 0.60, r * 0.20, -r * 0.48)
      ..close();
    canvas.drawPath(tip, Paint()..color = cTop);
    canvas.drawPath(tip, outline);

    // Goofy cartoon eyes + big grin
    for (final ex in [-r * 0.26, r * 0.26]) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(ex, r * 0.16), width: r * 0.38, height: r * 0.44),
        Paint()..color = Colors.white.withValues(alpha: alpha),
      );
      canvas.drawCircle(
        Offset(ex + math.sin(t * 5 + seed) * 1.5, r * 0.18),
        r * 0.09,
        Paint()..color = const Color(0xFF0F172A).withValues(alpha: alpha),
      );
    }
    canvas.drawArc(
      Rect.fromCircle(center: Offset(0, r * 0.36), radius: r * 0.24),
      0.15,
      math.pi - 0.3,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.5, r * 0.09)
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: alpha),
    );

    if (isGold) {
      final crown = Path()
        ..moveTo(-r * 0.42, -r * 0.78)
        ..lineTo(-r * 0.50, -r * 1.28)
        ..lineTo(-r * 0.18, -r * 1.02)
        ..lineTo(0, -r * 1.38)
        ..lineTo(r * 0.18, -r * 1.02)
        ..lineTo(r * 0.50, -r * 1.28)
        ..lineTo(r * 0.42, -r * 0.78)
        ..close();
      canvas.drawPath(crown, Paint()..color = const Color(0xFFFACC15).withValues(alpha: alpha));
      canvas.drawPath(
        crown,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = const Color(0xFF92400E).withValues(alpha: alpha),
      );
      canvas.drawCircle(
        Offset(0, -r * 0.96),
        r * 0.10,
        Paint()..color = const Color(0xFFEF4444).withValues(alpha: alpha),
      );
    }
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress.clamp(0.0, 1.0);
    final t = p * 3.3;
    final fade = p > 0.82 ? ((1 - p) / 0.18).clamp(0.0, 1.0) : 1.0;
    final w = size.width;
    final h = size.height;

    // Holy sunbeam
    final bx = w * 0.5 + math.sin(t * 2.4) * 28;
    final beam = Path()
      ..moveTo(bx - 38, 0)
      ..lineTo(bx + 38, 0)
      ..lineTo(bx + 128, h * 0.78)
      ..lineTo(bx - 128, h * 0.78)
      ..close();
    canvas.drawPath(
      beam,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(bx, 0),
          Offset(bx, h * 0.75),
          [const Color(0xFFFEF08A).withValues(alpha: 0.34 * fade), Colors.transparent],
        ),
    );

    // 22 bouncing poops
    for (var i = 0; i < 22; i++) {
      final delay = _rand(i, 1) * 0.95;
      final lt = t - delay;
      if (lt <= 0) continue;
      final x = 24 + _rand(i, 2) * (w - 48);
      final g = 680 + _rand(i, 3) * 260;
      final floor = h - 76 - _rand(i, 4) * 44;
      var y = -28 + 0.5 * g * lt * lt;
      var sx = 1.0;
      var sy = 1.0;
      if (y > floor) {
        final hitT = math.sqrt(2 * (floor + 28) / g);
        final bt = lt - hitT;
        final vB = g * hitT * 0.44;
        y = floor - math.max(0.0, vB * bt - 0.5 * g * bt * bt);
        if (bt < 0.16) {
          final sq = math.sin((bt / 0.16) * math.pi);
          sx = 1 + sq * 0.34;
          sy = 1 - sq * 0.28;
        }
      }
      _drawPoop(canvas, x, y, 12 + _rand(i, 5) * 6.5, sx, sy, i % 4 == 0, fade * 0.96, t, i);
    }

    // VIP Crowned Golden Poop on striped parachute
    final sway = math.sin(t * 3.1) * 0.18;
    final hx = w * 0.50 + math.sin(t * 2.4) * 30;
    final hy = -60 + math.min(1.0, p * 1.18) * (h * 0.62);
    canvas.save();
    canvas.translate(hx, hy);
    canvas.rotate(sway);

    final ropePaint = Paint()
      ..strokeWidth = 1.3
      ..color = const Color(0xFFFEF3C7).withValues(alpha: 0.85 * fade);
    for (final rx in const [-44.0, -17.0, 17.0, 44.0]) {
      canvas.drawLine(Offset(rx, -80), Offset(rx * 0.22, -26), ropePaint);
    }
    final canopyRect = Rect.fromCircle(center: const Offset(0, -78), radius: 48);
    canvas.drawArc(canopyRect, math.pi, math.pi, true, Paint()..color = const Color(0xFFF97316).withValues(alpha: 0.94 * fade));
    canvas.drawArc(
      Rect.fromCenter(center: const Offset(0, -78), width: 38, height: 96),
      math.pi,
      math.pi,
      true,
      Paint()..color = const Color(0xFFFEF9C3).withValues(alpha: 0.94 * fade),
    );
    canvas.drawArc(
      canopyRect,
      math.pi,
      math.pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = const Color(0xFF78350F).withValues(alpha: 0.72 * fade),
    );

    // Comic stink lines
    final stink = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFF84CC16).withValues(alpha: 0.82 * fade);
    for (final ox in const [-40.0, 40.0]) {
      final sp = Path();
      for (var k = 0; k <= 12; k++) {
        final ky = -10.0 - k * 3.6;
        final kx = ox + math.sin(k * 0.85 - t * 9) * 5;
        if (k == 0) {
          sp.moveTo(kx, ky);
        } else {
          sp.lineTo(kx, ky);
        }
      }
      canvas.drawPath(sp, stink);
    }

    // 3 orbiting buzzing flies
    for (var f = 0; f < 3; f++) {
      final fa = t * (4.5 + f) + f * 2.1;
      final fx = math.cos(fa) * (48 + f * 7);
      final fy = -8 + math.sin(fa * 1.5) * 24;
      canvas.drawCircle(Offset(fx, fy), 2.8, Paint()..color = const Color(0xFF1E293B).withValues(alpha: 0.92 * fade));
      canvas.drawCircle(Offset(fx - 2.6, fy - 2.2), 2.2, Paint()..color = const Color(0xFFE2E8F0).withValues(alpha: 0.85 * fade));
      canvas.drawCircle(Offset(fx + 2.6, fy - 2.2), 2.2, Paint()..color = const Color(0xFFE2E8F0).withValues(alpha: 0.85 * fade));
    }

    _drawPoop(canvas, 0, 0, 36, 1, 1, true, fade, t, 99);
    canvas.restore();

    for (var i = 0; i < 18; i++) {
      final sx = w * _rand(i, 7);
      final sy = h * (0.14 + _rand(i, 8) * 0.72);
      _drawStar4(canvas, Offset(sx, sy), 3 + 3 * math.sin(t * 6 + i).abs(), const Color(0xFFFEF08A).withValues(alpha: 0.9 * fade));
    }
  }

  @override
  bool shouldRepaint(covariant GoldenPoopRainPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

// =============================================================================
// 8. 千吨大锤暴击 (1000t 充气大红锤双连重击 + 漫画"BONK!"/"醒醒!"光爆 + 眼冒金星)
// =============================================================================
class GiantHammerPainter extends CustomPainter {
  const GiantHammerPainter(this.progress);

  final double progress;

  void _drawMallet(Canvas canvas, double x, double y, double rot, double scale, double alpha) {
    canvas.save();
    canvas.translate(x, y);
    canvas.rotate(rot);
    canvas.scale(scale, scale);

    // Handle
    final handle = RRect.fromRectAndRadius(const Rect.fromLTWH(-10, -10, 20, 134), const Radius.circular(10));
    canvas.drawRRect(handle, Paint()..color = const Color(0xFFFACC15).withValues(alpha: alpha));
    canvas.drawRRect(
      handle,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..color = const Color(0xFF78350F).withValues(alpha: alpha),
    );
    canvas.drawRect(const Rect.fromLTWH(-9, 80, 18, 28), Paint()..color = const Color(0xFFEF4444).withValues(alpha: alpha));

    // Giant 1000t red barrel head
    canvas.translate(0, -34);
    final headRect = RRect.fromRectAndRadius(const Rect.fromLTWH(-68, -38, 136, 76), const Radius.circular(18));
    canvas.drawRRect(
      headRect,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(-68, -38),
          const Offset(68, 38),
          [
            const Color(0xFFF87171).withValues(alpha: alpha),
            const Color(0xFFDC2626).withValues(alpha: alpha),
            const Color(0xFF991B1B).withValues(alpha: alpha),
          ],
          const [0.0, 0.5, 1.0],
        ),
    );
    canvas.drawRRect(
      headRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0
        ..color = const Color(0xFF7F1D1D).withValues(alpha: alpha),
    );

    // Yellow strike pads
    for (final px in const [-80.0, 62.0]) {
      final pad = RRect.fromRectAndRadius(Rect.fromLTWH(px, -32, 18, 64), const Radius.circular(8));
      canvas.drawRRect(pad, Paint()..color = const Color(0xFFFDE047).withValues(alpha: alpha));
      canvas.drawRRect(
        pad,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..color = const Color(0xFF92400E).withValues(alpha: alpha),
      );
    }

    // Specular highlight
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(-52, -30, 104, 14), const Radius.circular(7)),
      Paint()..color = Colors.white.withValues(alpha: 0.34 * alpha),
    );

    _drawComicText(
      canvas,
      '1000t',
      const Offset(0, 3),
      fontSize: 24,
      fillColor: const Color(0xFFFEF08A),
      strokeColor: const Color(0xFF7F1D1D),
      strokeWidth: 4.0,
      alpha: alpha,
    );
    canvas.restore();
  }

  void _drawStarburst(Canvas canvas, Offset c, double r, String label, double alpha, double scale) {
    if (alpha <= 0.01) return;
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.scale(scale, scale);
    final star = Path();
    const spikes = 14;
    for (var i = 0; i < spikes * 2; i++) {
      final a = (i / (spikes * 2)) * math.pi * 2;
      final rr = i.isEven ? r : r * 0.56;
      final pt = Offset(math.cos(a) * rr, math.sin(a) * rr);
      if (i == 0) {
        star.moveTo(pt.dx, pt.dy);
      } else {
        star.lineTo(pt.dx, pt.dy);
      }
    }
    star.close();
    canvas.drawPath(star, Paint()..color = const Color(0xFFFACC15).withValues(alpha: alpha));
    canvas.drawPath(
      star,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..color = const Color(0xFFDC2626).withValues(alpha: alpha),
    );
    _drawComicText(
      canvas,
      label,
      const Offset(0, 2),
      fontSize: 22,
      fillColor: Colors.white,
      strokeColor: const Color(0xFF7F1D1D),
      strokeWidth: 4.5,
      alpha: alpha,
    );
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress.clamp(0.0, 1.0);
    final t = p * 3.0;
    final fade = p > 0.84 ? ((1 - p) / 0.16).clamp(0.0, 1.0) : 1.0;
    final w = size.width;
    final h = size.height;
    final cx = w * 0.50;
    final cy = h * 0.48;
    const hit1 = 0.42;
    const hit2 = 1.18;

    double hammerRot = 0.95;
    double hammerAlpha = fade;
    if (t < hit1) {
      final q = t / hit1;
      hammerRot = q < 0.68
          ? 0.65 + (q / 0.68) * 0.58
          : 1.23 - math.pow((q - 0.68) / 0.32, 2.2).toDouble() * 1.98;
    } else if (t < 0.82) {
      final q = (t - hit1) / 0.40;
      hammerRot = -0.75 + math.sin(q * math.pi) * 0.25 + q * 0.18;
    } else if (t < hit2) {
      final q = (t - 0.82) / (hit2 - 0.82);
      hammerRot = q < 0.65
          ? -0.57 + (q / 0.65) * 1.75
          : 1.18 - math.pow((q - 0.65) / 0.35, 2.2).toDouble() * 1.95;
    } else {
      final q = ((t - hit2) / 0.45).clamp(0.0, 1.0);
      hammerRot = -0.77 + math.sin(q * math.pi) * 0.22 + math.max(0.0, (t - 1.85) * 1.1);
      if (t > 1.95) hammerAlpha = (1 - (t - 1.95) / 0.45).clamp(0.0, 1.0) * fade;
    }

    // Manga speedlines + starbursts on EACH BONK!
    for (final hit in const [(hit1, 'BONK!'), (hit2, '醒醒!')]) {
      final dt = t - hit.$1;
      if (dt >= 0 && dt < 0.68) {
        final sp = dt / 0.68;
        final linePaint = Paint()
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFFFEF08A).withValues(alpha: (1 - sp) * 0.74);
        for (var i = 0; i < 20; i++) {
          final a = (i / 20.0) * math.pi * 2 + (hit.$1 > 1 ? 0.15 : 0);
          final r1 = 58 + sp * 76;
          final r2 = 175 + sp * 96;
          canvas.drawLine(
            Offset(cx + math.cos(a) * r1, cy + math.sin(a) * r1),
            Offset(cx + math.cos(a) * r2, cy + math.sin(a) * r2),
            linePaint,
          );
        }
        canvas.drawCircle(
          Offset(cx, cy),
          math.max(2.0, 24 + sp * 145),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4
            ..color = const Color(0xFFF97316).withValues(alpha: (1 - sp) * 0.9),
        );
        final burstScale = math.min(
          1.12,
          0.3 + math.sin((dt / 0.18).clamp(0.0, 1.0) * math.pi * 0.5) * 0.85,
        );
        final burstAlpha = 1 - ((sp - 0.5) / 0.5).clamp(0.0, 1.0);
        _drawStarburst(canvas, Offset(cx - 24, cy - 18), 48, hit.$2, burstAlpha, burstScale);
      }
    }

    // Orbiting dizzy cartoon stars (眼冒金星!)
    if (t >= hit1) {
      final dizzyA = ((t - hit1) / 0.18).clamp(0.0, 1.0) * fade;
      canvas.save();
      canvas.translate(cx, cy - 38);
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: 184, height: 56),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0
          ..color = const Color(0xFFFDE047).withValues(alpha: 0.55 * dizzyA),
      );
      for (var i = 0; i < 5; i++) {
        final a = t * 5.2 + i * (math.pi * 2 / 5);
        final sx = math.cos(a) * 92;
        final sy = math.sin(a) * 28;
        final sScale = 0.72 + 0.38 * ((math.sin(a) + 1) * 0.5);
        canvas.save();
        canvas.translate(sx, sy);
        canvas.rotate(t * 4 + i);
        canvas.scale(sScale, sScale);
        final star = Path();
        for (var k = 0; k < 10; k++) {
          final sa = (k / 10.0) * math.pi * 2 - math.pi / 2;
          final sr = k.isEven ? 12.0 : 5.2;
          if (k == 0) {
            star.moveTo(math.cos(sa) * sr, math.sin(sa) * sr);
          } else {
            star.lineTo(math.cos(sa) * sr, math.sin(sa) * sr);
          }
        }
        star.close();
        canvas.drawPath(
          star,
          Paint()
            ..color = (i.isEven ? const Color(0xFFFACC15) : const Color(0xFFFB923C))
                .withValues(alpha: 0.96 * dizzyA),
        );
        canvas.drawPath(
          star,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6
            ..color = const Color(0xFF78350F).withValues(alpha: 0.85 * dizzyA),
        );
        canvas.restore();
      }
      canvas.restore();
    }

    if (hammerAlpha > 0.01) {
      _drawMallet(canvas, w * 0.78, h * 0.58, hammerRot, 1.08, hammerAlpha);
    }
  }

  @override
  bool shouldRepaint(covariant GiantHammerPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

// =============================================================================
// 9. 狂风大红唇 (9枚油亮烈焰红唇印连环盖章 + 迷你红心炸裂 + MUA!/贴贴!/亲亲!)
// =============================================================================
class GiantKissPainter extends CustomPainter {
  const GiantKissPainter(this.progress);

  final double progress;

  static const _stamps = [
    (0.28, 0.30, 0.18, 1.08, -0.22, Color(0xFFE11D48), 'MUA!'),
    (0.74, 0.26, 0.38, 0.96, 0.24, Color(0xFFEC4899), null),
    (0.52, 0.46, 0.56, 1.42, -0.08, Color(0xFFDC2626), '贴贴!'),
    (0.24, 0.58, 0.74, 0.98, 0.18, Color(0xFFF43F5E), null),
    (0.76, 0.56, 0.92, 1.16, -0.26, Color(0xFFDB2777), 'MUA~'),
    (0.44, 0.72, 1.10, 1.04, 0.15, Color(0xFFE11D48), null),
    (0.68, 0.76, 1.26, 0.90, -0.18, Color(0xFFEC4899), null),
    (0.36, 0.20, 1.42, 0.84, 0.28, Color(0xFFF43F5E), null),
    (0.62, 0.36, 1.56, 0.96, -0.12, Color(0xFFBE123C), '亲亲!'),
  ];

  void _drawLips(Canvas canvas, double x, double y, double s, double rot, Color col, double alpha) {
    canvas.save();
    canvas.translate(x, y);
    canvas.rotate(rot);
    canvas.scale(s, s);
    final fill = Paint()..color = col.withValues(alpha: alpha);

    final upper = Path()
      ..moveTo(-34, 0)
      ..cubicTo(-22, -16, -8, -19, 0, -9)
      ..cubicTo(8, -19, 22, -16, 34, 0)
      ..cubicTo(18, -3, 8, -2, 0, -3)
      ..cubicTo(-8, -2, -18, -3, -34, 0)
      ..close();
    canvas.drawPath(upper, fill);

    final lower = Path()
      ..moveTo(-31, 3)
      ..cubicTo(-15, 2, -6, 3, 0, 3)
      ..cubicTo(6, 3, 15, 2, 31, 3)
      ..cubicTo(22, 22, 10, 26, 0, 25)
      ..cubicTo(-10, 26, -22, 22, -31, 3)
      ..close();
    canvas.drawPath(lower, fill);

    final gloss = Paint()..color = Colors.white.withValues(alpha: 0.44 * alpha);
    canvas.drawOval(Rect.fromCenter(center: const Offset(-12, -9), width: 15, height: 5.2), gloss);
    canvas.drawOval(Rect.fromCenter(center: const Offset(12, -9), width: 13, height: 4.4), gloss);
    canvas.drawOval(Rect.fromCenter(center: const Offset(-8, 15), width: 22, height: 6.4), gloss);

    final crease = Paint()
      ..strokeWidth = 1.1
      ..color = const Color(0xFFFFF1F2).withValues(alpha: 0.34 * alpha);
    for (final lx in const [-18.0, -9.0, 0.0, 9.0, 18.0]) {
      canvas.drawLine(Offset(lx, 6), Offset(lx * 0.85, 18), crease);
    }
    canvas.restore();
  }

  void _drawMiniHeart(Canvas canvas, double x, double y, double r, Color col) {
    canvas.save();
    canvas.translate(x, y);
    final p = Path()
      ..moveTo(0, r * 0.35)
      ..cubicTo(-r * 0.9, -r * 0.35, -r * 0.85, -r * 1.1, 0, -r * 0.45)
      ..cubicTo(r * 0.85, -r * 1.1, r * 0.9, -r * 0.35, 0, r * 0.35);
    canvas.drawPath(p, Paint()..color = col);
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress.clamp(0.0, 1.0);
    final t = p * 3.1;
    final fade = p > 0.80 ? ((1 - p) / 0.20).clamp(0.0, 1.0) : 1.0;
    final w = size.width;
    final h = size.height;

    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(w * 0.5, h * 0.48),
          w * 0.68,
          [const Color(0xFFF472B6).withValues(alpha: 0.22 * fade), Colors.transparent],
        ),
    );

    for (var i = 0; i < _stamps.length; i++) {
      final k = _stamps[i];
      final dt = t - k.$3;
      if (dt <= 0) continue;
      final popP = (dt / 0.20).clamp(0.0, 1.0);
      final bounce = popP < 0.5
          ? 1.65 - (popP / 0.5) * 0.75
          : 0.90 + math.sin(((popP - 0.5) / 0.5) * math.pi * 0.5) * 0.10;
      final kx = w * k.$1;
      final ky = h * k.$2;
      _drawLips(canvas, kx, ky, k.$4 * bounce, k.$5, k.$6, 0.92 * fade);

      if (dt < 0.95) {
        final hp = dt / 0.95;
        for (var j = 0; j < 4; j++) {
          final ang = j * 1.57 + i;
          final d = 24 + hp * 48;
          _drawMiniHeart(
            canvas,
            kx + math.cos(ang) * d,
            ky + math.sin(ang) * d - hp * 16,
            7.0 * (1 - hp * 0.4),
            (j.isEven ? const Color(0xFFFB7185) : const Color(0xFFF472B6))
                .withValues(alpha: (1 - hp) * 0.92 * fade),
          );
        }
      }

      final word = k.$7;
      if (word != null && dt < 1.15) {
        final wp = (dt / 0.16).clamp(0.0, 1.0);
        final wa = dt > 0.75 ? (1 - (dt - 0.75) / 0.40).clamp(0.0, 1.0) : 1.0;
        canvas.save();
        canvas.translate(kx + 24, ky - 30 - dt * 18);
        canvas.rotate(-0.14 + (i % 2) * 0.24);
        canvas.scale(0.6 + wp * 0.45, 0.6 + wp * 0.45);
        _drawComicText(
          canvas,
          word,
          Offset.zero,
          fontSize: 18,
          fillColor: k.$6,
          strokeColor: Colors.white,
          strokeWidth: 4.5,
          alpha: wa * fade,
        );
        canvas.restore();
      }
    }

    for (var i = 0; i < 16; i++) {
      final sx = w * _rand(i, 6);
      final sy = h * (0.14 + _rand(i, 7) * 0.72);
      _drawStar4(
        canvas,
        Offset(sx, sy),
        3.0 + 2.8 * math.sin(t * 6 + i).abs(),
        const Color(0xFFFFF1F2).withValues(alpha: 0.88 * fade),
      );
    }
  }

  @override
  bool shouldRepaint(covariant GiantKissPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

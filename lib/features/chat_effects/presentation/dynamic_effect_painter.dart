import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../data/effect_pack_manager.dart';
import '../domain/chat_effect_sticker.dart';

double _drand(int i, [int k = 1]) {
  final x = math.sin(i * 127.1 + k * 311.7) * 43758.5453;
  return x - x.floorToDouble();
}

/// Universal data-driven full-screen effect painter powered by hot-installed
/// `effect_packs/<packId>/manifest.json` assets.
///
/// Supports 6 versatile motion modes (`animatedWebp`, `heroWave`, `rainBounce`,
/// `splatStamp`, `impactStrike`, `auroraDrift`) so future effect emojis can be
/// published purely from the Admin web console without ever updating the App!
class DynamicEffectPainter extends CustomPainter {
  const DynamicEffectPainter({
    required this.progress,
    required this.sticker,
    required this.fx,
    this.heroImage,
    this.particleImages = const [],
  });

  final double progress;
  final ChatEffectSticker sticker;
  final EffectPackFx fx;
  final ui.Image? heroImage;
  final List<ui.Image> particleImages;

  Color _colorAt(int idx) => fx.colors[idx % fx.colors.length];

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

  void _drawSpriteOrStar(
    Canvas canvas,
    Offset center,
    double size,
    double rot,
    double scaleX,
    double alpha,
    int idx,
  ) {
    if (alpha <= 0.01) return;
    if (particleImages.isNotEmpty) {
      final img = particleImages[idx % particleImages.length];
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(rot);
      canvas.scale(scaleX, 1);
      final src = Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
      final dst = Rect.fromCenter(center: Offset.zero, width: size, height: size);
      canvas.drawImageRect(
        img,
        src,
        dst,
        Paint()
          ..filterQuality = FilterQuality.medium
          ..color = Colors.white.withValues(alpha: alpha),
      );
      canvas.restore();
      return;
    }
    _drawStar4(canvas, center, size * 0.35, _colorAt(idx).withValues(alpha: alpha));
  }

  void _drawWord(Canvas canvas, String text, Offset c, double alpha, double scale) {
    if (alpha <= 0.01) return;
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.scale(scale, scale);
    final stroke = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w900,
          foreground: Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4.5
            ..strokeJoin = StrokeJoin.round
            ..color = Colors.white.withValues(alpha: alpha),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final fill = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w900,
          color: sticker.primaryColor.withValues(alpha: alpha),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final o = Offset(-fill.width / 2, -fill.height / 2);
    stroke.paint(canvas, o);
    fill.paint(canvas, o);
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress.clamp(0.0, 1.0);
    final dur = sticker.duration.inMilliseconds / 1000.0;
    final t = p * dur;
    final fadeIn = (p / 0.14).clamp(0.0, 1.0);
    final fadeOut = p > 0.78 ? ((1 - p) / 0.22).clamp(0.0, 1.0) : 1.0;
    final fade = fadeIn * fadeOut;
    if (fade <= 0.01) return;

    final w = size.width;
    final h = size.height;

    // Backdrop radial aura glow
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(w * 0.5, h * 0.48),
          w * 0.72,
          [
            sticker.primaryColor.withValues(alpha: 0.24 * fade),
            sticker.secondaryColor.withValues(alpha: 0.10 * fade),
            Colors.transparent,
          ],
          const [0.0, 0.55, 1.0],
        ),
    );

    // Optional arrival shockwave ring
    if (fx.shockwave && t < 1.1) {
      final sp = (t / 1.1).clamp(0.0, 1.0);
      final ease = 1 - math.pow(1 - sp, 2.5).toDouble();
      for (var k = 0; k < 2; k++) {
        final r = math.max(2.0, 16 + ease * (w * 0.48 + k * 44));
        canvas.drawCircle(
          Offset(w * 0.5, h * 0.48),
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = k == 0 ? 2.6 : 1.4
            ..color = _colorAt(k).withValues(alpha: (1 - sp) * 0.72),
        );
      }
    }

    switch (fx.mode) {
      case 'animatedWebp':
        // Main animated WebP is rendered by Image.file in ChatEffectStage; paint sparkles on top!
        _paintSparkles(canvas, w, h, p, t, fade);
      case 'rainBounce':
        _paintRainBounce(canvas, w, h, p, t, fade);
      case 'splatStamp':
        _paintSplatStamp(canvas, w, h, p, t, fade);
      case 'impactStrike':
        _paintImpactStrike(canvas, w, h, p, t, fade);
      case 'auroraDrift':
        _paintAuroraDrift(canvas, w, h, p, t, fade);
      case 'heroWave':
      default:
        _paintHeroWave(canvas, w, h, p, t, fade);
    }
  }

  void _paintHeroWave(
    Canvas canvas,
    double w,
    double h,
    double p,
    double t,
    double fade,
  ) {
    final img = heroImage;
    if (img != null) {
      final enterP = (p / 0.22).clamp(0.0, 1.0);
      final enterEase = 1 - math.pow(1 - enterP, 3).toDouble();
      final exitP = p > 0.76 ? ((p - 0.76) / 0.24).clamp(0.0, 1.0) : 0.0;
      final baseScale =
          (0.64 + enterEase * 0.36 + math.sin(t * 3.2) * 0.02) *
          (1 + exitP * exitP * 0.08);
      final drawH = math.min(h * 0.78, w * 1.48) * baseScale;
      final drawW = drawH * (img.width / img.height);
      final cx = w * 0.50 + math.sin(t * 2.1) * 6;
      final cy =
          h * (0.50 + (1 - enterEase) * 0.28 - exitP * exitP * 0.26) +
          math.cos(t * 2.6) * 6;
      final dx0 = cx - drawW * 0.5;
      final dy0 = cy - drawH * 0.5;
      const slices = 48;
      final srcH = img.height / slices;
      final dstH = drawH / slices;
      final paint = Paint()
        ..filterQuality = FilterQuality.high
        ..color = Colors.white.withValues(alpha: fade);
      for (var s = 0; s < slices; s++) {
        final frac = s / slices;
        final amp = 1.6 + math.pow(frac, 1.3).toDouble() * 8.5;
        final waveX = math.sin(frac * 6.5 - t * 5.0) * amp;
        canvas.drawImageRect(
          img,
          Rect.fromLTWH(0, s * srcH, img.width.toDouble(), math.min(srcH + 1, img.height - s * srcH)),
          Rect.fromLTWH(dx0 + waveX, dy0 + s * dstH, drawW, dstH + 0.8),
          paint,
        );
      }
    }
    _paintSparkles(canvas, w, h, p, t, fade);
  }

  void _paintRainBounce(
    Canvas canvas,
    double w,
    double h,
    double p,
    double t,
    double fade,
  ) {
    final count = fx.particleCount;
    for (var i = 0; i < count; i++) {
      final delay = _drand(i, 1) * 0.9;
      final lt = t - delay;
      if (lt <= 0) continue;
      final x = 22 + _drand(i, 2) * (w - 44);
      final g = 700 + _drand(i, 3) * 260;
      final floor = h - 72 - _drand(i, 4) * 48;
      var y = -28 + 0.5 * g * lt * lt;
      if (y > floor) {
        final hitT = math.sqrt(2 * (floor + 28) / g);
        final bt = lt - hitT;
        final vB = g * hitT * 0.44;
        y = floor - math.max(0.0, vB * bt - 0.5 * g * bt * bt);
      }
      final spin = math.cos(lt * (6 + _drand(i, 6) * 6) + i).abs().clamp(0.25, 1.0);
      final sz = 24 + _drand(i, 7) * 16;
      _drawSpriteOrStar(canvas, Offset(x, y), sz, 0, spin, fade * 0.95, i);
    }

    final img = heroImage;
    if (img != null) {
      final hx = w * 0.5 + math.sin(t * 2.5) * 26;
      final hy = -40 + math.min(1.0, p * 1.15) * (h * 0.58);
      final dh = math.min(w * 0.42, 160.0);
      final dw = dh * (img.width / img.height);
      canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Rect.fromCenter(center: Offset(hx, hy), width: dw, height: dh),
        Paint()
          ..filterQuality = FilterQuality.high
          ..color = Colors.white.withValues(alpha: fade),
      );
    }
    _paintSparkles(canvas, w, h, p, t, fade);
  }

  void _paintSplatStamp(
    Canvas canvas,
    double w,
    double h,
    double p,
    double t,
    double fade,
  ) {
    final stampImg = heroImage ?? (particleImages.isNotEmpty ? particleImages.first : null);
    for (var i = 0; i < 7; i++) {
      final hitT = 0.18 + i * 0.19;
      final dt = t - hitT;
      if (dt <= 0) continue;
      final pop = (dt / 0.18).clamp(0.0, 1.0);
      final bounce = pop < 0.5
          ? 1.55 - (pop / 0.5) * 0.65
          : 0.90 + math.sin(((pop - 0.5) / 0.5) * math.pi * 0.5) * 0.10;
      final sx = w * (0.22 + _drand(i, 11) * 0.56);
      final sy = h * (0.24 + _drand(i, 12) * 0.48);
      final rot = (_drand(i, 13) - 0.5) * 0.55;
      final sz = (78 + _drand(i, 14) * 38) * bounce;
      if (stampImg != null) {
        canvas.save();
        canvas.translate(sx, sy);
        canvas.rotate(rot);
        final aspect = stampImg.width / stampImg.height;
        canvas.drawImageRect(
          stampImg,
          Rect.fromLTWH(0, 0, stampImg.width.toDouble(), stampImg.height.toDouble()),
          Rect.fromCenter(center: Offset.zero, width: sz * aspect, height: sz),
          Paint()
            ..filterQuality = FilterQuality.high
            ..color = Colors.white.withValues(alpha: 0.94 * fade),
        );
        canvas.restore();
      } else {
        _drawStar4(canvas, Offset(sx, sy), sz * 0.35, _colorAt(i).withValues(alpha: fade));
      }
      if (fx.words.isNotEmpty && dt < 1.05 && i % 2 == 0) {
        final wa = dt > 0.7 ? (1 - (dt - 0.7) / 0.35).clamp(0.0, 1.0) : 1.0;
        _drawWord(
          canvas,
          fx.words[(i ~/ 2) % fx.words.length],
          Offset(sx + 20, sy - 34 - dt * 16),
          wa * fade,
          0.7 + pop * 0.35,
        );
      }
    }
    _paintSparkles(canvas, w, h, p, t, fade);
  }

  void _paintImpactStrike(
    Canvas canvas,
    double w,
    double h,
    double p,
    double t,
    double fade,
  ) {
    final impact = Offset(w * 0.5, h * 0.46);
    final flash = (1 - (t - 0.24).abs() / 0.14).clamp(0.0, 1.0);
    if (flash > 0.01) {
      canvas.drawRect(
        Rect.fromLTWH(0, 0, w, h),
        Paint()..color = _colorAt(0).withValues(alpha: 0.30 * flash),
      );
    }
    if (fx.shatter && t > 0.24) {
      final dt = t - 0.24;
      final spread = (dt / 0.18).clamp(0.0, 1.0);
      final maxLen = math.max(w, h) * 0.62 * spread;
      final crackP = Path();
      for (var i = 0; i < 12; i++) {
        final a = (i / 12.0) * math.pi * 2 + (_drand(i, 41) - 0.5) * 0.22;
        crackP
          ..moveTo(impact.dx, impact.dy)
          ..lineTo(
            impact.dx + math.cos(a + 0.07) * maxLen * 0.5,
            impact.dy + math.sin(a + 0.07) * maxLen * 0.5,
          )
          ..lineTo(
            impact.dx + math.cos(a) * maxLen,
            impact.dy + math.sin(a) * maxLen,
          );
      }
      canvas.drawPath(
        crackP,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0
          ..color = Colors.black.withValues(alpha: 0.6 * fade),
      );
      canvas.drawPath(
        crackP,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.15
          ..color = Colors.white.withValues(alpha: 0.92 * fade),
      );
    }
    _paintHeroWave(canvas, w, h, p, t, fade);
  }

  void _paintAuroraDrift(
    Canvas canvas,
    double w,
    double h,
    double p,
    double t,
    double fade,
  ) {
    for (var b = 0; b < 3; b++) {
      final yBase = h * (0.16 + b * 0.08);
      final path = Path()..moveTo(0, 0);
      for (double x = 0; x <= w + 16; x += 16) {
        final y = yBase + math.sin(x * 0.02 + t * 1.9 + b * 1.7) * 24;
        path.lineTo(x, y);
      }
      path
        ..lineTo(w, yBase + h * 0.26)
        ..lineTo(0, yBase + h * 0.26)
        ..close();
      canvas.drawPath(
        path,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset.zero,
            Offset(0, yBase + h * 0.24),
            [
              Colors.transparent,
              _colorAt(b).withValues(alpha: 0.28 * fade),
              Colors.transparent,
            ],
            const [0.0, 0.45, 1.0],
          ),
      );
    }
    final count = fx.particleCount;
    for (var i = 0; i < count; i++) {
      final cyc = (p * (0.65 + _drand(i, 1) * 0.55) + _drand(i, 2)) % 1.0;
      final x = w * _drand(i, 3) + math.sin(t * 1.7 + i) * 18;
      final y = -18 + cyc * (h + 36);
      final sz = 16 + _drand(i, 4) * 14;
      final op = math.sin(cyc * math.pi) * 0.92 * fade;
      _drawSpriteOrStar(canvas, Offset(x, y), sz, t * (i.isOdd ? 1.1 : -1.1), 1, op, i);
    }
  }

  void _paintSparkles(
    Canvas canvas,
    double w,
    double h,
    double p,
    double t,
    double fade,
  ) {
    final count = math.min(32, fx.particleCount);
    for (var i = 0; i < count; i++) {
      final fxX = w * _drand(i, 1) + math.sin(t * 2.5 + i) * 16;
      final fxY = h * (1.0 - ((_drand(i, 2) + p * 0.52) % 1.0));
      final sz = 10 + _drand(i, 3) * 12;
      _drawSpriteOrStar(canvas, Offset(fxX, fxY), sz, t * 2 + i, 1, 0.88 * fade, i);
    }
  }

  @override
  bool shouldRepaint(covariant DynamicEffectPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.heroImage != heroImage ||
      oldDelegate.particleImages.length != particleImages.length;
}

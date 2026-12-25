import '../../shared/widgets/star_shell.dart';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Locally cached gift atlas and shell. Only the illustrated area repaints during motion.
class EmeraldArt extends StatefulWidget {
  const EmeraldArt({
    super.key,
    required this.group,
    required this.sent,
    required this.clock,
  });
  final Animation<double> clock;
  final bool group, sent;

  @override
  State<EmeraldArt> createState() => _EmeraldArtState();
}

class _ArtLayer {
  _ArtLayer(this.asset, this.changed);
  final String asset;
  final VoidCallback changed;
  late final listener = ImageStreamListener((next, _) {
    image?.dispose();
    image = next;
    changed();
  });
  ImageStream? stream;
  ImageInfo? image;

  void resolve(BuildContext context) {
    final next = AssetImage(
      asset,
    ).resolve(createLocalImageConfiguration(context));
    if (next.key == stream?.key) return;
    stream?.removeListener(listener);
    stream = next..addListener(listener);
  }

  void dispose() {
    stream?.removeListener(listener);
    image?.dispose();
  }
}

class _EmeraldArtState extends State<EmeraldArt> {
  late final gift = _ArtLayer('assets/images/points/emerald.webp', refresh);
  late final shell = _ArtLayer(StarShell.asset, refresh);
  void refresh() => setState(() {});

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    gift.resolve(context);
    shell.resolve(context);
  }

  @override
  void dispose() {
    gift.dispose();
    shell.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRect(
    child: Stack(
      fit: StackFit.expand,
      children: [
        const RepaintBoundary(child: CustomPaint(painter: _Garden())),
        RepaintBoundary(
          child: CustomPaint(
            painter: _EmeraldPainter(
              gift.image?.image,
              shell.image?.image,
              widget.clock,
              widget.group,
              widget.sent,
            ),
          ),
        ),
      ],
    ),
  );
}

// Keep the foliage and reflected light out of the per-frame drawing work.
class _Garden extends CustomPainter {
  const _Garden();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final scale = math.min(size.width / 366, size.height / 175);
    final light = Rect.fromCenter(
      center: Offset(size.width * .5, size.height * .91),
      width: size.width * 1.3,
      height: size.height * .46,
    );
    canvas.save();
    canvas.translate(light.center.dx, light.center.dy);
    canvas.scale(light.width / 2, light.height / 2);
    const halo = Rect.fromLTRB(-1, -1, 1, 1);
    canvas.drawOval(
      halo,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xaaffffda), Color(0x00efffe2)],
        ).createShader(halo),
    );
    canvas.restore();

    canvas.save();
    canvas.translate(-6, size.height - 24 * scale);
    canvas.scale(scale);
    _sprig(canvas);
    canvas.restore();
    canvas.translate(size.width + 6, 29 * scale);
    canvas.scale(-scale, scale);
    canvas.rotate(.56);
    _sprig(canvas);
  }

  void _sprig(Canvas c) {
    c.drawPath(
      Path()
        ..moveTo(0, -5)
        ..quadraticBezierTo(28, 6, 70, 2),
      Paint()
        ..color = const Color(0xff829955)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    final leaf = Path()
      ..moveTo(0, 0)
      ..cubicTo(8, -11, 21, -9, 32, 0)
      ..cubicTo(20, -3, 12, 12, 0, 0);
    final vein = Path()
      ..moveTo(0, 0)
      ..quadraticBezierTo(15, -4, 31, 0);
    for (final (x, y, a, k) in [
      (8.0, -3.0, -1.7, 1.14),
      (11.0, -2.0, -.8, 1.2),
      (10.0, -2.0, .68, 1.15),
      (26.0, 1.0, .4, .8),
      (42.0, 2.0, -.55, 1.0),
      (56.0, 3.0, .4, 1.12),
      (65.0, 2.0, -.17, .7),
    ]) {
      c.save();
      c.translate(x, y);
      c.rotate(a);
      c.scale(k);
      c.drawPath(
        leaf,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xff609671), Color(0xffb5d875), Color(0xff398352)],
          ).createShader(leaf.getBounds()),
      );
      c.drawPath(
        vein,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .7
          ..color = const Color(0x8affffd2),
      );
      c.restore();
    }
    for (final (x, y, k) in [
      (50.0, 3.0, .53),
      (19.0, 4.0, .68),
      (32.0, -4.0, 1.0),
    ]) {
      c.save();
      c.translate(x, y);
      c.scale(k);
      const petal = Rect.fromLTRB(-4.3, -12, 4.3, 1);
      final paint = Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white, Color(0xfffffeed), Color(0xffe0cd91)],
        ).createShader(petal);
      for (int i = 0; i < 5; i++) {
        c.rotate(2 * math.pi / 5);
        c.drawOval(petal, paint);
        c.drawCircle(
          const Offset(0, -2),
          .95,
          Paint()..color = const Color(0xffedb233),
        );
      }
      c.restore();
    }
  }

  @override
  bool shouldRepaint(_Garden oldDelegate) => false;
}

class _EmeraldPainter extends CustomPainter {
  _EmeraldPainter(this.atlas, this.shell, this.clock, this.group, this.sent)
    : super(repaint: clock);

  final ui.Image? atlas, shell;
  final Animation<double> clock;
  final bool group, sent;

  // Crops in the 1254 x 1254 atlas, with transparent edge padding.
  static const lid = Rect.fromLTRB(35, 134, 598, 463);
  static const base = Rect.fromLTRB(654, 154, 1206, 468);
  static const pouch = Rect.fromLTRB(55, 625, 595, 1179);
  static const star = Rect.fromLTRB(670, 655, 1180, 1157);

  @override
  void paint(Canvas canvas, Size size) {
    final image = atlas;
    if (image == null || size.isEmpty) return;
    final scale = math.min(size.width / 348, size.height / 200);
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);
    final t = sent ? clock.value : 0.0;
    final phase = sent ? 0.0 : clock.value * math.pi * 6;
    final open = Curves.easeOutBack.transform((t / .58).clamp(0, 1));
    final paint = Paint()..filterQuality = FilterQuality.medium;
    void sprite(
      Rect src,
      double x,
      double y,
      double w, [
      double angle = 0,
      bool token = false,
    ]) {
      final source = token ? shell : image;
      if (source == null) return;
      if (token) {
        src = Rect.fromLTWH(
          0,
          0,
          source.width.toDouble(),
          source.height.toDouble(),
        );
        angle += .16 * math.sin(phase + x * .04);
      }
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(angle);
      canvas.drawImageRect(
        source,
        src,
        Rect.fromCenter(
          center: Offset.zero,
          width: w,
          height: w * src.height / src.width,
        ),
        paint,
      );
      canvas.restore();
    }

    final shadow = Rect.fromCenter(
      center: const Offset(0, 81),
      width: 154,
      height: 14,
    );
    canvas.drawOval(
      shadow,
      Paint()
        ..color = const Color(0x48306849)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    if (group) {
      sprite(pouch, 0, 13 - 6 * open, 141 + 5 * math.sin(t * math.pi));
      for (final (x, y, w) in [
        (-34.0, -62.0, 27.0),
        (0.0, -77.0, 34.0),
        (33.0, -59.0, 24.0),
      ]) {
        sprite(
          star,
          x + 2 * math.sin(phase),
          y + 5 * math.sin(phase + x * .05),
          w,
          0,
          true,
        );
      }
    } else {
      sprite(base, 0, 42, 148);
      sprite(star, 0, 55, 34, 0, true);
      sprite(lid, -37 * open, -10 - 32 * open, 156, -.19 * open);
    }
    for (final (x, y, w) in [
      (-115.0, -23.0, 26.0),
      (108.0, 43.0, 35.0),
      (86.0, -63.0, 19.0),
    ]) {
      sprite(star, x, y + 4 * math.cos(phase + x), w, 0, x == 108);
    }
    for (int i = 0; i < 11; i++) {
      final x = (i.isEven ? -1 : 1) * (79.0 + (i * 31) % 80);
      final y = -77.0 + (i * 53) % 151;
      final r = (3.7 + 2.6 * math.sin(phase * 2 + i * 2.4));
      final path = Path()
        ..moveTo(x, y - r * 1.4)
        ..quadraticBezierTo(x, y, x + r, y)
        ..quadraticBezierTo(x, y, x, y + r * 1.4)
        ..quadraticBezierTo(x, y, x - r, y)
        ..quadraticBezierTo(x, y, x, y - r * 1.4);
      canvas.drawPath(
        path,
        Paint()..color = i % 3 == 0 ? const Color(0xffffc14f) : Colors.white,
      );
    }
    if (!sent) return;
    final origin = Offset(0, group ? -40 : 8);
    canvas.drawCircle(
      origin,
      64,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(
              0xfffff4b0,
            ).withValues(alpha: math.sin(t * math.pi) * .95),
            const Color(0x00fff4b0),
          ],
        ).createShader(Rect.fromCircle(center: origin, radius: 64)),
    );
    for (int i = 0; i < 15; i++) {
      final p = ((t - .08 - i % 4 * .045) / .74).clamp(0.0, 1.0);
      if (p == 0 || p == 1) continue;
      final angle = -2.93 + (i * 7 % 15) * .19;
      final d = (95 + i % 5 * 16) * Curves.easeOut.transform(p);
      sprite(
        star,
        math.cos(angle) * d,
        origin.dy + math.sin(angle) * d * (group ? .55 : .85) + 79 * p * p,
        (12 + i % 4 * 5) * math.sin(p * math.pi),
        (i.isEven ? 1 : -1) * (p - .5) * 1.25,
        i % 3 != 0,
      );
    }
  }

  @override
  bool shouldRepaint(_EmeraldPainter old) =>
      old.atlas != atlas ||
      old.shell != shell ||
      old.group != group ||
      old.sent != sent;
}

part of 'drive.dart';

/// Small enamel emblems painted from the active suite, without network assets.
class _GuideEmblem extends CustomPainter {
  const _GuideEmblem(this.index, this.tint, this.dark);
  final int index;
  final Color tint;
  final bool dark;

  @override
  bool shouldRepaint(_GuideEmblem old) =>
      index != old.index || tint != old.tint || dark != old.dark;

  @override
  void paint(Canvas c, Size size) {
    final light = Color.lerp(tint, Colors.white, .72)!;
    final deep = Color.lerp(tint, Colors.black, .55)!;
    final glow = Color.lerp(tint, Colors.white, .28)!;
    final cream = Color.lerp(light, Colors.white, .8)!;
    final mid = Color.lerp(tint, deep, .3)!;
    c.translate(size.width / 2, size.height / 2);
    final area = Rect.fromCenter(
      center: Offset.zero,
      width: size.width,
      height: size.height,
    );
    c.drawRect(
      area,
      Paint()
        ..shader = RadialGradient(
          colors: [
            tint.withValues(alpha: dark ? .32 : .23),
            tint.withValues(alpha: 0),
          ],
          radius: .90,
        ).createShader(area),
    );
    // Engraved waves and a soft contact shadow below the floating object.
    for (int i = 0; i < 11; i++) {
      final y = 6.0 + i * 3;
      final x = area.right;
      c.drawPath(
        Path()
          ..moveTo(-x, y - 22)
          ..cubicTo(-x * .48, y + 45, x * .56, y - 58, x, y - 9),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .75
          ..color = tint.withValues(alpha: .13),
      );
    }
    c.drawOval(
      const Rect.fromLTWH(-39, 40, 78, 7),
      Paint()
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5)
        ..color = deep.withValues(alpha: dark ? .7 : .24),
    );
    for (final (x, y, r) in [
      (-66.0, -16.0, 7.0),
      (65.0, 11.0, 5.0),
      (51.0, -30.0, 4.0),
      (-80.0, 15.0, 2.5),
    ]) {
      c.save();
      c.translate(x, y);
      c.drawPath(
        Path()
          ..moveTo(0, -r * 1.3)
          ..quadraticBezierTo(0, 0, r, 0)
          ..quadraticBezierTo(0, 0, 0, r * 1.3)
          ..quadraticBezierTo(0, 0, -r, 0)
          ..quadraticBezierTo(0, 0, 0, -r * 1.3),
        Paint()..color = dark ? light : tint,
      );
      c.restore();
    }
    Shader glaze(Rect b, List<Color> colors) => LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: colors,
    ).createShader(b);
    Path box(double x, double y, double w, double h, double r) => Path()
      ..addRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)),
      );
    Path disk(double x, double y, double radius) =>
        Path()..addOval(Rect.fromCircle(center: Offset(x, y), radius: radius));
    void enamel(Path path, {bool silver = false, double depth = 4}) {
      final b = path.getBounds();
      c.drawPath(
        path.shift(Offset(0, depth)),
        Paint()
          ..shader = glaze(
            b,
            silver ? [glow, light, mid] : [mid, deep, tint, deep],
          ),
      );
      c.drawPath(
        path,
        Paint()
          ..shader = glaze(
            b,
            silver ? [cream, Colors.white, light] : [light, glow, tint, mid],
          ),
      );
      c.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3
          ..shader = glaze(b, [
            Colors.white,
            cream.withValues(alpha: .35),
            tint.withValues(alpha: .24),
          ]),
      );
      c.save();
      c.clipPath(path);
      c.drawOval(
        Rect.fromLTWH(
          b.left - b.width * .25,
          b.top - b.height * .5,
          b.width * 1.36,
          b.height * .97,
        ),
        Paint()..color = Colors.white.withValues(alpha: .14),
      );
      c.restore();
    }

    void check(double x, double y) {
      c.drawPath(
        Path()
          ..moveTo(x - 8, y)
          ..lineTo(x - 2, y + 6)
          ..lineTo(x + 9, y - 6),
        Paint()
          ..color = cream
          ..strokeWidth = 4.5
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..style = PaintingStyle.stroke,
      );
    }

    switch (index) {
      case 0:
        final shield = Path()
          ..moveTo(0, -44)
          ..quadraticBezierTo(16, -34, 36, -31)
          ..cubicTo(37, 3, 30, 24, 0, 38)
          ..cubicTo(-30, 24, -37, 3, -36, -31)
          ..quadraticBezierTo(-16, -34, 0, -44)
          ..close();
        enamel(shield, silver: true);
        c.save();
        c.scale(.84);
        enamel(shield, depth: 2);
        c.restore();
        c.drawPath(
          Path()
            ..moveTo(-10, -6)
            ..lineTo(-10, -13)
            ..cubicTo(-10, -28, 10, -28, 10, -13)
            ..lineTo(10, -6),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 5
            ..color = cream,
        );
        enamel(box(-16, -8, 32, 23, 6), silver: true, depth: 2);
        c.drawPath(
          disk(0, 1, 3.5)..addPath(box(-1.6, 2, 3.2, 7, 1), Offset.zero),
          Paint()..color = deep,
        );
      case 1:
        final cloud = Path()
          ..moveTo(-30, 24)
          ..cubicTo(-60, 23, -59, -13, -30, -14)
          ..cubicTo(-22, -47, 22, -47, 28, -15)
          ..cubicTo(57, -15, 58, 22, 31, 24)
          ..close();
        enamel(cloud);
        for (int i = 0; i < 2; i++) {
          enamel(box(-27, -10 + i * 15, 44, 11, 4), silver: true, depth: 1.8);
          c.drawPath(disk(-20, -4.5 + i * 15, 2), Paint()..color = mid);
        }
        enamel(disk(28, 17, 19), silver: true, depth: 2);
        enamel(disk(28, 17, 16), depth: 1);
        check(28, 17);
      case 2:
        enamel(box(-39, -39, 78, 74, 15), depth: 6);
        enamel(box(-32, -32, 64, 60, 10), silver: true, depth: 3);
        for (double y in [-21.0, 5.0]) {
          enamel(box(-36, y, 8, 14, 3), depth: 2);
        }
        enamel(disk(1, -3, 22), depth: 3);
        for (int i = 0; i < 8; i++) {
          c.save();
          c.translate(1, -3);
          c.rotate(i * pi / 4);
          c.drawPath(box(-1, -19, 2, 4, 1), Paint()..color = cream);
          c.restore();
        }
        enamel(disk(1, -4, 11), silver: true, depth: 2);
        c.drawPath(disk(1, -4, 4), Paint()..color = mid);
      case 3:
        c.rotate(-.76);
        final key = Path.combine(
          PathOperation.union,
          disk(-23, -3, 22),
          Path()
            ..moveTo(-6, -11)
            ..lineTo(39, -11)
            ..lineTo(46, -4)
            ..lineTo(46, 11)
            ..lineTo(35, 11)
            ..lineTo(35, 4)
            ..lineTo(27, 4)
            ..lineTo(27, 12)
            ..lineTo(16, 12)
            ..lineTo(16, 4)
            ..lineTo(-6, 4)
            ..close(),
        );
        final ring = Path.combine(
          PathOperation.difference,
          key,
          disk(-27, -3, 8),
        );
        enamel(ring, depth: 5);
        c.drawPath(
          box(0, -8, 39, 3, 1.5),
          Paint()..color = cream.withValues(alpha: .76),
        );
        c.drawArc(
          const Rect.fromLTWH(-41, -21, 36, 36),
          pi * .85,
          pi * .82,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..color = cream
            ..strokeWidth = 2.4
            ..strokeCap = StrokeCap.round,
        );
    }
  }
}

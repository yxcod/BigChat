part of 'circle.dart';

const _inks = [
  Color(0xff21364b),
  Color(0xffdb405c),
  Color(0xffed941a),
  Color(0xff11865f),
  Color(0xff207cca),
  Color(0xff8953bd),
];

const _truthBadgeColors = <Color>[
  Color(0xFFF43F5E),
  Color(0xFFEC4899),
  Color(0xFFA855F7),
  Color(0xFF6366F1),
  Color(0xFF3B82F6),
  Color(0xFF10B981),
  Color(0xFFF59E0B),
  Color(0xFFEF4444),
  Color(0xFF06B6D4),
  Color(0xFF8B5CF6),
  Color(0xFFFB923C),
  Color(0xFFD946EF),
];

Color _truthCardColor(int index) =>
    _truthBadgeColors[index % _truthBadgeColors.length];

class _TruthDeckPreview extends StatelessWidget {
  const _TruthDeckPreview({
    required this.mode,
    required this.options,
    required this.previewIndex,
    this.onTapCard,
  });

  final String mode;
  final List<String> options;
  final int previewIndex;
  final VoidCallback? onTapCard;

  @override
  Widget build(BuildContext context) {
    final p = JadeGlassPalette.of(context);
    final isDare = mode == '大冒险';
    final grad = isDare
        ? const [Color(0xFFF59E0B), Color(0xFFF97316), Color(0xFFE11D48)]
        : const [Color(0xFFE11D48), Color(0xFFC026D3), Color(0xFF7C3AED)];
    final backLeft = isDare
        ? const [Color(0xFFFDE68A), Color(0xFFFDBA74)]
        : const [Color(0xFFFBCFE8), Color(0xFFDDD6FE)];
    final backRight = isDare
        ? const [Color(0xFFFED7AA), Color(0xFFFDA4AF)]
        : const [Color(0xFFFDA4AF), Color(0xFFC4B5FD)];
    final count = options.length;
    final safeIdx = count == 0 ? 0 : previewIndex % count;
    final snippet = count > 0 ? options[safeIdx] : '';

    return SizedBox(
      height: 122,
      child: Center(
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            if (count >= 2)
              Transform.translate(
                offset: const Offset(-10, 4),
                child: Transform.rotate(
                  angle: -0.09,
                  child: Container(
                    width: 224,
                    height: 92,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      gradient: LinearGradient(colors: backLeft),
                      boxShadow: [
                        BoxShadow(
                          color: grad.first.withValues(
                            alpha: p.isDark ? 0.22 : 0.12,
                          ),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            if (count >= 1)
              Transform.translate(
                offset: const Offset(10, 3),
                child: Transform.rotate(
                  angle: 0.08,
                  child: Container(
                    width: 224,
                    height: 92,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      gradient: LinearGradient(colors: backRight),
                    ),
                  ),
                ),
              ),
            Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                key: const ValueKey('truth_deck_card'),
                borderRadius: BorderRadius.circular(18),
                onTap: count > 1 ? onTapCard : null,
                child: Ink(
                  width: 248,
                  height: 102,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    gradient: count > 0
                        ? LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: grad,
                          )
                        : null,
                    color: count > 0 ? null : p.softChipBg,
                    border: Border.all(
                      color: count > 0
                          ? Colors.white.withValues(alpha: 0.42)
                          : p.softChipBorder,
                      width: 1.2,
                    ),
                    boxShadow: count > 0
                        ? [
                            BoxShadow(
                              color: grad[1].withValues(
                                alpha: p.isDark ? 0.40 : 0.30,
                              ),
                              blurRadius: 18,
                              offset: const Offset(0, 8),
                            ),
                          ]
                        : null,
                  ),
                  child: Stack(
                    children: [
                      if (count > 0)
                        Positioned(
                          right: -20,
                          top: -20,
                          child: Container(
                            width: 82,
                            height: 82,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: RadialGradient(
                                colors: [
                                  Colors.white.withValues(alpha: 0.30),
                                  Colors.white.withValues(alpha: 0),
                                ],
                              ),
                            ),
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
                        child: count > 0
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          isDare
                                              ? '⚡ DARE CARD'
                                              : '✦ TRUTH CARD',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: Colors.white.withValues(
                                              alpha: 0.92,
                                            ),
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 0.6,
                                          ),
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(
                                            alpha: 0.20,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
                                        ),
                                        child: Text(
                                          '随机抽 1 张',
                                          style: TextStyle(
                                            color: Colors.white.withValues(
                                              alpha: 0.96,
                                            ),
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  Text(
                                    '「$snippet」',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      height: 1.34,
                                      shadows: [
                                        Shadow(
                                          color: Color(0x40000000),
                                          blurRadius: 4,
                                          offset: Offset(0, 1),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              )
                            : Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.style_outlined,
                                      color: p.textSecondary,
                                      size: 22,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '请至少添加 2 张$mode牌',
                                      style: TextStyle(
                                        color: p.textSecondary,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Board extends StatefulWidget {
  const _Board(this.lines, {this.color});
  final List<List<int>> lines;
  final int? color;
  @override
  State<_Board> createState() => _BoardState();
}

class _BoardState extends State<_Board> {
  int count = 0;
  List<int>? active;
  void point(Offset p, Size size, {bool start = false}) {
    final lines = widget.lines;
    if (start) {
      active = null;
      count = lines.fold(0, (n, l) => n + l.length);
    }
    if (count > 7995 || start && lines.length >= 150) {
      if (start) _toast(context, '画板已满，请撤销部分笔画');
      return;
    }
    final x = (p.dx / size.width * 1000).round().clamp(0, 1000);
    final y = (p.dy / size.height * 1000).round().clamp(0, 1000);
    if (start) {
      active = [widget.color!, x, y];
      lines.add(active!);
      count += 3;
    }
    final path = active;
    if (path == null) return;
    if (!start &&
        (x - path[path.length - 2]).abs() + (y - path.last).abs() < 5) {
      return;
    }
    setState(() {
      path.addAll([x, y]);
      count += 2;
    });
  }

  @override
  Widget build(BuildContext c) {
    final p = JadeGlassPalette.of(c);
    final accent = ShopSkin.of(c).spec.accent(p.isDark);
    return AspectRatio(
      aspectRatio: 1.25,
      child: LayoutBuilder(
        builder: (c, b) {
          final paint = Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: accent.withValues(alpha: p.isDark ? 0.36 : 0.22),
                width: 1.4,
              ),
              boxShadow: [
                BoxShadow(
                  color: accent.withValues(alpha: p.isDark ? 0.14 : 0.08),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16.5),
              child: CustomPaint(
                painter: _Paper(widget.lines),
                child: const SizedBox.expand(),
              ),
            ),
          );
          if (widget.color == null) return paint;
          return GestureDetector(
            onPanStart: (e) => point(e.localPosition, b.biggest, start: true),
            onPanUpdate: (e) => point(e.localPosition, b.biggest),
            onTapUp: (e) => point(e.localPosition, b.biggest, start: true),
            child: paint,
          );
        },
      ),
    );
  }
}

class _Paper extends CustomPainter {
  _Paper(this.lines);
  final List<List<int>> lines;
  @override
  bool shouldRepaint(_Paper old) => true;
  @override
  void paint(Canvas c, Size s) {
    final bounds = Offset.zero & s;
    c.drawRect(
      bounds,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white, Color(0xffedf2f8)],
        ).createShader(bounds),
    );
    final pen = Paint()..color = const Color(0x1543779a);
    for (double x = 10; x < s.width; x += 16) {
      for (double y = 10; y < s.height; y += 16) {
        c.drawCircle(Offset(x, y), .8, pen);
      }
    }
    for (final l in lines) {
      final path = Path()
        ..moveTo(l[1] * s.width / 1000, l[2] * s.height / 1000);
      for (int i = 3; i < l.length; i += 2) {
        path.lineTo(l[i] * s.width / 1000, l[i + 1] * s.height / 1000);
      }
      c.drawPath(
        path,
        pen
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = s.width * .014
          ..color = _inks[l[0]],
      );
      if (l.length == 5) {
        c.drawCircle(
          Offset(l[1] * s.width / 1000, l[2] * s.height / 1000),
          s.width * .007,
          pen..style = PaintingStyle.fill,
        );
      }
    }
  }
}

class _Game extends StatelessWidget {
  const _Game(this.v);
  final Data v;
  @override
  Widget build(BuildContext c) {
    final k = v['kind'];
    if (k == 'draw') {
      return _Board([for (final l in v['lines']) (l as List).cast<int>()]);
    }
    final spec = ShopSkin.of(c).spec;
    final wheel = k == 'wheel', truth = k == 'truth';
    final List options = v['options'] ?? [];
    final result = v['result'] as int;
    final p = JadeGlassPalette.of(c);
    return Column(
      children: [
        if (truth)
          Text(
            v['mode'],
            style: TextStyle(color: p.accentIcon, fontWeight: FontWeight.bold),
          ),
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: v['preview'] == true || MediaQuery.disableAnimationsOf(c)
              ? Duration.zero
              : Duration(milliseconds: wheel ? 2100 : 1050),
          curve: Curves.easeOutCubic,
          builder: (c, t, child) => Column(
            children: [
              AspectRatio(
                aspectRatio: wheel ? 1.28 : 1.9,
                child: CustomPaint(
                  painter: _Prize(
                    k,
                    result,
                    options.length,
                    t,
                    spec.accentLight,
                    spec.accentEndLight,
                    Theme.of(c).textTheme.titleMedium!.fontFamily,
                  ),
                ),
              ),
              if (v['preview'] != true)
                AnimatedOpacity(
                  duration: const Duration(milliseconds: 160),
                  opacity: t >= 1 ? 1 : 0,
                  child: child,
                ),
            ],
          ),
          child: Column(
            children: [
              if (v['preview'] != true)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    v['title'],
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 21,
                      color: p.textPrimary,
                    ),
                  ),
                ),
              if (options.isNotEmpty)
                Wrap(
                  spacing: 7,
                  runSpacing: 6,
                  children: [
                    for (final (i, o) in options.indexed)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: i == result ? p.emeraldTileBg : p.softChipBg,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: i == result
                                ? p.accentIcon
                                : p.softChipBorder,
                          ),
                        ),
                        child: Text(
                          '${i + 1} · $o',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: i == result
                                ? FontWeight.bold
                                : FontWeight.normal,
                            color: p.textPrimary,
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Prize extends CustomPainter {
  _Prize(this.kind, this.result, this.n, this.t, this.a, this.b, this.family);
  final String? family;
  final String kind;
  final int n, result;
  final double t;
  final Color a, b;
  @override
  bool shouldRepaint(_Prize old) =>
      old.t != t ||
      old.family != family ||
      old.result != result ||
      old.kind != kind ||
      old.a != a ||
      old.b != b ||
      old.n != n;
  @override
  void paint(Canvas c, Size s) {
    const pi = math.pi;
    final deep = Color.lerp(a, Colors.black, .53)!,
        light = Color.lerp(a, Colors.white, .78)!;
    const gold = Color(0xffffcd6a), ivory = Color(0xfffff4ce);
    c.translate(s.width / 2, s.height / 2);
    c.scale(s.shortestSide / 240);
    Paint enamel(Rect r, List<Color> colors) => Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: colors,
      ).createShader(r);
    Rect disc(double r) => Rect.fromCircle(center: Offset.zero, radius: r);
    void coin(double radius, List<Color> colors) =>
        c.drawCircle(Offset.zero, radius, enamel(disc(radius), colors));
    void star(double x, double y, double size, Color tint) {
      c.drawPath(
        Path()
          ..moveTo(x, y - size)
          ..quadraticBezierTo(x, y, x + size * .7, y)
          ..quadraticBezierTo(x, y, x, y + size)
          ..quadraticBezierTo(x, y, x - size * .7, y)
          ..quadraticBezierTo(x, y, x, y - size),
        Paint()..color = tint,
      );
    }

    c.drawCircle(
      Offset.zero,
      118,
      Paint()
        ..shader = RadialGradient(
          colors: [a.withValues(alpha: .40), a.withValues(alpha: 0)],
        ).createShader(disc(118)),
    );
    c.drawOval(
      Rect.fromCenter(center: const Offset(0, 92), width: 155, height: 15),
      Paint()
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7)
        ..color = deep.withValues(alpha: .34),
    );
    for (int i = 0; i < 18; i++) {
      final x = (92 + 28 * t) * math.cos(i * 2.4),
          y = (78 + 18 * t) * math.sin(i * 2.4);
      star(x, y, 3 + i % 7 + (1 - t) * 5, i.isEven ? gold : b);
    }
    if (kind == 'wheel') {
      c.save();
      c.translate(0, 5);
      coin(100, [deep, a, deep]);
      c.restore();
      coin(100, [ivory, gold, const Color(0xffb66a20), ivory]);
      coin(96, [deep, a, deep]);
      final step = 2 * pi / n;
      c.save();
      c.rotate((t - 1) * pi * 8 - result * step);
      for (int i = 0; i < n; i++) {
        final wedge = disc(87);
        c.drawArc(
          wedge,
          -pi / 2 - step / 2,
          step,
          true,
          enamel(
            wedge,
            i == result && t > .995
                ? [ivory, gold, ivory]
                : n.isOdd && i == n - 1
                ? [b, deep, a]
                : i.isEven
                ? [light, Colors.white, light]
                : [a, deep, b],
          ),
        );
        c.drawLine(
          Offset.zero,
          Offset(-87 * math.sin(step / 2), -87 * math.cos(step / 2)),
          Paint()
            ..color = ivory.withValues(alpha: .75)
            ..strokeWidth = 1.3,
        );
        final txt = TextPainter(
          text: TextSpan(
            text: '${i + 1}',
            style: TextStyle(
              fontFamily: family,
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color:
                  (i == result && t > .995) ||
                      (i.isEven && !(n.isOdd && i == n - 1))
                  ? deep
                  : Colors.white,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        txt.paint(c, Offset(-txt.width / 2, -60 - txt.height / 2));
        txt.dispose();
        c.rotate(step);
      }
      for (int i = 0; i < 32; i++) {
        c.drawCircle(
          const Offset(0, -92),
          2,
          Paint()..color = i.isEven ? gold : ivory,
        );
        c.rotate(pi / 16);
      }
      c.restore();
      coin(23, [ivory, gold, ivory]);
      coin(18, [a, deep]);
      star(0, 0, 14, ivory);
      c.drawPath(
        Path()
          ..moveTo(-12, -109)
          ..lineTo(0, -78)
          ..lineTo(12, -109)
          ..close(),
        enamel(const Rect.fromLTWH(-12, -109, 24, 31), [
          ivory,
          gold,
          const Color(0xffc56617),
        ]),
      );
    } else {
      c.rotate((t - 1) * pi * 4 - .13);
      c.scale(.65 + .35 * t);
      final dice = kind == 'dice';
      final face = t < .97 ? ((t * 14).floor() % 6 + 1) : result;
      final rect = Rect.fromCenter(
        center: Offset.zero,
        width: dice ? 130 : 116,
        height: dice ? 130 : 158,
      );
      final rr = RRect.fromRectAndRadius(rect, Radius.circular(dice ? 28 : 15));
      for (int i = 10; i >= 0; i--) {
        c.drawRRect(
          rr.shift(Offset(-i * .4, i.toDouble())),
          enamel(
            rect,
            i == 0 ? [Colors.white, light, Colors.white] : [deep, a, b, deep],
          ),
        );
      }
      c.drawRRect(
        rr.deflate(3),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Colors.white,
      );
      if (dice) {
        for (final point in [
          if (face.isOdd) Offset.zero,
          if (face >= 2) ...[const Offset(-34, -34), const Offset(34, 34)],
          if (face >= 4) ...[const Offset(-34, 34), const Offset(34, -34)],
          if (face == 6) ...[const Offset(-34, 0), const Offset(34, 0)],
        ]) {
          c.drawCircle(
            point + const Offset(0, 2),
            13,
            Paint()..color = Colors.white,
          );
          c.drawCircle(
            point,
            12,
            enamel(Rect.fromCircle(center: point, radius: 12), [deep, a, b]),
          );
        }
      } else {
        c.drawRRect(rr.deflate(6), enamel(rect, [a, deep, b]));
        for (int i = 0; i < 15; i++) {
          c.drawRRect(
            rr.deflate(10 + i * 2),
            Paint()
              ..color = ivory.withValues(alpha: .13)
              ..style = PaintingStyle.stroke,
          );
        }
        coin(34, [ivory, gold, ivory]);
        coin(30, [deep, a]);
        star(0, 0, 24, ivory);
        star(-35, -52, 10, gold);
        star(35, 52, 10, gold);
      }
    }
  }
}

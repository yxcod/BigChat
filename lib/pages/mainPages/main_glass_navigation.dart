import 'package:flutter_base/features/star_shop/skin.dart';
import 'package:flutter_base/features/star_shop/themed_icons.dart';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../app/theme/android_display_polish.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme_context.dart';

const _labels = ['聊天', '好友', '星广场', '我的'];

class MainGlassNavigation extends StatefulWidget {
  const MainGlassNavigation({
    super.key,
    required this.currentIndex,
    required this.unreadCount,
    required this.hasNewMoments,
    this.squareUnread = 0,
    required this.onSelected,
  }) : assert(currentIndex >= 0 && currentIndex < 4);

  final int currentIndex;
  final int unreadCount;
  final bool hasNewMoments;
  final int squareUnread;
  final ValueChanged<int> onSelected;

  @override
  State<MainGlassNavigation> createState() => _MainGlassNavigationState();
}

class _MainGlassNavigationState extends State<MainGlassNavigation>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(vsync: this, value: 1);
  late double _from = widget.currentIndex.toDouble();
  late double _to = _from;
  bool _reducedMotion = false;
  bool _dragging = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reducedMotion = MediaQuery.disableAnimationsOf(context);
    if (_reducedMotion) _motion.value = 1;
  }

  @override
  void didUpdateWidget(MainGlassNavigation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentIndex != widget.currentIndex) _moveToSelection();
  }

  void _moveToSelection() {
    // 连点时从当前画面接续，避免先跳到上一个目标。
    _from = _LensPainter.position(_from, _to, _motion.value);
    _to = widget.currentIndex.toDouble();
    if (_reducedMotion) {
      _motion.value = 1;
      return;
    }
    _motion.duration = Duration(
      milliseconds: (_from - _to).abs() > 1.1 ? 470 : 420,
    );
    _motion.forward(from: 0);
  }

  void _drag(double position) {
    _dragging = true;
    _motion.value = 1;
    setState(() => _from = _to = position.clamp(0.0, 3.0));
  }

  void _release({bool cancel = false}) {
    if (!_dragging) return;
    _dragging = false;
    final index = cancel ? widget.currentIndex : _to.round();
    if (index == widget.currentIndex) {
      setState(_moveToSelection);
    } else {
      widget.onSelected(index);
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDarkMode;
    final surface = context.appSurface;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final border = BorderRadius.circular(40);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            surface.withValues(alpha: 0),
            surface.withValues(alpha: .32),
            surface,
          ],
          stops: const [0, .62, 1],
        ),
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(14, 8, 14, 12),
        child: Center(
          heightFactor: 1,
          child: Container(
            height: 68,
            constraints: const BoxConstraints(maxWidth: 500),
            decoration: BoxDecoration(
              borderRadius: border,
              boxShadow: [
                BoxShadow(
                  color: AndroidDisplayPolish.softenShadow(
                    dark ? const Color(0x57000000) : const Color(0x24243E35),
                  ),
                  blurRadius: 19,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: border,
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: border,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: dark ? .18 : .88),
                      width: AndroidDisplayPolish.hairlineBorderWidth(),
                    ),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        surface.withValues(alpha: .81),
                        surface.withValues(alpha: dark ? .65 : .55),
                        surface.withValues(alpha: .83),
                      ],
                    ),
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final step = constraints.maxWidth / _labels.length;
                      void track(Offset position) {
                        final x = position.dx / step - .5;
                        _drag(rtl ? 3 - x : x);
                      }

                      // 已赢得手势的拖动被系统中断时，Flutter 仍可能派发 dragEnd。
                      return Listener(
                        onPointerCancel: (_) => _release(cancel: true),
                        child: GestureDetector(
                          onHorizontalDragStart: (event) =>
                              track(event.localPosition),
                          onHorizontalDragUpdate: (event) =>
                              track(event.localPosition),
                          onHorizontalDragEnd: (_) => _release(),
                          onHorizontalDragCancel: () => _release(cancel: true),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              RepaintBoundary(
                                child: CustomPaint(
                                  painter: _LensPainter(
                                    _motion,
                                    _from,
                                    _to,
                                    dark,
                                    rtl,
                                    ShopSkin.of(context).suite,
                                  ),
                                ),
                              ),
                              Row(
                                children: [
                                  for (var i = 0; i < _labels.length; i++)
                                    Expanded(child: _tab(context, i)),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tab(BuildContext context, int index) {
    final selected = index == widget.currentIndex;
    final count = index == 0
        ? widget.unreadCount
        : index == 2
        ? widget.squareUnread
        : 0;
    final dot = index == 3 && widget.hasNewMoments;
    final color = selected && ShopSkin.of(context).suite != 0
        ? Theme.of(context).colorScheme.primary
        : selected
        ? (context.isDarkMode
              ? const Color(0xFF63EEAC)
              : const Color(0xFF00854B))
        : context.appTextSecondary;
    final hint = count > 0
        ? '，$count 条未读消息'
        : dot
        ? '，有新动态'
        : '';
    void select() => widget.onSelected(index);
    return Semantics(
      label: _labels[index] + hint,
      button: true,
      selected: selected,
      onTap: select,
      excludeSemantics: true,
      child: InkWell(
        key: ValueKey('main_tab_$index'),
        onTap: select,
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                if (index == 2)
                  Icon(
                    selected
                        ? Icons.auto_awesome_rounded
                        : Icons.auto_awesome_outlined,
                    size: 25,
                    color: color,
                  )
                else if (ShopSkin.of(context).suite != 0)
                  ShopThemedIcon(
                    kind: const [
                      ShopThemedIconKind.chat,
                      ShopThemedIconKind.friends,
                      ShopThemedIconKind.profile,
                      ShopThemedIconKind.profile,
                    ][index],
                    fallback: Icons.circle,
                    size: 25,
                    color: color,
                    active: selected,
                  )
                else
                  CustomPaint(
                    size: const Size(25, 25),
                    painter: _TabGlyph(index, selected, color),
                  ),
                if (count > 0 || dot)
                  Positioned(
                    left: dot ? 22 : 14,
                    top: -4,
                    child: Container(
                      key: ValueKey(
                        dot
                            ? 'main_moment_unread_dot'
                            : index == 2
                            ? 'square_unread_badge'
                            : 'main_chat_unread_badge',
                      ),
                      constraints: BoxConstraints(minWidth: dot ? 10 : 20),
                      height: dot ? 10 : 20,
                      padding: EdgeInsets.symmetric(horizontal: dot ? 0 : 4),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.danger,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: context.appSurface,
                          width: 1.5,
                        ),
                      ),
                      child: dot
                          ? null
                          : ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 22),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  count > 99 ? '99+' : '$count',
                                  textScaler: TextScaler.noScaling,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    height: 1,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              _labels[index],
              maxLines: 1,
              textScaler: MediaQuery.textScalerOf(
                context,
              ).clamp(maxScaleFactor: 1.5),
              style: TextStyle(
                color: color,
                fontSize: 12,
                height: 1.33,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// 位置以单个入口的宽度为单位，横竖屏切换不改变动画进度。
class _LensPainter extends CustomPainter {
  _LensPainter(this.motion, this.from, this.to, this.dark, this.rtl, this.suite)
    : super(repaint: motion);

  final Animation<double> motion;
  final double from, to;
  final bool dark, rtl;
  final int suite;

  static double position(double from, double to, double t) {
    final phase = ((t - .08) / .56).clamp(0.0, 1.0);
    return from + (to - from) * Curves.easeInOut.transform(phase);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final step = size.width / _labels.length;
    final t = motion.value;
    Offset center(double value) =>
        Offset(((rtl ? 3 - value : value) + .5) * step, size.height / 2);
    final mid = center(position(from, to, t));
    final width = step - 10;
    const height = 58.0;
    double wave(double start, double span) =>
        math.sin(math.pi * ((t - start) / span).clamp(0.0, 1.0));
    final stretch = wave(.05, .57) * .24;
    final settle = wave(.4, .6) * .12;
    final rect = Rect.fromCenter(
      center: mid,
      width: math.min(
        width * (1 + stretch + settle),
        2 * math.min(mid.dx, size.width - mid.dx) - 2,
      ),
      height: height * (1 - stretch * .24 - settle),
    );
    final lens = RRect.fromRectAndRadius(
      rect,
      Radius.circular(rect.height / 2),
    );
    final spec = ShopSkin.suiteSpec(suite);
    final mint = suite != 0
        ? Color.lerp(spec.lightBg, spec.accentLight, dark ? .78 : .18)!
        : dark
        ? const Color(0xFF12593F)
        : const Color(0xFFC7F4DD);
    final shine = Colors.white.withValues(alpha: dark ? .40 : .94);
    final edge = suite != 0
        ? spec.highlight
        : dark
        ? const Color(0xAC398C70)
        : const Color(0xD4EEFFF6);
    canvas.drawRRect(
      lens,
      Paint()
        ..shader = LinearGradient(
          begin: const Alignment(-.05, -1),
          end: const Alignment(.05, 1),
          colors: [
            edge,
            mint.withValues(alpha: .91),
            mint.withValues(alpha: .68),
            mint,
            edge,
          ],
          stops: const [0, .1, .43, .86, 1],
        ).createShader(rect),
    );
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8
      ..color = dark ? const Color(0x669EF5C9) : const Color(0x8881BCA5);
    canvas.drawRRect(lens, stroke);
    stroke
      ..strokeCap = StrokeCap.round
      ..color = shine
      ..strokeWidth = 1.6;
    final radius = rect.height / 2;
    for (final side in [-1, 1]) {
      final end = mid.translate(side * (rect.width / 2 - radius), 0);
      canvas.drawArc(
        Rect.fromCircle(center: end, radius: radius - 2.6),
        side == 1 ? -1.55 : 1.59,
        1.23,
        false,
        stroke,
      );
    }

    void ripple(double at, double phase) {
      if (phase <= 0 || phase >= 1) return;
      stroke
        ..strokeWidth = 2.2 - phase * 1.7
        ..color = (suite != 0 ? spec.accentLight : AppColors.primary)
            .withValues(alpha: math.sin(phase * math.pi) * .60);
      canvas.drawOval(
        Rect.fromCenter(
          center: center(at),
          width: width * (.68 + .61 * phase),
          height: height * (.72 + .8 * phase),
        ),
        stroke,
      );
    }

    ripple(from, t / .5);
    ripple(to, (t - .38) / .62);
  }

  @override
  bool shouldRepaint(_LensPainter old) =>
      old.from != from ||
      old.to != to ||
      old.dark != dark ||
      old.rtl != rtl ||
      old.suite != suite;
}

class _TabGlyph extends CustomPainter {
  const _TabGlyph(this.index, this.selected, this.color);
  final int index;
  final bool selected;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final pen = Paint()
      ..color = color
      ..style = selected ? PaintingStyle.fill : PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    if (index == 0) {
      final bubble = Path()
        ..moveTo(3.6, 21.2)
        ..lineTo(4.7, 17)
        ..cubicTo(-.4, 11.4, 3.9, 3, 12, 3)
        ..cubicTo(17.7, 3, 21.8, 6.8, 21.8, 11.6)
        ..cubicTo(21.8, 17.8, 15.3, 21.8, 8.6, 19.7)
        ..close();
      canvas.drawPath(bubble, pen);
      if (selected) {
        pen.color = Colors.white;
        for (final x in [8.0, 12.0, 16.0]) {
          canvas.drawCircle(Offset(x, 12), 1.2, pen);
        }
      }
      return;
    }
    final pair = index == 1;
    final x = pair ? 9.0 : 12.0;
    final half = pair ? 7.2 : 8.6;
    canvas.drawCircle(
      Offset(x, 7.5),
      (pair ? 4 : 4.4) + (selected ? .7 : 0),
      pen,
    );
    canvas.drawPath(
      Path()
        ..moveTo(x - half, 20.5)
        ..cubicTo(x - half, 12, x + half, 12, x + half, 20.5)
        ..close(),
      pen,
    );
    if (pair) {
      pen.style = PaintingStyle.stroke;
      if (selected) pen.strokeWidth = 2.6;
      canvas.drawPath(
        Path()
          ..moveTo(15.8, 4)
          ..quadraticBezierTo(21.5, 7.6, 15.8, 11.4)
          ..moveTo(17.7, 14.4)
          ..quadraticBezierTo(22, 16, 22, 20.5)
          ..lineTo(19.5, 20.5),
        pen,
      );
    }
  }

  @override
  bool shouldRepaint(_TabGlyph old) =>
      old.index != index || old.selected != selected || old.color != color;
}

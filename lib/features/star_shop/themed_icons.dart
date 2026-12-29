import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'skin.dart';
import 'theme_pack_manager.dart';

/// Semantic slots for themed bespoke icons across the app.
///
/// Default theme (`suite == 0`) always renders the untouched original icon.
/// Paid/custom theme suites (`suite >= 1`) render bespoke duotone vector artwork
/// tailored to each suite's visual motif (ocean, cosmic, sakura, and any future
/// suites added to [ShopSkin.suites]).
enum ShopThemedIconKind {
  chat,
  friends,
  profile,
  shop,
  space,
  nearby,
  games,
  settings,
  about,
  newFriend,
  addFriend,
  groups,
  outfit,
  emoji,
  camera,
  send,
  videoCall,
  mic,
  plus,
  groupMenu,
  tools,
}

/// Renders either the original [fallback] icon (when default theme is active)
/// or a crisp duotone bespoke vector glyph matching the active [ShopSkin] suite.
class ShopThemedIcon extends StatelessWidget {
  const ShopThemedIcon({
    super.key,
    required this.kind,
    required this.fallback,
    this.size = 22,
    this.color,
    this.active = true,
    this.onSolidBackground = false,
    this.suiteOverride,
  });

  final ShopThemedIconKind kind;
  final IconData fallback;
  final double size;
  final Color? color;
  final bool active;
  final bool onSolidBackground;
  final int? suiteOverride;

  @override
  Widget build(BuildContext context) {
    final suite = suiteOverride ?? ShopSkin.of(context).suite;
    if (suite <= 0) {
      return Icon(fallback, size: size, color: color);
    }
    final customIcon = ThemePackManager.instance.iconFile(suite, kind.name);
    if (customIcon != null) {
      return SizedBox.square(
        dimension: size,
        child: Image.file(
          customIcon,
          width: size,
          height: size,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
        ),
      );
    }
    final dark = Theme.of(context).brightness == Brightness.dark;
    final spec = ShopSkin.suiteSpec(suite);
    final primary = color ?? spec.accent(dark);
    final secondary = onSolidBackground
        ? primary.withValues(alpha: 0.34)
        : (active
              ? spec.highlight.withValues(alpha: dark ? 0.38 : 0.56)
              : primary.withValues(alpha: 0.16));
    final highlight = onSolidBackground
        ? const Color(0xFFFFF7CC)
        : spec.iconPack == 1
        ? const Color(0xFFFFE7A3)
        : spec.iconPack == 2
        ? const Color(0xFFFDE68A)
        : spec.iconPack == 3
        ? const Color(0xFFFFF4C7)
        : spec.highlight;

    return RepaintBoundary(
      child: CustomPaint(
        size: Size.square(size),
        painter: _ShopThemedIconPainter(
          suite: spec.iconPack,
          kind: kind,
          primary: primary,
          secondary: secondary,
          highlight: highlight,
          active: active,
        ),
      ),
    );
  }
}

class _ShopThemedIconPainter extends CustomPainter {
  const _ShopThemedIconPainter({
    required this.suite,
    required this.kind,
    required this.primary,
    required this.secondary,
    required this.highlight,
    required this.active,
  });

  final int suite;
  final ShopThemedIconKind kind;
  final Color primary;
  final Color secondary;
  final Color highlight;
  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide / 24.0;
    canvas.save();
    canvas.scale(s, s);

    final stroke = Paint()
      ..color = primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = active ? 1.9 : 1.75
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final thinStroke = Paint()
      ..color = primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.45
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final fillSoft = Paint()
      ..color = secondary
      ..style = PaintingStyle.fill;

    final fillPrimary = Paint()
      ..color = primary
      ..style = PaintingStyle.fill;

    final fillHi = Paint()
      ..color = active ? highlight : primary.withValues(alpha: 0.42)
      ..style = PaintingStyle.fill;

    final strokeHi = Paint()
      ..color = active ? highlight : primary.withValues(alpha: 0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.45
      ..strokeCap = StrokeCap.round;

    switch (suite) {
      case 1:
        _paintWhale(
          canvas,
          stroke,
          thinStroke,
          fillSoft,
          fillPrimary,
          fillHi,
          strokeHi,
        );
      case 2:
        _paintNebula(
          canvas,
          stroke,
          thinStroke,
          fillSoft,
          fillPrimary,
          fillHi,
          strokeHi,
        );
      case 3:
        _paintSakura(
          canvas,
          stroke,
          thinStroke,
          fillSoft,
          fillPrimary,
          fillHi,
          strokeHi,
        );
      case 6:
        _paintForest(
          canvas,
          stroke,
          thinStroke,
          fillSoft,
          fillPrimary,
          fillHi,
          strokeHi,
        );
      case 7:
        _paintYouthful(
          canvas,
          stroke,
          thinStroke,
          fillSoft,
          fillPrimary,
          fillHi,
          strokeHi,
        );
      default:
        // Suites 4 (苍穹跃迁) & 5 (星海晨曦): futuristic space icon pack.
        _paintSpace(
          canvas,
          stroke,
          thinStroke,
          fillSoft,
          fillPrimary,
          fillHi,
          strokeHi,
        );
    }

    canvas.restore();
  }

  // ==================== Suite 1: 浅海鲸歌 ====================
  void _paintWhale(
    Canvas c,
    Paint stroke,
    Paint thin,
    Paint soft,
    Paint solid,
    Paint hi,
    Paint hiStroke,
  ) {
    switch (kind) {
      case ShopThemedIconKind.chat:
        final bubble = Path()
          ..moveTo(4.5, 11.8)
          ..cubicTo(4.5, 8.0, 7.9, 5.0, 12.0, 5.0)
          ..cubicTo(16.1, 5.0, 19.5, 8.0, 19.5, 11.8)
          ..cubicTo(19.5, 15.5, 16.1, 18.4, 12.0, 18.4)
          ..cubicTo(11.0, 18.4, 10.0, 18.2, 9.1, 17.9)
          ..lineTo(5.6, 19.5)
          ..lineTo(6.5, 16.7)
          ..cubicTo(5.2, 15.4, 4.5, 13.7, 4.5, 11.8)
          ..close();
        c.drawPath(bubble, soft);
        c.drawPath(bubble, stroke);
        final wave = Path()
          ..moveTo(8.0, 12.6)
          ..quadraticBezierTo(9.6, 11.2, 11.2, 12.6)
          ..quadraticBezierTo(12.8, 14.0, 14.4, 12.6);
        c.drawPath(wave, thin);
        c.drawCircle(const Offset(16.6, 7.4), 2.1, hi);
        c.drawCircle(const Offset(16.6, 7.4), 2.1, thin);
        c.drawCircle(const Offset(19.0, 5.2), 1.0, soft);

      case ShopThemedIconKind.friends:
        c.drawCircle(const Offset(9.2, 9.2), 2.9, soft);
        c.drawCircle(const Offset(9.2, 9.2), 2.9, stroke);
        final shoulder = Path()
          ..moveTo(4.5, 18.5)
          ..quadraticBezierTo(6.8, 14.2, 9.2, 14.2)
          ..quadraticBezierTo(11.6, 14.2, 13.9, 18.5);
        c.drawPath(shoulder, stroke);
        _drawStar5(c, const Offset(17.2, 10.2), 3.0, hi, thin);
        c.drawCircle(const Offset(17.2, 16.5), 1.8, soft);
        c.drawCircle(const Offset(17.2, 16.5), 1.8, thin);

      case ShopThemedIconKind.profile:
        final shell = Path()
          ..moveTo(12.0, 18.6)
          ..cubicTo(6.2, 17.2, 5.2, 11.4, 7.4, 7.6)
          ..quadraticBezierTo(12.0, 4.2, 16.6, 7.6)
          ..cubicTo(18.8, 11.4, 17.8, 17.2, 12.0, 18.6)
          ..close();
        c.drawPath(shell, soft);
        c.drawPath(shell, stroke);
        c.drawLine(const Offset(12, 5.8), const Offset(12, 12.0), thin);
        c.drawLine(const Offset(8.6, 7.4), const Offset(10.6, 12.2), thin);
        c.drawLine(const Offset(15.4, 7.4), const Offset(13.4, 12.2), thin);
        c.drawCircle(const Offset(12.0, 13.8), 2.3, hi);
        c.drawCircle(const Offset(12.0, 13.8), 2.3, thin);

      case ShopThemedIconKind.shop:
        final roof = Path()
          ..moveTo(4.5, 9.8)
          ..quadraticBezierTo(12.0, 4.4, 19.5, 9.8)
          ..close();
        c.drawPath(roof, soft);
        c.drawPath(roof, stroke);
        final body = RRect.fromRectAndRadius(
          const Rect.fromLTRB(5.8, 9.8, 18.2, 18.4),
          const Radius.circular(2.2),
        );
        c.drawRRect(body, soft);
        c.drawRRect(body, stroke);
        final wave = Path()
          ..moveTo(8.5, 14.0)
          ..quadraticBezierTo(10.2, 12.6, 12.0, 14.0)
          ..quadraticBezierTo(13.8, 15.4, 15.5, 14.0);
        c.drawPath(wave, thin);
        c.drawCircle(const Offset(12.0, 8.0), 1.5, hi);
        c.drawCircle(const Offset(12.0, 8.0), 1.5, thin);

      case ShopThemedIconKind.space:
        // Leaping whale tail + wave
        final rightFluke = Path()
          ..moveTo(12.0, 16.8)
          ..cubicTo(12.0, 13.2, 13.6, 10.6, 17.5, 9.0)
          ..cubicTo(16.4, 12.2, 16.6, 14.4, 18.2, 16.0)
          ..quadraticBezierTo(15.2, 16.2, 12.0, 16.8)
          ..close();
        final leftFluke = Path()
          ..moveTo(12.0, 16.8)
          ..cubicTo(12.0, 13.2, 10.4, 10.6, 6.5, 9.0)
          ..cubicTo(7.6, 12.2, 7.4, 14.4, 5.8, 16.0)
          ..quadraticBezierTo(8.8, 16.2, 12.0, 16.8)
          ..close();
        c.drawPath(rightFluke, soft);
        c.drawPath(leftFluke, soft);
        c.drawPath(rightFluke, stroke);
        c.drawPath(leftFluke, stroke);
        final wave = Path()
          ..moveTo(5.0, 19.2)
          ..quadraticBezierTo(8.5, 17.8, 12.0, 19.2)
          ..quadraticBezierTo(15.5, 20.4, 19.0, 19.2);
        c.drawPath(wave, stroke);
        c.drawCircle(const Offset(12.0, 6.2), 1.7, hi);
        c.drawCircle(const Offset(12.0, 6.2), 1.7, thin);

      case ShopThemedIconKind.nearby:
        c.drawCircle(const Offset(12, 12), 7.5, soft);
        c.drawCircle(const Offset(12, 12), 7.5, stroke);
        _drawFourStar(c, const Offset(12, 12), 5.6, hi, thin);
        c.drawCircle(const Offset(12, 12), 1.4, solid);

      case ShopThemedIconKind.games:
        final pad = RRect.fromRectAndRadius(
          const Rect.fromLTRB(4.0, 8.2, 20.0, 17.2),
          const Radius.circular(4.5),
        );
        c.drawRRect(pad, soft);
        c.drawRRect(pad, stroke);
        c.drawLine(const Offset(8.5, 11.2), const Offset(8.5, 14.2), stroke);
        c.drawLine(const Offset(7.0, 12.7), const Offset(10.0, 12.7), stroke);
        c.drawCircle(const Offset(15.2, 11.8), 1.35, hi);
        c.drawCircle(const Offset(15.2, 11.8), 1.35, thin);
        c.drawCircle(const Offset(17.2, 13.8), 1.15, solid);
        c.drawCircle(const Offset(7.2, 5.6), 1.3, soft);
        c.drawCircle(const Offset(7.2, 5.6), 1.3, thin);

      case ShopThemedIconKind.settings:
        // Ship helm wheel
        c.drawCircle(const Offset(12, 12), 5.4, soft);
        c.drawCircle(const Offset(12, 12), 5.4, stroke);
        c.drawCircle(const Offset(12, 12), 2.2, hi);
        c.drawCircle(const Offset(12, 12), 2.2, thin);
        for (int i = 0; i < 8; i++) {
          final a = i * math.pi / 4;
          c.drawLine(
            Offset(12 + math.cos(a) * 2.4, 12 + math.sin(a) * 2.4),
            Offset(12 + math.cos(a) * 8.2, 12 + math.sin(a) * 8.2),
            thin,
          );
        }

      case ShopThemedIconKind.about:
        c.drawCircle(const Offset(12, 12), 7.2, soft);
        c.drawCircle(const Offset(12, 12), 7.2, stroke);
        c.drawCircle(const Offset(12, 12.4), 3.3, hi);
        c.drawCircle(const Offset(12, 12.4), 3.3, thin);
        c.drawCircle(
          const Offset(10.8, 11.1),
          1.0,
          Paint()..color = Colors.white,
        );

      case ShopThemedIconKind.newFriend:
        final bell = Path()
          ..moveTo(7.4, 15.5)
          ..lineTo(16.6, 15.5)
          ..lineTo(15.5, 13.2)
          ..lineTo(15.5, 10.4)
          ..arcToPoint(
            const Offset(8.5, 10.4),
            radius: const Radius.circular(3.5),
            clockwise: false,
          )
          ..lineTo(8.5, 13.2)
          ..close();
        c.drawPath(bell, soft);
        c.drawPath(bell, stroke);
        final clapper = Path()
          ..moveTo(10.3, 17.8)
          ..quadraticBezierTo(12.0, 19.6, 13.7, 17.8);
        c.drawPath(clapper, stroke);
        c.drawCircle(const Offset(17.5, 7.2), 1.8, hi);
        c.drawCircle(const Offset(17.5, 7.2), 1.8, thin);

      case ShopThemedIconKind.addFriend:
        c.drawCircle(const Offset(9.6, 9.0), 2.9, soft);
        c.drawCircle(const Offset(9.6, 9.0), 2.9, stroke);
        final arc = Path()
          ..moveTo(4.8, 18.2)
          ..quadraticBezierTo(7.2, 14.0, 9.6, 14.0)
          ..quadraticBezierTo(12.0, 14.0, 14.4, 18.2);
        c.drawPath(arc, stroke);
        c.drawLine(const Offset(17.2, 7.5), const Offset(17.2, 12.0), stroke);
        c.drawLine(const Offset(15.0, 9.75), const Offset(19.4, 9.75), stroke);
        c.drawCircle(const Offset(17.2, 15.5), 1.6, hi);
        c.drawCircle(const Offset(17.2, 15.5), 1.6, thin);

      case ShopThemedIconKind.groups:
        c.drawCircle(const Offset(12.0, 8.4), 2.6, hi);
        c.drawCircle(const Offset(12.0, 8.4), 2.6, stroke);
        c.drawCircle(const Offset(6.5, 10.4), 2.0, soft);
        c.drawCircle(const Offset(6.5, 10.4), 2.0, thin);
        c.drawCircle(const Offset(17.5, 10.4), 2.0, soft);
        c.drawCircle(const Offset(17.5, 10.4), 2.0, thin);
        final wave = Path()
          ..moveTo(6.2, 18.0)
          ..quadraticBezierTo(12.0, 12.8, 17.8, 18.0);
        c.drawPath(wave, stroke);

      case ShopThemedIconKind.outfit:
        final crown = Path()
          ..moveTo(6.0, 15.6)
          ..cubicTo(6.0, 10.4, 8.6, 7.0, 12.0, 7.0)
          ..cubicTo(15.4, 7.0, 18.0, 10.4, 18.0, 15.6)
          ..quadraticBezierTo(12.0, 18.8, 6.0, 15.6)
          ..close();
        c.drawPath(crown, soft);
        c.drawPath(crown, stroke);
        c.drawCircle(const Offset(12.0, 13.4), 2.2, hi);
        c.drawCircle(const Offset(12.0, 13.4), 2.2, thin);
        c.drawCircle(const Offset(12.0, 4.9), 1.2, hi);

      case ShopThemedIconKind.emoji:
        c.drawCircle(const Offset(12, 12), 7.2, soft);
        c.drawCircle(const Offset(12, 12), 7.2, stroke);
        c.drawCircle(const Offset(9.4, 10.5), 1.1, solid);
        final wink = Path()
          ..moveTo(13.8, 10.6)
          ..quadraticBezierTo(14.8, 9.6, 15.8, 10.6);
        c.drawPath(wink, thin);
        final smile = Path()
          ..moveTo(9.0, 14.0)
          ..quadraticBezierTo(12.0, 16.5, 15.0, 14.0);
        c.drawPath(smile, stroke);
        c.drawCircle(const Offset(18.2, 6.2), 1.6, hi);
        c.drawCircle(const Offset(18.2, 6.2), 1.6, thin);

      case ShopThemedIconKind.camera:
        final body = RRect.fromRectAndRadius(
          const Rect.fromLTRB(4.8, 8.4, 19.2, 18.2),
          const Radius.circular(3.2),
        );
        c.drawRRect(body, soft);
        c.drawRRect(body, stroke);
        final top = Path()
          ..moveTo(9.0, 8.4)
          ..lineTo(10.2, 6.0)
          ..lineTo(13.8, 6.0)
          ..lineTo(15.0, 8.4);
        c.drawPath(top, stroke);
        c.drawCircle(const Offset(12, 13.2), 2.9, hi);
        c.drawCircle(const Offset(12, 13.2), 2.9, thin);

      case ShopThemedIconKind.send:
        final arrow = Path()
          ..moveTo(4.6, 13.4)
          ..lineTo(18.8, 6.0)
          ..lineTo(15.4, 18.0)
          ..lineTo(12.0, 14.4)
          ..close();
        c.drawPath(arrow, soft);
        c.drawPath(arrow, stroke);
        final wave = Path()
          ..moveTo(4.6, 18.6)
          ..quadraticBezierTo(8.0, 17.4, 11.4, 18.6)
          ..quadraticBezierTo(14.8, 19.6, 18.2, 18.6);
        c.drawPath(wave, hiStroke);

      case ShopThemedIconKind.videoCall:
        final cam = RRect.fromRectAndRadius(
          const Rect.fromLTWH(3.8, 7.2, 11.6, 9.6),
          const Radius.circular(3.0),
        );
        c.drawRRect(cam, soft);
        c.drawRRect(cam, stroke);
        final lens = Path()
          ..moveTo(15.4, 10.2)
          ..lineTo(20.0, 7.6)
          ..lineTo(20.0, 16.4)
          ..lineTo(15.4, 13.8)
          ..close();
        c.drawPath(lens, hi);
        c.drawPath(lens, thin);
        c.drawCircle(const Offset(9.2, 12.0), 2.1, hi);
        c.drawCircle(const Offset(9.2, 12.0), 2.1, thin);
        c.drawCircle(const Offset(6.2, 5.0), 1.1, hi);

      case ShopThemedIconKind.mic:
        final cap = RRect.fromRectAndRadius(
          const Rect.fromLTWH(8.6, 4.4, 6.8, 10.2),
          const Radius.circular(3.4),
        );
        c.drawRRect(cap, soft);
        c.drawRRect(cap, stroke);
        final arc = Path()
          ..moveTo(6.2, 11.6)
          ..cubicTo(6.2, 16.0, 9.0, 17.4, 12.0, 17.4)
          ..cubicTo(15.0, 17.4, 17.8, 16.0, 17.8, 11.6);
        c.drawPath(arc, stroke);
        c.drawLine(const Offset(12.0, 17.4), const Offset(12.0, 20.0), stroke);
        c.drawCircle(const Offset(12.0, 8.2), 1.3, hi);
        c.drawCircle(const Offset(17.8, 6.2), 1.1, hi);

      case ShopThemedIconKind.plus:
        c.drawCircle(const Offset(12.0, 12.0), 3.6, soft);
        c.drawLine(const Offset(12.0, 5.4), const Offset(12.0, 18.6), stroke);
        c.drawLine(const Offset(5.4, 12.0), const Offset(18.6, 12.0), stroke);
        c.drawCircle(const Offset(12.0, 12.0), 1.9, hi);
        c.drawCircle(const Offset(17.4, 6.6), 1.1, hi);

      case ShopThemedIconKind.groupMenu:
        final arc = Path()
          ..moveTo(5.0, 15.6)
          ..quadraticBezierTo(12.0, 18.2, 19.0, 15.6);
        c.drawPath(arc, hiStroke);
        for (final x in [6.4, 12.0, 17.6]) {
          c.drawCircle(Offset(x, 11.2), 2.1, x == 12.0 ? hi : soft);
          c.drawCircle(Offset(x, 11.2), 2.1, stroke);
        }

      case ShopThemedIconKind.tools:
        c.drawCircle(const Offset(12.0, 12.0), 7.6, soft);
        c.drawCircle(const Offset(12.0, 12.0), 7.6, stroke);
        final needle = Path()
          ..moveTo(15.6, 8.4)
          ..lineTo(13.2, 13.2)
          ..lineTo(8.4, 15.6)
          ..lineTo(10.8, 10.8)
          ..close();
        c.drawPath(needle, hi);
        c.drawPath(needle, thin);
        c.drawCircle(const Offset(12.0, 12.0), 1.1, solid);
    }
  }

  // ==================== Suite 2: 星环漫游 ====================
  void _paintNebula(
    Canvas c,
    Paint stroke,
    Paint thin,
    Paint soft,
    Paint solid,
    Paint hi,
    Paint hiStroke,
  ) {
    switch (kind) {
      case ShopThemedIconKind.chat:
        final bubble = Path()
          ..moveTo(5.0, 11.8)
          ..cubicTo(5.0, 8.1, 8.1, 5.2, 12.0, 5.2)
          ..cubicTo(15.9, 5.2, 19.0, 8.1, 19.0, 11.8)
          ..cubicTo(19.0, 15.4, 15.9, 18.2, 12.0, 18.2)
          ..cubicTo(11.0, 18.2, 10.1, 18.0, 9.2, 17.7)
          ..lineTo(6.0, 19.2)
          ..lineTo(6.8, 16.4)
          ..cubicTo(5.7, 15.2, 5.0, 13.6, 5.0, 11.8)
          ..close();
        c.drawPath(bubble, soft);
        c.drawPath(bubble, stroke);
        _drawTiltedRing(c, const Offset(12, 11.6), 9.0, 2.5, -0.32, hiStroke);
        _drawFourStar(c, const Offset(12, 11.6), 2.5, hi, null);

      case ShopThemedIconKind.friends:
        c.drawCircle(const Offset(8.2, 9.0), 2.6, soft);
        c.drawCircle(const Offset(8.2, 9.0), 2.6, stroke);
        c.drawCircle(const Offset(16.6, 10.2), 2.1, hi);
        c.drawCircle(const Offset(16.6, 10.2), 2.1, thin);
        c.drawLine(const Offset(10.8, 9.4), const Offset(14.3, 10.0), hiStroke);
        final arc = Path()
          ..moveTo(4.5, 18.2)
          ..quadraticBezierTo(6.8, 14.4, 9.2, 14.4)
          ..quadraticBezierTo(11.6, 14.4, 13.6, 17.2);
        c.drawPath(arc, stroke);
        _drawFourStar(c, const Offset(16.6, 16.6), 2.4, hi, null);

      case ShopThemedIconKind.profile:
        c.drawCircle(const Offset(12, 10.8), 4.4, soft);
        c.drawCircle(const Offset(12, 10.8), 4.4, stroke);
        _drawTiltedRing(c, const Offset(12, 11.2), 8.6, 2.3, -0.28, hiStroke);
        _drawFourStar(c, const Offset(12, 6.2), 2.2, hi, null);
        final arc = Path()
          ..moveTo(6.8, 19.2)
          ..quadraticBezierTo(12.0, 15.8, 17.2, 19.2);
        c.drawPath(arc, stroke);

      case ShopThemedIconKind.shop:
        final box = RRect.fromRectAndRadius(
          const Rect.fromLTRB(5.2, 9.8, 18.8, 18.4),
          const Radius.circular(2.0),
        );
        c.drawRRect(box, soft);
        c.drawRRect(box, stroke);
        final roof = Path()
          ..moveTo(4.6, 9.8)
          ..lineTo(6.6, 6.0)
          ..lineTo(17.4, 6.0)
          ..lineTo(19.4, 9.8);
        c.drawPath(roof, stroke);
        c.drawCircle(const Offset(12, 14.0), 2.0, hi);
        _drawTiltedRing(c, const Offset(12, 14.0), 5.6, 1.8, -0.26, hiStroke);

      case ShopThemedIconKind.space:
        _drawFourStar(c, const Offset(12, 11.6), 7.2, soft, stroke);
        _drawFourStar(c, const Offset(17.6, 6.6), 2.1, hi, null);
        c.drawCircle(const Offset(6.5, 17.2), 1.4, hi);

      case ShopThemedIconKind.nearby:
        final arrow = Path()
          ..moveTo(18.5, 5.5)
          ..lineTo(6.0, 11.2)
          ..lineTo(11.0, 13.0)
          ..lineTo(12.8, 18.0)
          ..close();
        c.drawPath(arrow, soft);
        c.drawPath(arrow, stroke);
        c.drawLine(const Offset(4.8, 19.2), const Offset(8.6, 15.4), hiStroke);
        c.drawCircle(const Offset(18.5, 5.5), 1.6, hi);

      case ShopThemedIconKind.games:
        final pad = RRect.fromRectAndRadius(
          const Rect.fromLTRB(4.0, 8.2, 20.0, 17.2),
          const Radius.circular(4.5),
        );
        c.drawRRect(pad, soft);
        c.drawRRect(pad, stroke);
        c.drawLine(const Offset(8.5, 11.2), const Offset(8.5, 14.2), stroke);
        c.drawLine(const Offset(7.0, 12.7), const Offset(10.0, 12.7), stroke);
        _drawFourStar(c, const Offset(16.0, 12.6), 2.3, hi, null);

      case ShopThemedIconKind.settings:
        c.drawCircle(const Offset(12, 12), 6.4, soft);
        c.drawCircle(const Offset(12, 12), 6.4, stroke);
        _drawTiltedRing(c, const Offset(12, 12), 9.0, 2.8, -0.42, hiStroke);
        c.drawCircle(const Offset(12, 12), 2.2, hi);

      case ShopThemedIconKind.about:
        c.drawCircle(const Offset(12, 12), 5.0, soft);
        c.drawCircle(const Offset(12, 12), 5.0, stroke);
        _drawTiltedRing(c, const Offset(12, 12), 9.2, 2.8, -0.34, hiStroke);
        c.drawCircle(const Offset(17.5, 6.8), 1.3, hi);

      case ShopThemedIconKind.newFriend:
        final bell = Path()
          ..moveTo(7.4, 15.5)
          ..lineTo(16.6, 15.5)
          ..lineTo(15.5, 13.2)
          ..lineTo(15.5, 10.4)
          ..arcToPoint(
            const Offset(8.5, 10.4),
            radius: const Radius.circular(3.5),
            clockwise: false,
          )
          ..lineTo(8.5, 13.2)
          ..close();
        c.drawPath(bell, soft);
        c.drawPath(bell, stroke);
        final clapper = Path()
          ..moveTo(10.3, 17.8)
          ..quadraticBezierTo(12.0, 19.6, 13.7, 17.8);
        c.drawPath(clapper, stroke);
        _drawFourStar(c, const Offset(17.6, 7.0), 2.2, hi, null);

      case ShopThemedIconKind.addFriend:
        c.drawCircle(const Offset(9.8, 9.0), 2.9, soft);
        c.drawCircle(const Offset(9.8, 9.0), 2.9, stroke);
        final arc = Path()
          ..moveTo(4.8, 18.2)
          ..quadraticBezierTo(7.3, 14.0, 9.8, 14.0)
          ..quadraticBezierTo(12.3, 14.0, 14.7, 18.2);
        c.drawPath(arc, stroke);
        _drawFourStar(c, const Offset(17.3, 10.2), 2.8, hi, null);

      case ShopThemedIconKind.groups:
        c.drawLine(const Offset(10.4, 10.2), const Offset(8.2, 12.6), hiStroke);
        c.drawLine(const Offset(13.6, 10.2), const Offset(15.8, 12.6), hiStroke);
        c.drawLine(const Offset(9.2, 14.2), const Offset(14.8, 14.2), hiStroke);
        c.drawCircle(const Offset(12.0, 8.2), 2.4, hi);
        c.drawCircle(const Offset(12.0, 8.2), 2.4, thin);
        c.drawCircle(const Offset(6.8, 14.2), 2.2, soft);
        c.drawCircle(const Offset(6.8, 14.2), 2.2, thin);
        c.drawCircle(const Offset(17.2, 14.2), 2.2, soft);
        c.drawCircle(const Offset(17.2, 14.2), 2.2, thin);

      case ShopThemedIconKind.outfit:
        final cape = Path()
          ..moveTo(12.0, 5.2)
          ..lineTo(17.8, 9.2)
          ..lineTo(15.8, 18.5)
          ..lineTo(8.2, 18.5)
          ..lineTo(6.2, 9.2)
          ..close();
        c.drawPath(cape, soft);
        c.drawPath(cape, stroke);
        _drawFourStar(c, const Offset(12.0, 11.8), 2.8, hi, null);

      case ShopThemedIconKind.emoji:
        c.drawCircle(const Offset(12, 12), 7.2, soft);
        c.drawCircle(const Offset(12, 12), 7.2, stroke);
        _drawFourStar(c, const Offset(9.2, 10.6), 1.9, hi, null);
        _drawFourStar(c, const Offset(14.8, 10.6), 1.9, hi, null);
        final smile = Path()
          ..moveTo(9.2, 14.6)
          ..quadraticBezierTo(12.0, 16.6, 14.8, 14.6);
        c.drawPath(smile, stroke);

      case ShopThemedIconKind.camera:
        final body = RRect.fromRectAndRadius(
          const Rect.fromLTRB(4.8, 8.4, 19.2, 18.2),
          const Radius.circular(3.2),
        );
        c.drawRRect(body, soft);
        c.drawRRect(body, stroke);
        c.drawCircle(const Offset(12, 13.2), 3.0, thin);
        _drawFourStar(c, const Offset(12, 13.2), 2.0, hi, null);

      case ShopThemedIconKind.send:
        final arrow = Path()
          ..moveTo(4.8, 12.0)
          ..lineTo(19.0, 5.5)
          ..lineTo(15.2, 18.8)
          ..lineTo(11.8, 14.6)
          ..close();
        c.drawPath(arrow, soft);
        c.drawPath(arrow, stroke);
        c.drawLine(const Offset(4.5, 18.5), const Offset(9.2, 14.4), hiStroke);
        c.drawCircle(const Offset(19.0, 5.5), 1.4, hi);

      case ShopThemedIconKind.videoCall:
        final cam = RRect.fromRectAndRadius(
          const Rect.fromLTWH(3.8, 7.2, 11.6, 9.6),
          const Radius.circular(2.6),
        );
        c.drawRRect(cam, soft);
        c.drawRRect(cam, stroke);
        final cone = Path()
          ..moveTo(15.4, 10.0)
          ..lineTo(20.0, 7.6)
          ..lineTo(20.0, 16.4)
          ..lineTo(15.4, 14.0)
          ..close();
        c.drawPath(cone, soft);
        c.drawPath(cone, stroke);
        _drawFourStar(c, const Offset(9.6, 12.0), 2.8, hi, null);
        _drawFourStar(c, const Offset(18.4, 5.2), 1.8, hi, null);

      case ShopThemedIconKind.mic:
        final cap = RRect.fromRectAndRadius(
          const Rect.fromLTWH(8.6, 4.4, 6.8, 10.2),
          const Radius.circular(3.4),
        );
        c.drawRRect(cap, soft);
        c.drawRRect(cap, stroke);
        c.drawArc(
          const Rect.fromLTWH(6.2, 7.4, 11.6, 10.0),
          0,
          math.pi,
          false,
          stroke,
        );
        c.drawLine(const Offset(12.0, 17.4), const Offset(12.0, 20.0), stroke);
        _drawFourStar(c, const Offset(12.0, 8.8), 2.1, hi, null);
        _drawFourStar(c, const Offset(18.2, 6.0), 1.6, hi, null);

      case ShopThemedIconKind.plus:
        _drawFourStar(c, const Offset(12.0, 12.0), 7.4, soft, null);
        c.drawLine(const Offset(12.0, 5.2), const Offset(12.0, 18.8), stroke);
        c.drawLine(const Offset(5.2, 12.0), const Offset(18.8, 12.0), stroke);
        _drawFourStar(c, const Offset(12.0, 12.0), 3.0, hi, null);

      case ShopThemedIconKind.groupMenu:
        c.drawLine(const Offset(6.2, 12.0), const Offset(17.8, 12.0), hiStroke);
        _drawFourStar(c, const Offset(6.2, 12.0), 2.5, soft, thin);
        _drawFourStar(c, const Offset(12.0, 12.0), 3.2, hi, thin);
        _drawFourStar(c, const Offset(17.8, 12.0), 2.5, soft, thin);

      case ShopThemedIconKind.tools:
        c.drawCircle(const Offset(12.0, 12.0), 6.8, soft);
        c.drawCircle(const Offset(12.0, 12.0), 6.8, stroke);
        c.save();
        c.translate(12.0, 12.0);
        c.rotate(-0.48);
        c.drawOval(
          Rect.fromCenter(center: Offset.zero, width: 19.0, height: 6.4),
          thin,
        );
        c.restore();
        _drawFourStar(c, const Offset(12.0, 12.0), 3.2, hi, null);
    }
  }

  // ==================== Suite 3: 樱糖云梦 ====================
  void _paintSakura(
    Canvas c,
    Paint stroke,
    Paint thin,
    Paint soft,
    Paint solid,
    Paint hi,
    Paint hiStroke,
  ) {
    switch (kind) {
      case ShopThemedIconKind.chat:
        final cloud = Path()
          ..moveTo(7.2, 16.8)
          ..lineTo(16.2, 16.8)
          ..cubicTo(19.6, 16.8, 20.0, 11.4, 16.6, 10.4)
          ..cubicTo(16.0, 6.2, 10.0, 5.8, 8.4, 9.6)
          ..cubicTo(4.6, 9.8, 4.2, 16.8, 7.2, 16.8)
          ..close();
        c.drawPath(cloud, soft);
        c.drawPath(cloud, stroke);
        final tail = Path()
          ..moveTo(7.6, 16.8)
          ..lineTo(6.0, 19.3)
          ..lineTo(9.4, 17.8);
        c.drawPath(tail, stroke);
        c.drawCircle(const Offset(17.0, 7.4), 1.8, soft);
        c.drawCircle(const Offset(17.0, 7.4), 1.8, thin);
        c.drawCircle(const Offset(17.0, 7.4), 0.7, hi);

      case ShopThemedIconKind.friends:
        c.drawCircle(const Offset(9.2, 9.4), 2.9, soft);
        c.drawCircle(const Offset(9.2, 9.4), 2.9, stroke);
        final arc = Path()
          ..moveTo(4.5, 18.5)
          ..quadraticBezierTo(6.8, 14.4, 9.2, 14.4)
          ..quadraticBezierTo(11.6, 14.4, 13.9, 18.5);
        c.drawPath(arc, stroke);
        _drawHeart(c, const Offset(17.2, 10.2), 2.8, soft, thin);

      case ShopThemedIconKind.profile:
        c.drawCircle(const Offset(12, 10.4), 3.3, soft);
        c.drawCircle(const Offset(12, 10.4), 3.3, stroke);
        final arc = Path()
          ..moveTo(5.8, 19.0)
          ..quadraticBezierTo(8.9, 14.6, 12.0, 14.6)
          ..quadraticBezierTo(15.1, 14.6, 18.2, 19.0);
        c.drawPath(arc, stroke);
        final bow = Path()
          ..moveTo(9.4, 6.2)
          ..lineTo(12.0, 7.4)
          ..lineTo(14.6, 6.2);
        c.drawPath(bow, stroke);
        c.drawCircle(const Offset(12.0, 6.1), 1.3, hi);
        c.drawCircle(const Offset(12.0, 6.1), 1.3, thin);

      case ShopThemedIconKind.shop:
        final body = RRect.fromRectAndRadius(
          const Rect.fromLTRB(5.2, 10.0, 18.8, 18.4),
          const Radius.circular(2.2),
        );
        c.drawRRect(body, soft);
        c.drawRRect(body, stroke);
        final roof = Path()
          ..moveTo(4.6, 10.0)
          ..quadraticBezierTo(12.0, 4.8, 19.4, 10.0)
          ..close();
        c.drawPath(roof, soft);
        c.drawPath(roof, stroke);
        c.drawOval(
          Rect.fromCenter(center: const Offset(10.0, 14.0), width: 3.8, height: 2.3),
          thin,
        );
        c.drawOval(
          Rect.fromCenter(center: const Offset(14.0, 14.0), width: 3.8, height: 2.3),
          thin,
        );
        c.drawCircle(const Offset(12.0, 14.0), 1.1, hi);

      case ShopThemedIconKind.space:
        // Five-petal sakura blossom
        for (int i = 0; i < 5; i++) {
          final a = -math.pi / 2 + i * (2 * math.pi / 5);
          final pos = Offset(12 + math.cos(a) * 4.4, 12 + math.sin(a) * 4.4);
          c.drawCircle(pos, 2.8, soft);
          c.drawCircle(pos, 2.8, thin);
        }
        c.drawCircle(const Offset(12, 12), 2.1, hi);
        c.drawCircle(const Offset(12, 12), 2.1, thin);

      case ShopThemedIconKind.nearby:
        // Hot-air balloon pin
        final balloon = Path()
          ..moveTo(12.0, 4.8)
          ..cubicTo(16.2, 4.8, 18.0, 8.0, 16.8, 11.4)
          ..cubicTo(16.0, 13.8, 14.2, 15.2, 13.5, 16.2)
          ..lineTo(10.5, 16.2)
          ..cubicTo(9.8, 15.2, 8.0, 13.8, 7.2, 11.4)
          ..cubicTo(6.0, 8.0, 7.8, 4.8, 12.0, 4.8)
          ..close();
        c.drawPath(balloon, soft);
        c.drawPath(balloon, stroke);
        c.drawLine(const Offset(10.8, 16.2), const Offset(10.8, 17.8), thin);
        c.drawLine(const Offset(13.2, 16.2), const Offset(13.2, 17.8), thin);
        final basket = RRect.fromRectAndRadius(
          const Rect.fromLTRB(10.0, 17.8, 14.0, 19.8),
          const Radius.circular(0.8),
        );
        c.drawRRect(basket, hi);
        c.drawRRect(basket, thin);

      case ShopThemedIconKind.games:
        final pad = RRect.fromRectAndRadius(
          const Rect.fromLTRB(4.0, 8.2, 20.0, 17.2),
          const Radius.circular(4.5),
        );
        c.drawRRect(pad, soft);
        c.drawRRect(pad, stroke);
        c.drawLine(const Offset(8.5, 11.2), const Offset(8.5, 14.2), stroke);
        c.drawLine(const Offset(7.0, 12.7), const Offset(10.0, 12.7), stroke);
        c.drawCircle(const Offset(15.5, 11.6), 1.25, hi);
        c.drawCircle(const Offset(15.5, 11.6), 1.25, thin);
        c.drawCircle(const Offset(17.2, 13.6), 1.2, solid);
        final bow = Path()
          ..moveTo(10.0, 6.4)
          ..lineTo(12.0, 7.8)
          ..lineTo(14.0, 6.4);
        c.drawPath(bow, thin);

      case ShopThemedIconKind.settings:
        // Five-petal sakura gear
        for (int i = 0; i < 5; i++) {
          final a = -math.pi / 2 + i * (2 * math.pi / 5);
          final pos = Offset(12 + math.cos(a) * 5.2, 12 + math.sin(a) * 5.2);
          c.drawCircle(pos, 2.4, soft);
          c.drawCircle(pos, 2.4, thin);
        }
        c.drawCircle(const Offset(12, 12), 2.5, hi);
        c.drawCircle(const Offset(12, 12), 2.5, stroke);

      case ShopThemedIconKind.about:
        c.drawCircle(const Offset(12, 12), 7.2, soft);
        c.drawCircle(const Offset(12, 12), 7.2, stroke);
        _drawHeart(c, const Offset(12, 11.2), 2.8, hi, thin);
        c.drawCircle(const Offset(12, 16.2), 1.0, solid);

      case ShopThemedIconKind.newFriend:
        final bell = Path()
          ..moveTo(7.4, 15.0)
          ..lineTo(16.6, 15.0)
          ..lineTo(15.5, 12.8)
          ..lineTo(15.5, 10.2)
          ..arcToPoint(
            const Offset(8.5, 10.2),
            radius: const Radius.circular(3.5),
            clockwise: false,
          )
          ..lineTo(8.5, 12.8)
          ..close();
        c.drawPath(bell, soft);
        c.drawPath(bell, stroke);
        c.drawLine(const Offset(12, 15.0), const Offset(12, 17.6), thin);
        final tag = RRect.fromRectAndRadius(
          const Rect.fromLTRB(10.3, 17.4, 13.7, 19.8),
          const Radius.circular(0.9),
        );
        c.drawRRect(tag, hi);
        c.drawRRect(tag, thin);

      case ShopThemedIconKind.addFriend:
        c.drawCircle(const Offset(9.6, 9.0), 2.9, soft);
        c.drawCircle(const Offset(9.6, 9.0), 2.9, stroke);
        final arc = Path()
          ..moveTo(4.8, 18.2)
          ..quadraticBezierTo(7.2, 14.0, 9.6, 14.0)
          ..quadraticBezierTo(12.0, 14.0, 14.4, 18.2);
        c.drawPath(arc, stroke);
        c.drawLine(const Offset(17.2, 8.0), const Offset(17.2, 12.2), stroke);
        c.drawLine(const Offset(15.1, 10.1), const Offset(19.3, 10.1), stroke);
        c.drawCircle(const Offset(17.2, 15.5), 1.5, soft);
        c.drawCircle(const Offset(17.2, 15.5), 1.5, thin);

      case ShopThemedIconKind.groups:
        c.drawCircle(const Offset(12.0, 8.5), 2.5, soft);
        c.drawCircle(const Offset(12.0, 8.5), 2.5, stroke);
        c.drawCircle(const Offset(6.8, 11.2), 2.1, soft);
        c.drawCircle(const Offset(6.8, 11.2), 2.1, thin);
        c.drawCircle(const Offset(17.2, 11.2), 2.1, soft);
        c.drawCircle(const Offset(17.2, 11.2), 2.1, thin);
        final arc = Path()
          ..moveTo(7.0, 18.2)
          ..quadraticBezierTo(12.0, 13.2, 17.0, 18.2);
        c.drawPath(arc, stroke);

      case ShopThemedIconKind.outfit:
        // Silk ribbon bow
        c.save();
        c.translate(8.4, 11.4);
        c.rotate(-0.24);
        final left = Rect.fromCenter(center: Offset.zero, width: 7.4, height: 4.8);
        c.drawOval(left, soft);
        c.drawOval(left, stroke);
        c.restore();
        c.save();
        c.translate(15.6, 11.4);
        c.rotate(0.24);
        final right = Rect.fromCenter(center: Offset.zero, width: 7.4, height: 4.8);
        c.drawOval(right, soft);
        c.drawOval(right, stroke);
        c.restore();
        c.drawLine(const Offset(11.0, 13.4), const Offset(8.4, 18.4), stroke);
        c.drawLine(const Offset(13.0, 13.4), const Offset(15.6, 18.4), stroke);
        c.drawCircle(const Offset(12.0, 11.6), 1.8, hi);
        c.drawCircle(const Offset(12.0, 11.6), 1.8, thin);

      case ShopThemedIconKind.emoji:
        c.drawCircle(const Offset(12, 12), 7.2, soft);
        c.drawCircle(const Offset(12, 12), 7.2, stroke);
        c.drawCircle(const Offset(9.2, 10.4), 1.0, solid);
        c.drawCircle(const Offset(14.8, 10.4), 1.0, solid);
        c.drawCircle(const Offset(7.7, 12.6), 1.15, hi);
        c.drawCircle(const Offset(16.3, 12.6), 1.15, hi);
        final smile = Path()
          ..moveTo(9.4, 14.2)
          ..quadraticBezierTo(12.0, 16.4, 14.6, 14.2);
        c.drawPath(smile, stroke);

      case ShopThemedIconKind.camera:
        final body = RRect.fromRectAndRadius(
          const Rect.fromLTRB(4.8, 8.0, 19.2, 18.4),
          const Radius.circular(3.4),
        );
        c.drawRRect(body, soft);
        c.drawRRect(body, stroke);
        c.drawCircle(const Offset(12, 13.2), 2.9, hi);
        c.drawCircle(const Offset(12, 13.2), 2.9, thin);
        c.drawCircle(const Offset(16.4, 10.2), 1.0, solid);

      case ShopThemedIconKind.send:
        final arrow = Path()
          ..moveTo(4.6, 12.2)
          ..lineTo(19.0, 5.5)
          ..lineTo(15.2, 18.8)
          ..lineTo(11.6, 14.6)
          ..close();
        c.drawPath(arrow, soft);
        c.drawPath(arrow, stroke);
        c.drawCircle(const Offset(6.2, 17.5), 1.6, hi);
        c.drawCircle(const Offset(6.2, 17.5), 1.6, thin);

      case ShopThemedIconKind.videoCall:
        final cam = RRect.fromRectAndRadius(
          const Rect.fromLTWH(3.8, 7.6, 11.4, 9.2),
          const Radius.circular(3.6),
        );
        c.drawRRect(cam, soft);
        c.drawRRect(cam, stroke);
        final cone = Path()
          ..moveTo(15.2, 10.4)
          ..lineTo(19.8, 8.0)
          ..lineTo(19.8, 16.4)
          ..lineTo(15.2, 14.0)
          ..close();
        c.drawPath(cone, soft);
        c.drawPath(cone, stroke);
        c.drawCircle(const Offset(9.5, 12.2), 2.2, hi);
        c.drawCircle(const Offset(9.5, 12.2), 2.2, thin);
        // Cute bow/petal crest on top.
        c.drawCircle(const Offset(7.6, 6.2), 1.4, hi);
        c.drawCircle(const Offset(11.4, 6.2), 1.4, hi);

      case ShopThemedIconKind.mic:
        final cap = RRect.fromRectAndRadius(
          const Rect.fromLTWH(8.6, 4.6, 6.8, 9.8),
          const Radius.circular(3.4),
        );
        c.drawRRect(cap, soft);
        c.drawRRect(cap, stroke);
        c.drawArc(
          const Rect.fromLTWH(6.2, 7.6, 11.6, 9.8),
          0,
          math.pi,
          false,
          stroke,
        );
        c.drawLine(const Offset(12.0, 17.4), const Offset(12.0, 20.0), stroke);
        c.drawCircle(const Offset(12.0, 8.6), 1.5, hi);
        c.drawCircle(const Offset(17.8, 6.4), 1.2, hi);

      case ShopThemedIconKind.plus:
        for (final o in const [
          Offset(12.0, 7.4),
          Offset(12.0, 16.6),
          Offset(7.4, 12.0),
          Offset(16.6, 12.0),
        ]) {
          c.drawCircle(o, 2.5, soft);
        }
        c.drawLine(const Offset(12.0, 5.4), const Offset(12.0, 18.6), stroke);
        c.drawLine(const Offset(5.4, 12.0), const Offset(18.6, 12.0), stroke);
        c.drawCircle(const Offset(12.0, 12.0), 1.8, hi);

      case ShopThemedIconKind.groupMenu:
        for (final x in [6.4, 12.0, 17.6]) {
          c.drawCircle(Offset(x, 12.0), 2.2, x == 12.0 ? hi : soft);
          c.drawCircle(Offset(x, 12.0), 2.2, stroke);
        }
        c.drawCircle(const Offset(12.0, 7.2), 1.1, hi);

      case ShopThemedIconKind.tools:
        final box = RRect.fromRectAndRadius(
          const Rect.fromLTWH(4.6, 7.4, 14.8, 11.2),
          const Radius.circular(3.4),
        );
        c.drawRRect(box, soft);
        c.drawRRect(box, stroke);
        c.drawLine(const Offset(4.6, 12.2), const Offset(19.4, 12.2), thin);
        c.drawArc(
          const Rect.fromLTWH(8.6, 4.4, 6.8, 6.0),
          math.pi,
          math.pi,
          false,
          stroke,
        );
        c.drawCircle(const Offset(12.0, 12.2), 1.8, hi);
    }
  }

  // ==================== Suites 4 & 5: 未来太空风 ====================
  void _paintSpace(
    Canvas c,
    Paint stroke,
    Paint thin,
    Paint soft,
    Paint solid,
    Paint hi,
    Paint hiStroke,
  ) {
    switch (kind) {
      case ShopThemedIconKind.chat:
        final bubble = Path()
          ..moveTo(5.0, 10.6)
          ..cubicTo(5.0, 7.4, 7.8, 5.0, 12.0, 5.0)
          ..cubicTo(16.2, 5.0, 19.0, 7.4, 19.0, 10.6)
          ..lineTo(19.0, 12.6)
          ..cubicTo(19.0, 15.6, 16.2, 18.0, 12.0, 18.0)
          ..cubicTo(11.0, 18.0, 10.0, 17.8, 9.2, 17.5)
          ..lineTo(5.8, 19.2)
          ..lineTo(6.7, 16.5)
          ..cubicTo(5.6, 15.4, 5.0, 14.0, 5.0, 12.6)
          ..close();
        c.drawPath(bubble, soft);
        c.drawPath(bubble, stroke);
        // Holographic signal wave inside chat bubble.
        final pulse = Path()
          ..moveTo(8.2, 11.6)
          ..lineTo(10.2, 11.6)
          ..lineTo(11.3, 9.2)
          ..lineTo(12.8, 13.8)
          ..lineTo(14.0, 11.6)
          ..lineTo(15.8, 11.6);
        c.drawPath(pulse, hiStroke);

      case ShopThemedIconKind.friends:
        c.drawCircle(const Offset(9.2, 9.2), 2.8, soft);
        c.drawCircle(const Offset(9.2, 9.2), 2.8, stroke);
        final arc = Path()
          ..moveTo(4.6, 18.2)
          ..quadraticBezierTo(6.9, 14.2, 9.2, 14.2)
          ..quadraticBezierTo(11.5, 14.2, 13.8, 18.2);
        c.drawPath(arc, stroke);
        c.drawCircle(const Offset(17.0, 9.8), 2.1, soft);
        c.drawCircle(const Offset(17.0, 9.8), 2.1, thin);
        _drawTiltedRing(c, const Offset(17.0, 9.8), 4.2, 1.3, -0.44, hiStroke);

      case ShopThemedIconKind.profile:
        // Astronaut helmet visor.
        final helmet = RRect.fromRectAndRadius(
          const Rect.fromLTRB(6.0, 5.4, 18.0, 15.8),
          const Radius.circular(5.2),
        );
        c.drawRRect(helmet, soft);
        c.drawRRect(helmet, stroke);
        final visor = Path()
          ..moveTo(8.5, 10.6)
          ..quadraticBezierTo(12.0, 9.2, 15.5, 10.6);
        c.drawPath(visor, hiStroke);
        final suit = Path()
          ..moveTo(6.2, 19.2)
          ..quadraticBezierTo(12.0, 16.0, 17.8, 19.2);
        c.drawPath(suit, stroke);
        c.drawCircle(const Offset(17.8, 7.4), 1.2, hi);

      case ShopThemedIconKind.shop:
        // Orbital supply pod.
        final pod = RRect.fromRectAndRadius(
          const Rect.fromLTRB(5.4, 9.8, 18.6, 18.4),
          const Radius.circular(2.2),
        );
        c.drawRRect(pod, soft);
        c.drawRRect(pod, stroke);
        final roof = Path()
          ..moveTo(4.5, 9.8)
          ..lineTo(7.0, 5.8)
          ..lineTo(17.0, 5.8)
          ..lineTo(19.5, 9.8);
        c.drawPath(roof, stroke);
        c.drawLine(const Offset(9.5, 14.0), const Offset(14.5, 14.0), hiStroke);
        c.drawLine(const Offset(12.0, 11.5), const Offset(12.0, 16.5), hiStroke);

      case ShopThemedIconKind.space:
        // Warp stargate ring.
        c.drawCircle(const Offset(12, 12), 7.2, soft);
        c.drawCircle(const Offset(12, 12), 7.2, stroke);
        c.drawCircle(const Offset(12, 12), 3.6, hiStroke);
        c.drawLine(const Offset(12, 4.6), const Offset(12, 7.8), thin);
        c.drawLine(const Offset(12, 16.2), const Offset(12, 19.4), thin);
        c.drawLine(const Offset(4.6, 12), const Offset(7.8, 12), thin);
        c.drawLine(const Offset(16.2, 12), const Offset(19.4, 12), thin);

      case ShopThemedIconKind.nearby:
        // Orbital targeting reticle.
        c.drawCircle(const Offset(12, 12), 6.8, soft);
        c.drawCircle(const Offset(12, 12), 6.8, stroke);
        c.drawCircle(const Offset(12, 12), 2.2, hi);
        c.drawLine(const Offset(12, 3.6), const Offset(12, 6.8), stroke);
        c.drawLine(const Offset(12, 17.2), const Offset(12, 20.4), stroke);
        c.drawLine(const Offset(3.6, 12), const Offset(6.8, 12), stroke);
        c.drawLine(const Offset(17.2, 12), const Offset(20.4, 12), stroke);

      case ShopThemedIconKind.games:
        final pad = RRect.fromRectAndRadius(
          const Rect.fromLTRB(4.0, 8.2, 20.0, 17.2),
          const Radius.circular(4.5),
        );
        c.drawRRect(pad, soft);
        c.drawRRect(pad, stroke);
        c.drawLine(const Offset(8.5, 11.2), const Offset(8.5, 14.2), stroke);
        c.drawLine(const Offset(7.0, 12.7), const Offset(10.0, 12.7), stroke);
        c.drawCircle(const Offset(15.2, 11.8), 1.3, hi);
        c.drawCircle(const Offset(17.2, 13.7), 1.15, solid);
        c.drawLine(const Offset(9.5, 6.2), const Offset(14.5, 6.2), hiStroke);

      case ShopThemedIconKind.settings:
        // Hexagonal reactor core.
        final hex = Path();
        for (int i = 0; i < 6; i++) {
          final a = -math.pi / 2 + i * math.pi / 3;
          final x = 12.0 + math.cos(a) * 7.5;
          final y = 12.0 + math.sin(a) * 7.5;
          if (i == 0) {
            hex.moveTo(x, y);
          } else {
            hex.lineTo(x, y);
          }
        }
        hex.close();
        c.drawPath(hex, soft);
        c.drawPath(hex, stroke);
        c.drawCircle(const Offset(12, 12), 2.8, hi);
        c.drawCircle(const Offset(12, 12), 2.8, thin);

      case ShopThemedIconKind.about:
        c.drawCircle(const Offset(12, 12), 6.2, soft);
        c.drawCircle(const Offset(12, 12), 6.2, stroke);
        _drawTiltedRing(c, const Offset(12, 12), 9.2, 2.8, -0.35, hiStroke);
        c.drawLine(const Offset(12, 11.0), const Offset(12, 15.0), stroke);
        c.drawCircle(const Offset(12, 8.6), 1.0, hi);

      case ShopThemedIconKind.newFriend:
        final bell = Path()
          ..moveTo(7.4, 15.5)
          ..lineTo(16.6, 15.5)
          ..lineTo(15.5, 13.2)
          ..lineTo(15.5, 10.4)
          ..arcToPoint(
            const Offset(8.5, 10.4),
            radius: const Radius.circular(3.5),
            clockwise: false,
          )
          ..lineTo(8.5, 13.2)
          ..close();
        c.drawPath(bell, soft);
        c.drawPath(bell, stroke);
        final clapper = Path()
          ..moveTo(10.3, 17.8)
          ..quadraticBezierTo(12.0, 19.6, 13.7, 17.8);
        c.drawPath(clapper, stroke);
        c.drawArc(
          Rect.fromCircle(center: const Offset(16.5, 7.6), radius: 2.8),
          -math.pi / 2,
          math.pi / 2,
          false,
          hiStroke,
        );

      case ShopThemedIconKind.addFriend:
        c.drawCircle(const Offset(9.6, 9.0), 2.9, soft);
        c.drawCircle(const Offset(9.6, 9.0), 2.9, stroke);
        final arc = Path()
          ..moveTo(4.8, 18.2)
          ..quadraticBezierTo(7.2, 14.0, 9.6, 14.0)
          ..quadraticBezierTo(12.0, 14.0, 14.4, 18.2);
        c.drawPath(arc, stroke);
        c.drawLine(const Offset(17.2, 7.5), const Offset(17.2, 12.0), hiStroke);
        c.drawLine(const Offset(15.0, 9.75), const Offset(19.4, 9.75), hiStroke);

      case ShopThemedIconKind.groups:
        _drawTiltedRing(c, const Offset(12, 12), 7.8, 3.0, -0.25, hiStroke);
        c.drawCircle(const Offset(12.0, 8.4), 2.5, soft);
        c.drawCircle(const Offset(12.0, 8.4), 2.5, stroke);
        c.drawCircle(const Offset(6.8, 13.6), 2.1, soft);
        c.drawCircle(const Offset(6.8, 13.6), 2.1, thin);
        c.drawCircle(const Offset(17.2, 13.6), 2.1, soft);
        c.drawCircle(const Offset(17.2, 13.6), 2.1, thin);

      case ShopThemedIconKind.outfit:
        // Mecha / flight suit emblem.
        final shield = Path()
          ..moveTo(12.0, 4.8)
          ..lineTo(18.2, 8.2)
          ..lineTo(16.5, 18.2)
          ..lineTo(12.0, 19.8)
          ..lineTo(7.5, 18.2)
          ..lineTo(5.8, 8.2)
          ..close();
        c.drawPath(shield, soft);
        c.drawPath(shield, stroke);
        final chevron = Path()
          ..moveTo(9.2, 11.4)
          ..lineTo(12.0, 13.6)
          ..lineTo(14.8, 11.4);
        c.drawPath(chevron, hiStroke);

      case ShopThemedIconKind.emoji:
        c.drawCircle(const Offset(12, 12), 7.2, soft);
        c.drawCircle(const Offset(12, 12), 7.2, stroke);
        c.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(8.2, 9.8, 10.6, 11.4),
            const Radius.circular(0.7),
          ),
          hi,
        );
        c.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(13.4, 9.8, 15.8, 11.4),
            const Radius.circular(0.7),
          ),
          hi,
        );
        final smile = Path()
          ..moveTo(9.2, 14.5)
          ..quadraticBezierTo(12.0, 16.5, 14.8, 14.5);
        c.drawPath(smile, stroke);

      case ShopThemedIconKind.camera:
        final body = RRect.fromRectAndRadius(
          const Rect.fromLTRB(4.8, 8.4, 19.2, 18.2),
          const Radius.circular(3.0),
        );
        c.drawRRect(body, soft);
        c.drawRRect(body, stroke);
        final top = Path()
          ..moveTo(9.2, 8.4)
          ..lineTo(10.4, 6.0)
          ..lineTo(13.6, 6.0)
          ..lineTo(14.8, 8.4);
        c.drawPath(top, thin);
        c.drawCircle(const Offset(12, 13.2), 3.0, thin);
        c.drawCircle(const Offset(12, 13.2), 1.3, hi);

      case ShopThemedIconKind.send:
        // Sleek upward-right rocket booster.
        final rocket = Path()
          ..moveTo(12.0, 4.6)
          ..cubicTo(14.6, 6.8, 15.8, 10.0, 15.4, 13.8)
          ..lineTo(17.6, 16.2)
          ..lineTo(14.2, 16.6)
          ..lineTo(12.0, 19.0)
          ..lineTo(9.8, 16.6)
          ..lineTo(6.4, 16.2)
          ..lineTo(8.6, 13.8)
          ..cubicTo(8.2, 10.0, 9.4, 6.8, 12.0, 4.6)
          ..close();
        c.drawPath(rocket, soft);
        c.drawPath(rocket, stroke);
        c.drawCircle(const Offset(12.0, 10.6), 1.5, hi);

      case ShopThemedIconKind.videoCall:
        // Sci-fi holographic comm-pod camera matching the space station mockup!
        final hull = Path()
          ..moveTo(5.6, 6.6)
          ..lineTo(14.4, 6.6)
          ..lineTo(16.6, 8.8)
          ..lineTo(16.6, 15.8)
          ..lineTo(14.6, 17.8)
          ..lineTo(5.6, 17.8)
          ..lineTo(3.8, 16.0)
          ..lineTo(3.8, 8.4)
          ..close();
        c.drawPath(hull, soft);
        c.drawPath(hull, stroke);
        // Top orbital transceiver fin.
        final fin = Path()
          ..moveTo(14.8, 6.6)
          ..lineTo(19.2, 4.4)
          ..lineTo(19.2, 8.4)
          ..lineTo(16.6, 9.4);
        c.drawPath(fin, thin);
        // Right optical emitter wing.
        final emitter = Path()
          ..moveTo(16.6, 10.0)
          ..lineTo(20.4, 8.4)
          ..lineTo(20.4, 15.8)
          ..lineTo(16.6, 14.2)
          ..close();
        c.drawPath(emitter, soft);
        c.drawPath(emitter, thin);
        // Holographic scanner lens + glowing iris.
        c.drawCircle(const Offset(10.2, 12.2), 3.1, thin);
        c.drawCircle(const Offset(10.2, 12.2), 1.4, hi);
        c.drawCircle(const Offset(6.2, 9.2), 0.9, hi);

      case ShopThemedIconKind.mic:
        // Quantum comm-transceiver microphone.
        final capsule = Path()
          ..moveTo(9.4, 4.6)
          ..lineTo(14.6, 4.6)
          ..lineTo(15.6, 6.0)
          ..lineTo(15.6, 12.8)
          ..lineTo(14.0, 14.4)
          ..lineTo(10.0, 14.4)
          ..lineTo(8.4, 12.8)
          ..lineTo(8.4, 6.0)
          ..close();
        c.drawPath(capsule, soft);
        c.drawPath(capsule, stroke);
        c.drawLine(const Offset(9.8, 8.2), const Offset(14.2, 8.2), hiStroke);
        c.drawLine(const Offset(9.8, 10.8), const Offset(14.2, 10.8), thin);
        final cradle = Path()
          ..moveTo(6.0, 11.4)
          ..lineTo(6.0, 14.2)
          ..lineTo(9.2, 17.2)
          ..lineTo(14.8, 17.2)
          ..lineTo(18.0, 14.2)
          ..lineTo(18.0, 11.4);
        c.drawPath(cradle, stroke);
        c.drawLine(const Offset(12.0, 17.2), const Offset(12.0, 20.0), stroke);

      case ShopThemedIconKind.plus:
        // Quantum HUD reticle plus.
        final core = Path()
          ..moveTo(12.0, 8.0)
          ..lineTo(16.0, 12.0)
          ..lineTo(12.0, 16.0)
          ..lineTo(8.0, 12.0)
          ..close();
        c.drawPath(core, soft);
        c.drawLine(const Offset(12.0, 4.8), const Offset(12.0, 19.2), stroke);
        c.drawLine(const Offset(4.8, 12.0), const Offset(19.2, 12.0), stroke);
        c.drawCircle(const Offset(12.0, 12.0), 1.8, hi);

      case ShopThemedIconKind.groupMenu:
        // Three holographic diamond nodes.
        for (final x in [6.0, 12.0, 18.0]) {
          final d = Path()
            ..moveTo(x, 9.6)
            ..lineTo(x + 2.3, 12.0)
            ..lineTo(x, 14.4)
            ..lineTo(x - 2.3, 12.0)
            ..close();
          c.drawPath(d, x == 12.0 ? hi : soft);
          c.drawPath(d, thin);
        }

      case ShopThemedIconKind.tools:
        // Orbital utility console panel.
        final panel = Path()
          ..moveTo(6.2, 4.8)
          ..lineTo(17.8, 4.8)
          ..lineTo(19.4, 6.4)
          ..lineTo(19.4, 17.6)
          ..lineTo(17.8, 19.2)
          ..lineTo(6.2, 19.2)
          ..lineTo(4.6, 17.6)
          ..lineTo(4.6, 6.4)
          ..close();
        c.drawPath(panel, soft);
        c.drawPath(panel, stroke);
        c.drawCircle(const Offset(9.4, 9.8), 2.1, thin);
        c.drawCircle(const Offset(9.4, 9.8), 0.9, hi);
        c.drawLine(const Offset(13.6, 8.8), const Offset(16.6, 8.8), hiStroke);
        c.drawLine(const Offset(13.6, 11.2), const Offset(16.6, 11.2), thin);
        c.drawLine(const Offset(7.8, 15.2), const Offset(16.6, 15.2), thin);
        c.drawCircle(const Offset(13.8, 15.2), 1.3, hi);
    }
  }

  void _drawFourStar(
    Canvas c,
    Offset center,
    double r,
    Paint fill,
    Paint? outline,
  ) {
    final inner = r * 0.30;
    final p = Path()
      ..moveTo(center.dx, center.dy - r)
      ..lineTo(center.dx + inner, center.dy - inner)
      ..lineTo(center.dx + r, center.dy)
      ..lineTo(center.dx + inner, center.dy + inner)
      ..lineTo(center.dx, center.dy + r)
      ..lineTo(center.dx - inner, center.dy + inner)
      ..lineTo(center.dx - r, center.dy)
      ..lineTo(center.dx - inner, center.dy - inner)
      ..close();
    c.drawPath(p, fill);
    if (outline != null) c.drawPath(p, outline);
  }

  void _drawStar5(
    Canvas c,
    Offset center,
    double r,
    Paint fill,
    Paint outline,
  ) {
    final p = Path();
    for (int i = 0; i < 10; i++) {
      final rad = i.isEven ? r : r * 0.45;
      final a = -math.pi / 2 + i * math.pi / 5;
      final x = center.dx + math.cos(a) * rad;
      final y = center.dy + math.sin(a) * rad;
      if (i == 0) {
        p.moveTo(x, y);
      } else {
        p.lineTo(x, y);
      }
    }
    p.close();
    c.drawPath(p, fill);
    c.drawPath(p, outline);
  }

  void _drawTiltedRing(
    Canvas c,
    Offset center,
    double rx,
    double ry,
    double angle,
    Paint paint,
  ) {
    c.save();
    c.translate(center.dx, center.dy);
    c.rotate(angle);
    c.drawOval(
      Rect.fromCenter(center: Offset.zero, width: rx * 2, height: ry * 2),
      paint,
    );
    c.restore();
  }

  void _drawHeart(
    Canvas c,
    Offset center,
    double r,
    Paint fill,
    Paint outline,
  ) {
    final p = Path()
      ..moveTo(center.dx, center.dy + r * 0.9)
      ..cubicTo(
        center.dx - r * 1.4,
        center.dy + r * 0.1,
        center.dx - r * 1.2,
        center.dy - r * 0.95,
        center.dx,
        center.dy - r * 0.25,
      )
      ..cubicTo(
        center.dx + r * 1.2,
        center.dy - r * 0.95,
        center.dx + r * 1.4,
        center.dy + r * 0.1,
        center.dx,
        center.dy + r * 0.9,
      )
      ..close();
    c.drawPath(p, fill);
    c.drawPath(p, outline);
  }

  void _paintForest(
    Canvas c,
    Paint stroke,
    Paint thin,
    Paint fillSoft,
    Paint fillPrimary,
    Paint fillHi,
    Paint strokeHi,
  ) {
    // 16 serene summer-forest botanical icons (leaf motifs + firefly gleams).
    switch (kind) {
      case ShopThemedIconKind.chat:
        final bubble = Path()
          ..moveTo(4.2, 11.5)
          ..cubicTo(4.2, 6.2, 8.2, 3.8, 13.0, 3.8)
          ..cubicTo(17.8, 3.8, 20.6, 7.0, 20.6, 11.4)
          ..cubicTo(20.6, 16.0, 17.0, 19.0, 12.2, 19.0)
          ..lineTo(6.6, 20.4)
          ..lineTo(7.4, 17.2)
          ..cubicTo(5.3, 15.8, 4.2, 13.8, 4.2, 11.5)
          ..close();
        c.drawPath(bubble, fillSoft);
        c.drawPath(bubble, stroke);
        _drawLeafGlyph(c, const Offset(12.2, 11.2), 3.6, fillHi, thin);
      case ShopThemedIconKind.friends:
        c.drawCircle(const Offset(9.2, 8.6), 3.0, fillSoft);
        c.drawCircle(const Offset(9.2, 8.6), 3.0, stroke);
        final body = Path()
          ..moveTo(4.0, 19.2)
          ..cubicTo(4.4, 15.2, 6.4, 13.8, 9.2, 13.8)
          ..cubicTo(12.0, 13.8, 14.0, 15.2, 14.4, 19.2);
        c.drawPath(body, stroke);
        _drawLeafGlyph(c, const Offset(17.4, 10.6), 3.4, fillHi, thin);
        c.drawCircle(const Offset(18.6, 16.4), 1.4, fillHi);
      case ShopThemedIconKind.profile:
        c.drawCircle(const Offset(12, 8.4), 3.3, fillSoft);
        c.drawCircle(const Offset(12, 8.4), 3.3, stroke);
        final shoulders = Path()
          ..moveTo(5.2, 19.4)
          ..cubicTo(5.8, 15.0, 8.4, 13.8, 12, 13.8)
          ..cubicTo(15.6, 13.8, 18.2, 15.0, 18.8, 19.4);
        c.drawPath(shoulders, stroke);
        _drawLeafGlyph(c, const Offset(17.2, 5.2), 2.5, fillHi, thin);
      case ShopThemedIconKind.shop:
        final roof = Path()
          ..moveTo(3.6, 10.2)
          ..lineTo(12, 4.2)
          ..lineTo(20.4, 10.2)
          ..close();
        c.drawPath(roof, fillSoft);
        c.drawPath(roof, stroke);
        c.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(5.6, 10.2, 18.4, 19.6),
            const Radius.circular(2.4),
          ),
          stroke,
        );
        _drawLeafGlyph(c, const Offset(12, 15.0), 2.8, fillHi, thin);
      case ShopThemedIconKind.space:
        c.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(3.8, 5.0, 20.2, 19.0),
            const Radius.circular(3.5),
          ),
          fillSoft,
        );
        c.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(3.8, 5.0, 20.2, 19.0),
            const Radius.circular(3.5),
          ),
          stroke,
        );
        final pine = Path()
          ..moveTo(12, 7.6)
          ..lineTo(8.2, 14.8)
          ..lineTo(15.8, 14.8)
          ..close();
        c.drawPath(pine, fillHi);
        c.drawPath(pine, thin);
        c.drawLine(const Offset(12, 14.8), const Offset(12, 17.4), thin);
      case ShopThemedIconKind.nearby:
        final pin = Path()
          ..moveTo(12, 20.4)
          ..cubicTo(7.4, 15.8, 5.8, 12.6, 5.8, 9.8)
          ..cubicTo(5.8, 6.2, 8.6, 3.8, 12, 3.8)
          ..cubicTo(15.4, 3.8, 18.2, 6.2, 18.2, 9.8)
          ..cubicTo(18.2, 12.6, 16.6, 15.8, 12, 20.4)
          ..close();
        c.drawPath(pin, fillSoft);
        c.drawPath(pin, stroke);
        _drawLeafGlyph(c, const Offset(12, 9.8), 2.8, fillHi, thin);
      case ShopThemedIconKind.games:
        c.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(3.4, 7.6, 20.6, 16.8),
            const Radius.circular(4.6),
          ),
          fillSoft,
        );
        c.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(3.4, 7.6, 20.6, 16.8),
            const Radius.circular(4.6),
          ),
          stroke,
        );
        c.drawLine(const Offset(7.2, 12.2), const Offset(10.6, 12.2), stroke);
        c.drawLine(const Offset(8.9, 10.5), const Offset(8.9, 13.9), stroke);
        c.drawCircle(const Offset(15.6, 11.4), 1.3, fillHi);
        c.drawCircle(const Offset(17.4, 13.4), 1.3, fillPrimary);
      case ShopThemedIconKind.settings:
        c.drawCircle(const Offset(12, 12), 7.2, fillSoft);
        c.drawCircle(const Offset(12, 12), 7.2, stroke);
        _drawLeafGlyph(c, const Offset(12, 12), 3.6, fillHi, thin);
      case ShopThemedIconKind.about:
        c.drawCircle(const Offset(12, 12), 8.2, fillSoft);
        c.drawCircle(const Offset(12, 12), 8.2, stroke);
        c.drawCircle(const Offset(12, 8.2), 1.2, fillPrimary);
        c.drawLine(const Offset(12, 11.2), const Offset(12, 16.2), stroke);
        c.drawCircle(const Offset(17.4, 6.2), 1.4, fillHi);
      case ShopThemedIconKind.newFriend:
        c.drawCircle(const Offset(12, 12), 7.4, fillSoft);
        c.drawCircle(const Offset(12, 12), 7.4, stroke);
        c.drawCircle(const Offset(12, 10.4), 2.3, fillHi);
        c.drawArc(
          const Rect.fromLTRB(8.0, 13.4, 16.0, 18.6),
          math.pi,
          math.pi,
          false,
          thin,
        );
      case ShopThemedIconKind.addFriend:
        c.drawCircle(const Offset(9.4, 8.6), 3.0, fillSoft);
        c.drawCircle(const Offset(9.4, 8.6), 3.0, stroke);
        final p = Path()
          ..moveTo(4.2, 19.0)
          ..cubicTo(4.8, 15.0, 6.8, 13.8, 9.4, 13.8)
          ..cubicTo(12.0, 13.8, 14.0, 15.0, 14.6, 19.0);
        c.drawPath(p, stroke);
        c.drawLine(const Offset(16.0, 11.6), const Offset(20.4, 11.6), stroke);
        c.drawLine(const Offset(18.2, 9.4), const Offset(18.2, 13.8), stroke);
      case ShopThemedIconKind.groups:
        c.drawCircle(const Offset(8.4, 9.4), 2.6, fillSoft);
        c.drawCircle(const Offset(8.4, 9.4), 2.6, stroke);
        c.drawCircle(const Offset(15.6, 9.4), 2.6, fillHi);
        c.drawCircle(const Offset(15.6, 9.4), 2.6, stroke);
        c.drawArc(
          const Rect.fromLTRB(3.6, 13.8, 13.2, 21.0),
          math.pi,
          math.pi,
          false,
          stroke,
        );
        c.drawArc(
          const Rect.fromLTRB(10.8, 13.8, 20.4, 21.0),
          math.pi,
          math.pi,
          false,
          stroke,
        );
      case ShopThemedIconKind.outfit:
        _drawLeafGlyph(c, const Offset(9.4, 11.6), 4.4, fillSoft, stroke);
        _drawLeafGlyph(c, const Offset(14.8, 12.6), 4.0, fillHi, stroke);
        c.drawCircle(const Offset(17.8, 6.4), 1.4, fillHi);
      case ShopThemedIconKind.emoji:
        c.drawCircle(const Offset(12, 12), 8.2, fillSoft);
        c.drawCircle(const Offset(12, 12), 8.2, stroke);
        c.drawCircle(const Offset(9.2, 10.4), 1.1, fillPrimary);
        c.drawCircle(const Offset(14.8, 10.4), 1.1, fillPrimary);
        c.drawArc(
          const Rect.fromLTRB(8.4, 11.0, 15.6, 16.4),
          0.18 * math.pi,
          0.64 * math.pi,
          false,
          stroke,
        );
      case ShopThemedIconKind.camera:
        c.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(3.6, 7.2, 20.4, 18.6),
            const Radius.circular(3.2),
          ),
          fillSoft,
        );
        c.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(3.6, 7.2, 20.4, 18.6),
            const Radius.circular(3.2),
          ),
          stroke,
        );
        c.drawCircle(const Offset(12, 13.0), 3.2, fillHi);
        c.drawCircle(const Offset(12, 13.0), 3.2, thin);
      case ShopThemedIconKind.send:
        final paper = Path()
          ..moveTo(4.0, 11.4)
          ..lineTo(20.2, 4.6)
          ..lineTo(14.4, 19.6)
          ..lineTo(11.0, 13.8)
          ..close();
        c.drawPath(paper, fillSoft);
        c.drawPath(paper, stroke);
        c.drawCircle(const Offset(18.6, 6.0), 1.3, fillHi);

      case ShopThemedIconKind.videoCall:
        final cam = RRect.fromRectAndRadius(
          const Rect.fromLTWH(3.8, 7.6, 11.4, 9.2),
          const Radius.circular(3.0),
        );
        c.drawRRect(cam, fillSoft);
        c.drawRRect(cam, stroke);
        final cone = Path()
          ..moveTo(15.2, 10.4)
          ..lineTo(19.8, 8.0)
          ..lineTo(19.8, 16.4)
          ..lineTo(15.2, 14.0)
          ..close();
        c.drawPath(cone, fillSoft);
        c.drawPath(cone, stroke);
        c.drawCircle(const Offset(9.5, 12.2), 2.2, fillHi);
        c.drawCircle(const Offset(9.5, 12.2), 2.2, thin);
        _drawLeafGlyph(c, const Offset(8.4, 5.2), 2.4, fillHi, thin);

      case ShopThemedIconKind.mic:
        final cap = RRect.fromRectAndRadius(
          const Rect.fromLTWH(8.6, 4.6, 6.8, 9.8),
          const Radius.circular(3.4),
        );
        c.drawRRect(cap, fillSoft);
        c.drawRRect(cap, stroke);
        c.drawArc(
          const Rect.fromLTWH(6.2, 7.6, 11.6, 9.8),
          0,
          math.pi,
          false,
          stroke,
        );
        c.drawLine(const Offset(12.0, 17.4), const Offset(12.0, 20.0), stroke);
        _drawLeafGlyph(c, const Offset(17.6, 6.6), 2.3, fillHi, thin);

      case ShopThemedIconKind.plus:
        c.drawCircle(const Offset(12.0, 12.0), 3.4, fillSoft);
        c.drawLine(const Offset(12.0, 5.4), const Offset(12.0, 18.6), stroke);
        c.drawLine(const Offset(5.4, 12.0), const Offset(18.6, 12.0), stroke);
        c.drawCircle(const Offset(12.0, 12.0), 1.8, fillHi);
        c.drawCircle(const Offset(17.2, 6.8), 1.1, fillHi);

      case ShopThemedIconKind.groupMenu:
        final stem = Path()
          ..moveTo(5.2, 15.4)
          ..quadraticBezierTo(12.0, 17.4, 18.8, 15.4);
        c.drawPath(stem, strokeHi);
        for (final x in [6.4, 12.0, 17.6]) {
          c.drawCircle(Offset(x, 11.4), 2.1, x == 12.0 ? fillHi : fillSoft);
          c.drawCircle(Offset(x, 11.4), 2.1, stroke);
        }

      case ShopThemedIconKind.tools:
        c.drawCircle(const Offset(12.0, 12.0), 7.4, fillSoft);
        c.drawCircle(const Offset(12.0, 12.0), 7.4, stroke);
        _drawLeafGlyph(c, const Offset(12.0, 12.0), 4.0, fillHi, thin);
    }
  }

  void _paintYouthful(
    Canvas c,
    Paint stroke,
    Paint thin,
    Paint fillSoft,
    Paint fillPrimary,
    Paint fillHi,
    Paint strokeHi,
  ) {
    // 16 radiant youthful maiden icons (butterfly, ribbon, blossom & prism star).
    switch (kind) {
      case ShopThemedIconKind.chat:
        final bubble = Path()
          ..moveTo(4.2, 11.4)
          ..cubicTo(4.2, 6.2, 8.2, 3.8, 13.0, 3.8)
          ..cubicTo(17.8, 3.8, 20.6, 7.0, 20.6, 11.4)
          ..cubicTo(20.6, 16.0, 17.0, 19.0, 12.2, 19.0)
          ..lineTo(6.6, 20.4)
          ..lineTo(7.4, 17.2)
          ..cubicTo(5.3, 15.8, 4.2, 13.8, 4.2, 11.4)
          ..close();
        c.drawPath(bubble, fillSoft);
        c.drawPath(bubble, stroke);
        _drawHeart(c, const Offset(12.2, 11.4), 3.0, fillHi, thin);
      case ShopThemedIconKind.friends:
        c.drawCircle(const Offset(9.2, 8.6), 3.0, fillSoft);
        c.drawCircle(const Offset(9.2, 8.6), 3.0, stroke);
        final body = Path()
          ..moveTo(4.0, 19.2)
          ..cubicTo(4.4, 15.2, 6.4, 13.8, 9.2, 13.8)
          ..cubicTo(12.0, 13.8, 14.0, 15.2, 14.4, 19.2);
        c.drawPath(body, stroke);
        _drawStar4(c, const Offset(17.6, 8.6), 3.2, fillHi, thin);
        c.drawCircle(const Offset(18.2, 15.6), 1.6, fillHi);
      case ShopThemedIconKind.profile:
        c.drawCircle(const Offset(12, 8.6), 3.3, fillSoft);
        c.drawCircle(const Offset(12, 8.6), 3.3, stroke);
        final shoulders = Path()
          ..moveTo(5.2, 19.4)
          ..cubicTo(5.8, 15.0, 8.4, 13.8, 12, 13.8)
          ..cubicTo(15.6, 13.8, 18.2, 15.0, 18.8, 19.4);
        c.drawPath(shoulders, stroke);
        _drawStar4(c, const Offset(17.6, 5.4), 2.6, fillHi, thin);
      case ShopThemedIconKind.shop:
        c.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(4.8, 8.2, 19.2, 19.6),
            const Radius.circular(3.4),
          ),
          fillSoft,
        );
        c.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(4.8, 8.2, 19.2, 19.6),
            const Radius.circular(3.4),
          ),
          stroke,
        );
        c.drawArc(
          const Rect.fromLTRB(8.4, 4.2, 15.6, 11.4),
          math.pi,
          math.pi,
          false,
          stroke,
        );
        _drawStar4(c, const Offset(12, 14.0), 3.0, fillHi, thin);
      case ShopThemedIconKind.space:
        c.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(3.8, 5.0, 20.2, 19.0),
            const Radius.circular(3.8),
          ),
          fillSoft,
        );
        c.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(3.8, 5.0, 20.2, 19.0),
            const Radius.circular(3.8),
          ),
          stroke,
        );
        _drawButterflyGlyph(c, const Offset(12, 12), 4.2, fillHi, thin);
      case ShopThemedIconKind.nearby:
        final pin = Path()
          ..moveTo(12, 20.4)
          ..cubicTo(7.4, 15.8, 5.8, 12.6, 5.8, 9.8)
          ..cubicTo(5.8, 6.2, 8.6, 3.8, 12, 3.8)
          ..cubicTo(15.4, 3.8, 18.2, 6.2, 18.2, 9.8)
          ..cubicTo(18.2, 12.6, 16.6, 15.8, 12, 20.4)
          ..close();
        c.drawPath(pin, fillSoft);
        c.drawPath(pin, stroke);
        _drawStar4(c, const Offset(12, 9.6), 2.8, fillHi, thin);
      case ShopThemedIconKind.games:
        c.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(3.4, 7.6, 20.6, 16.8),
            const Radius.circular(4.8),
          ),
          fillSoft,
        );
        c.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(3.4, 7.6, 20.6, 16.8),
            const Radius.circular(4.8),
          ),
          stroke,
        );
        c.drawLine(const Offset(7.2, 12.2), const Offset(10.6, 12.2), stroke);
        c.drawLine(const Offset(8.9, 10.5), const Offset(8.9, 13.9), stroke);
        _drawStar4(c, const Offset(16.2, 12.2), 2.4, fillHi, null);
      case ShopThemedIconKind.settings:
        _drawStar5(c, const Offset(12, 12), 7.6, fillSoft, stroke);
        c.drawCircle(const Offset(12, 12), 2.6, fillHi);
      case ShopThemedIconKind.about:
        c.drawCircle(const Offset(12, 12), 8.2, fillSoft);
        c.drawCircle(const Offset(12, 12), 8.2, stroke);
        _drawHeart(c, const Offset(12, 12.2), 3.4, fillHi, thin);
      case ShopThemedIconKind.newFriend:
        c.drawCircle(const Offset(12, 12), 7.6, fillSoft);
        c.drawCircle(const Offset(12, 12), 7.6, stroke);
        _drawButterflyGlyph(c, const Offset(12, 12), 3.6, fillHi, thin);
      case ShopThemedIconKind.addFriend:
        c.drawCircle(const Offset(9.4, 8.6), 3.0, fillSoft);
        c.drawCircle(const Offset(9.4, 8.6), 3.0, stroke);
        final p = Path()
          ..moveTo(4.2, 19.0)
          ..cubicTo(4.8, 15.0, 6.8, 13.8, 9.4, 13.8)
          ..cubicTo(12.0, 13.8, 14.0, 15.0, 14.6, 19.0);
        c.drawPath(p, stroke);
        c.drawLine(const Offset(16.0, 11.6), const Offset(20.4, 11.6), stroke);
        c.drawLine(const Offset(18.2, 9.4), const Offset(18.2, 13.8), stroke);
      case ShopThemedIconKind.groups:
        c.drawCircle(const Offset(8.4, 9.4), 2.6, fillSoft);
        c.drawCircle(const Offset(8.4, 9.4), 2.6, stroke);
        c.drawCircle(const Offset(15.6, 9.4), 2.6, fillHi);
        c.drawCircle(const Offset(15.6, 9.4), 2.6, stroke);
        c.drawArc(
          const Rect.fromLTRB(3.6, 13.8, 13.2, 21.0),
          math.pi,
          math.pi,
          false,
          stroke,
        );
        c.drawArc(
          const Rect.fromLTRB(10.8, 13.8, 20.4, 21.0),
          math.pi,
          math.pi,
          false,
          stroke,
        );
      case ShopThemedIconKind.outfit:
        _drawButterflyGlyph(c, const Offset(12, 12.2), 6.2, fillSoft, stroke);
        _drawStar4(c, const Offset(18.2, 6.2), 2.4, fillHi, null);
      case ShopThemedIconKind.emoji:
        c.drawCircle(const Offset(12, 12), 8.2, fillSoft);
        c.drawCircle(const Offset(12, 12), 8.2, stroke);
        c.drawCircle(const Offset(9.2, 10.4), 1.1, fillPrimary);
        c.drawCircle(const Offset(14.8, 10.4), 1.1, fillPrimary);
        c.drawArc(
          const Rect.fromLTRB(8.4, 11.0, 15.6, 16.4),
          0.18 * math.pi,
          0.64 * math.pi,
          false,
          stroke,
        );
        c.drawCircle(const Offset(7.2, 13.0), 1.1, fillHi);
        c.drawCircle(const Offset(16.8, 13.0), 1.1, fillHi);
      case ShopThemedIconKind.camera:
        c.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(3.6, 7.2, 20.4, 18.6),
            const Radius.circular(3.5),
          ),
          fillSoft,
        );
        c.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(3.6, 7.2, 20.4, 18.6),
            const Radius.circular(3.5),
          ),
          stroke,
        );
        c.drawCircle(const Offset(12, 13.0), 3.2, fillHi);
        c.drawCircle(const Offset(12, 13.0), 3.2, thin);
      case ShopThemedIconKind.send:
        final paper = Path()
          ..moveTo(4.0, 11.4)
          ..lineTo(20.2, 4.6)
          ..lineTo(14.4, 19.6)
          ..lineTo(11.0, 13.8)
          ..close();
        c.drawPath(paper, fillSoft);
        c.drawPath(paper, stroke);
        _drawStar4(c, const Offset(18.4, 5.8), 2.2, fillHi, null);

      case ShopThemedIconKind.videoCall:
        final cam = RRect.fromRectAndRadius(
          const Rect.fromLTWH(3.8, 7.6, 11.4, 9.2),
          const Radius.circular(3.4),
        );
        c.drawRRect(cam, fillSoft);
        c.drawRRect(cam, stroke);
        final cone = Path()
          ..moveTo(15.2, 10.4)
          ..lineTo(19.8, 8.0)
          ..lineTo(19.8, 16.4)
          ..lineTo(15.2, 14.0)
          ..close();
        c.drawPath(cone, fillSoft);
        c.drawPath(cone, stroke);
        _drawStar4(c, const Offset(9.5, 12.2), 2.6, fillHi, null);
        _drawButterflyGlyph(c, const Offset(17.8, 5.6), 2.6, fillHi, thin);

      case ShopThemedIconKind.mic:
        final cap = RRect.fromRectAndRadius(
          const Rect.fromLTWH(8.6, 4.6, 6.8, 9.8),
          const Radius.circular(3.4),
        );
        c.drawRRect(cap, fillSoft);
        c.drawRRect(cap, stroke);
        c.drawArc(
          const Rect.fromLTWH(6.2, 7.6, 11.6, 9.8),
          0,
          math.pi,
          false,
          stroke,
        );
        c.drawLine(const Offset(12.0, 17.4), const Offset(12.0, 20.0), stroke);
        _drawStar4(c, const Offset(12.0, 8.6), 2.1, fillHi, null);
        _drawStar4(c, const Offset(18.2, 6.0), 1.7, fillHi, null);

      case ShopThemedIconKind.plus:
        _drawStar4(c, const Offset(12.0, 12.0), 6.8, fillSoft, null);
        c.drawLine(const Offset(12.0, 5.4), const Offset(12.0, 18.6), stroke);
        c.drawLine(const Offset(5.4, 12.0), const Offset(18.6, 12.0), stroke);
        _drawStar4(c, const Offset(12.0, 12.0), 2.8, fillHi, null);

      case ShopThemedIconKind.groupMenu:
        _drawStar4(c, const Offset(6.2, 12.0), 2.3, fillSoft, thin);
        _drawButterflyGlyph(c, const Offset(12.0, 12.0), 3.2, fillHi, thin);
        _drawStar4(c, const Offset(17.8, 12.0), 2.3, fillSoft, thin);

      case ShopThemedIconKind.tools:
        final box = RRect.fromRectAndRadius(
          const Rect.fromLTWH(4.6, 7.2, 14.8, 11.4),
          const Radius.circular(3.6),
        );
        c.drawRRect(box, fillSoft);
        c.drawRRect(box, stroke);
        _drawButterflyGlyph(c, const Offset(12.0, 12.8), 3.6, fillHi, thin);
        _drawStar4(c, const Offset(17.8, 5.6), 2.0, fillHi, null);
    }
  }

  void _drawLeafGlyph(
    Canvas c,
    Offset center,
    double r,
    Paint fill,
    Paint outline,
  ) {
    final p = Path()
      ..moveTo(center.dx, center.dy - r)
      ..cubicTo(
        center.dx + r * 0.9,
        center.dy - r * 0.35,
        center.dx + r * 0.85,
        center.dy + r * 0.5,
        center.dx,
        center.dy + r,
      )
      ..cubicTo(
        center.dx - r * 0.85,
        center.dy + r * 0.5,
        center.dx - r * 0.9,
        center.dy - r * 0.35,
        center.dx,
        center.dy - r,
      )
      ..close();
    c.drawPath(p, fill);
    c.drawPath(p, outline);
  }

  void _drawButterflyGlyph(
    Canvas c,
    Offset center,
    double r,
    Paint fill,
    Paint outline,
  ) {
    final left = Path()
      ..moveTo(center.dx, center.dy)
      ..cubicTo(
        center.dx - r * 0.5,
        center.dy - r * 1.1,
        center.dx - r * 1.25,
        center.dy - r * 0.5,
        center.dx - r * 0.85,
        center.dy + r * 0.2,
      )
      ..cubicTo(
        center.dx - r * 0.65,
        center.dy + r * 0.75,
        center.dx - r * 0.15,
        center.dy + r * 0.45,
        center.dx,
        center.dy,
      );
    final right = Path()
      ..moveTo(center.dx, center.dy)
      ..cubicTo(
        center.dx + r * 0.5,
        center.dy - r * 1.1,
        center.dx + r * 1.25,
        center.dy - r * 0.5,
        center.dx + r * 0.85,
        center.dy + r * 0.2,
      )
      ..cubicTo(
        center.dx + r * 0.65,
        center.dy + r * 0.75,
        center.dx + r * 0.15,
        center.dy + r * 0.45,
        center.dx,
        center.dy,
      );
    c.drawPath(left, fill);
    c.drawPath(right, fill);
    c.drawPath(left, outline);
    c.drawPath(right, outline);
  }

  void _drawStar4(
    Canvas c,
    Offset center,
    double r,
    Paint fill,
    Paint? outline,
  ) {
    final inner = r * 0.34;
    final p = Path()
      ..moveTo(center.dx, center.dy - r)
      ..quadraticBezierTo(
        center.dx + inner * 0.45,
        center.dy - inner * 0.45,
        center.dx + r,
        center.dy,
      )
      ..quadraticBezierTo(
        center.dx + inner * 0.45,
        center.dy + inner * 0.45,
        center.dx,
        center.dy + r,
      )
      ..quadraticBezierTo(
        center.dx - inner * 0.45,
        center.dy + inner * 0.45,
        center.dx - r,
        center.dy,
      )
      ..quadraticBezierTo(
        center.dx - inner * 0.45,
        center.dy - inner * 0.45,
        center.dx,
        center.dy - r,
      )
      ..close();
    c.drawPath(p, fill);
    if (outline != null) {
      c.drawPath(p, outline);
    }
  }

  @override
  bool shouldRepaint(_ShopThemedIconPainter old) =>
      old.suite != suite ||
      old.kind != kind ||
      old.primary != primary ||
      old.secondary != secondary ||
      old.highlight != highlight ||
      old.active != active;
}

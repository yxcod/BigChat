import 'package:flutter/material.dart';
import 'game_room.dart';

class GameIcon extends StatelessWidget {
  const GameIcon(this.game, {this.size = 32, super.key});
  final BuiltInGame game;
  final double size;
  @override
  Widget build(BuildContext context) => game.id == 'bug_hunter'
      ? SizedBox.square(
          dimension: size,
          child: const CustomPaint(painter: _BugHunterIcon()),
        )
      : game.landscape
      ? ClipRRect(
          borderRadius: BorderRadius.circular(size * .26),
          child: Image.asset(
            game.id == 'arena'
                ? 'assets/games/arena/cover.webp'
                : 'assets/games/mahjong/moon.webp',
            width: size,
            height: size,
            fit: BoxFit.cover,
            alignment: game.id == 'arena'
                ? Alignment.centerLeft
                : const Alignment(0, -.82),
            cacheWidth: game.id == 'arena' ? 420 : 192,
          ),
        )
      : game.id == 'gomoku'
      ? SizedBox.square(
          dimension: size,
          child: const CustomPaint(painter: _GomokuIcon()),
        )
      : game.id == 'xiangqi'
      ? XiangqiToken(size: size)
      : Icon(game.icon, size: size);
}

class _BugHunterIcon extends CustomPainter {
  const _BugHunterIcon();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 48, size.height / 48);
    final bg = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xff141c44), Color(0xff0b1029), Color(0xff1a133d)],
      ).createShader(const Rect.fromLTWH(0, 0, 48, 48));
    canvas.drawRRect(
      RRect.fromLTRBR(0, 0, 48, 48, const Radius.circular(11)),
      bg,
    );
    final border = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = const Color(0xff5fefff);
    canvas.drawRRect(
      RRect.fromLTRBR(1.2, 1.2, 46.8, 46.8, const Radius.circular(10)),
      border,
    );
    final glow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 3.2
      ..color = const Color(0xff5fefff);
    // Draw </> emblem
    final left = Path()
      ..moveTo(18, 16)
      ..lineTo(10, 24)
      ..lineTo(18, 32);
    final right = Path()
      ..moveTo(30, 16)
      ..lineTo(38, 24)
      ..lineTo(30, 32);
    canvas.drawPath(left, glow);
    canvas.drawPath(right, glow);
    canvas.drawLine(
      const Offset(26.5, 13.5),
      const Offset(21.5, 34.5),
      Paint()
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 3.0
        ..color = const Color(0xffcbff44),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BugHunterIcon oldDelegate) => false;
}

class _GomokuIcon extends CustomPainter {
  const _GomokuIcon();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 32, size.height / 32);
    final brush = Paint()..color = const Color(0xffe8c994);
    canvas.drawRRect(
      RRect.fromLTRBR(0, 0, 32, 32, const Radius.circular(7)),
      brush,
    );
    brush
      ..color = const Color(0xff91744a)
      ..strokeWidth = .75;
    for (final n in [7.0, 16.0, 25.0]) {
      canvas.drawLine(Offset(n, 4), Offset(n, 28), brush);
      canvas.drawLine(Offset(4, n), Offset(28, n), brush);
    }
    canvas.drawCircle(
      const Offset(12, 12),
      5.8,
      brush..color = const Color(0xff252a29),
    );
    canvas.drawCircle(
      const Offset(21, 21),
      5.8,
      brush..color = const Color(0xfffffaf0),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GomokuIcon oldDelegate) => false;
}

class XiangqiToken extends StatelessWidget {
  const XiangqiToken({
    required this.size,
    this.label = '帥',
    this.red = true,
    super.key,
  });
  final double size;
  final String label;
  final bool red;
  @override
  Widget build(BuildContext context) {
    final ink = red ? const Color(0xff922d21) : const Color(0xff293c34);
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * .08),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const RadialGradient(
          center: Alignment(-.25, -.4),
          radius: 1,
          colors: [Color(0xffffedc9), Color(0xffdbb881)],
        ),
        border: Border.all(color: const Color(0xff9e7950)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x55513a21),
            offset: Offset(0, 2),
            blurRadius: 2,
          ),
        ],
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: ink, width: size * .025),
        ),
        child: Center(
          child: Text(
            label,
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              color: ink,
              fontFamily: 'Songti SC',
              fontSize: size * .59,
              height: 1,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

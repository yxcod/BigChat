import 'package:flutter/material.dart';
import 'game_room.dart';

class GameIcon extends StatelessWidget {
  const GameIcon(this.game, {this.size = 32, super.key});
  final BuiltInGame game;
  final double size;
  @override
  Widget build(BuildContext context) => game.id == 'gomoku'
      ? SizedBox.square(
          dimension: size,
          child: const CustomPaint(painter: _GomokuIcon()),
        )
      : Icon(game.icon, size: size);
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

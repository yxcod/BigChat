import '../../shared/widgets/star_shell.dart';
import 'package:flutter/material.dart';
import '../star_shop/skin.dart';
import 'points_api.dart';

class BalanceCard extends StatelessWidget {
  const BalanceCard({
    super.key,
    required this.balance,
    required this.pending,
    required this.hidden,
    required this.toggle,
    required this.details,
    required this.inbox,
  });
  final int? balance, pending;
  final bool hidden;
  final VoidCallback toggle, details, inbox;

  @override
  Widget build(BuildContext context) {
    final amount = hidden
        ? '••••••'
        : balance == null
        ? '—'
        : pointsText(balance!);
    final spec = ShopSkin.of(context).spec;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(21),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: spec.balanceGradient,
        ),
        boxShadow: [
          BoxShadow(
            color: spec.accentLight.withValues(alpha: 0.22),
            blurRadius: 18,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(21),
        child: CustomPaint(
          painter: const _Waves(),
          child: Stack(
            children: [
              Positioned.fill(
                child: Align(
                  alignment: const Alignment(.89, -.55),
                  child: FractionallySizedBox(
                    widthFactor: .27,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: const StarShell(size: 90, animate: true),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(19, 12, 16, 6),
                child: DefaultTextStyle.merge(
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                  child: IconTheme(
                    data: const IconThemeData(size: 18, color: Colors.white),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FractionallySizedBox(
                          widthFactor: .68,
                          child: Row(
                            children: [
                              const Flexible(child: Text('可用星贝')),
                              IconButton(
                                onPressed: toggle,
                                tooltip: hidden ? '显示星贝' : '隐藏星贝',
                                icon: Icon(
                                  hidden
                                      ? Icons.visibility_off_outlined
                                      : Icons.visibility_outlined,
                                  size: 19,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                        FractionallySizedBox(
                          widthFactor: .66,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                amount,
                                style: const TextStyle(
                                  fontSize: 42,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -1,
                                  height: 1.12,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        const Divider(height: 1, color: Colors.white24),
                        Row(
                          children: [
                            Expanded(
                              child: InkWell(
                                onTap: inbox,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 14,
                                  ),
                                  child: Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          '待领取 ${hidden
                                              ? '•••'
                                              : pending == null
                                              ? '—'
                                              : pointsText(pending!)} 枚',
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                      const Icon(
                                        Icons.help_outline_rounded,
                                        size: 16,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            Flexible(
                              fit: FlexFit.loose,
                              child: Align(
                                alignment: Alignment.centerRight,
                                child: InkWell(
                                  onTap: details,
                                  child: const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 14),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Flexible(child: Text('全部明细')),
                                        Icon(Icons.chevron_right_rounded),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Waves extends CustomPainter {
  const _Waves();
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .65
      ..color = const Color(0x35ffe6a2);
    for (int i = 0; i < 13; i++) {
      final y = h * .53 + i * 2.2;
      canvas.drawPath(
        Path()
          ..moveTo(-2, y)
          ..cubicTo(w * .32, y - 4, w * .59, h * .95, w + 5, i * 6 + 8),
        line,
      );
    }
  }

  @override
  bool shouldRepaint(_Waves oldDelegate) => false;
}

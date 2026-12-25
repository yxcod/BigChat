import 'dart:math' as math;
import 'package:flutter/material.dart';

/// The same jade shell as the admin ledger. Only prominent placements float.
class StarShell extends StatelessWidget {
  const StarShell({super.key, required this.size, this.animate = false});
  static const asset = 'assets/images/points/star_shell.png';
  final double size;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final icon = Image.asset(
      asset,
      width: size,
      height: size,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
    );
    if (!animate || MediaQuery.disableAnimationsOf(context)) return icon;
    return RepaintBoundary(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: math.pi * 6),
        duration: const Duration(milliseconds: 7200),
        child: icon,
        builder: (_, phase, child) => Transform.translate(
          offset: Offset(0, size * .03 * (math.cos(phase) - 1)),
          child: Transform.rotate(angle: math.sin(phase) * .10, child: child),
        ),
      ),
    );
  }
}

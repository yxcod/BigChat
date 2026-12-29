import 'package:flutter/material.dart';

import '../../features/star_shop/skin.dart';

class MediaProgressRing extends StatelessWidget {
  const MediaProgressRing({super.key, required this.progress});
  final double progress;

  @override
  Widget build(BuildContext context) {
    final normalized = progress.clamp(0.0, 1.0);
    final skin = ShopSkin.of(context);
    final spec = skin.spec;
    final hasSuite = skin.suite != 0;
    final ringColor = hasSuite ? spec.highlight : Colors.white;
    return Container(
      width: 62,
      height: 62,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: hasSuite
            ? spec.deep.withValues(alpha: 0.72)
            : const Color(0x99000000),
        border: Border.all(
          color: ringColor.withValues(alpha: hasSuite ? 0.45 : 0.22),
          width: 1,
        ),
        boxShadow: hasSuite
            ? [
                BoxShadow(
                  color: spec.accentLight.withValues(alpha: 0.32),
                  blurRadius: 12,
                ),
              ]
            : null,
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox.square(
            dimension: 48,
            child: CircularProgressIndicator(
              value: normalized,
              strokeWidth: 3.2,
              color: ringColor,
              backgroundColor: Colors.white24,
            ),
          ),
          Text(
            '${(normalized * 100).floor()}%',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

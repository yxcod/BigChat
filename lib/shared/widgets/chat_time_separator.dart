import 'package:flutter/material.dart';

import '../../features/star_shop/skin.dart';
import '../../model/messageModel.dart';
import 'jade_glass_scaffold.dart';

bool shouldShowChatTimeSeparator({
  required Message current,
  Message? previous,
  Duration threshold = const Duration(minutes: 5),
}) {
  if (previous == null) return true;
  final currentTime = DateTime.fromMillisecondsSinceEpoch(current.timestamp);
  final previousTime = DateTime.fromMillisecondsSinceEpoch(previous.timestamp);
  final changedDay =
      currentTime.year != previousTime.year ||
      currentTime.month != previousTime.month ||
      currentTime.day != previousTime.day;
  return changedDay || currentTime.difference(previousTime).abs() >= threshold;
}

class ChatTimeSeparator extends StatelessWidget {
  const ChatTimeSeparator({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final skin = ShopSkin.of(context);
    final spec = skin.spec;
    final hasSuite = skin.suite > 0;
    final tag = hasSuite ? spec.timeChannelTag : '';
    final displayLabel = tag.isNotEmpty ? '$label · $tag' : label;
    final accent = spec.accent(palette.isDark);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Center(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: hasSuite
                ? (palette.isDark
                      ? spec.deep.withValues(alpha: 0.72)
                      : palette.glassCardBg.withValues(alpha: 0.84))
                : palette.glassCardBg.withValues(
                    alpha: palette.isDark ? 0.72 : 0.78,
                  ),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: hasSuite
                  ? accent.withValues(alpha: palette.isDark ? 0.44 : 0.28)
                  : palette.glassCardBorder,
              width: 1,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (tag.isNotEmpty) ...[
                  Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: palette.isDark ? spec.highlight : accent,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  displayLabel,
                  style: TextStyle(
                    color: hasSuite && palette.isDark
                        ? spec.highlight.withValues(alpha: 0.86)
                        : palette.textSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    height: 1.15,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class FriendVerificationDivider extends StatelessWidget {
  const FriendVerificationDivider({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: palette.softChipBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: palette.softChipBorder, width: 1),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Text(
              '以上为验证消息',
              style: TextStyle(
                color: palette.textSecondary,
                fontSize: 12,
                height: 1.2,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../shared/widgets/jade_glass_scaffold.dart';
import '../data/effect_pack_manager.dart';
import '../domain/chat_effect_sticker.dart';

/// Interactive Jade Glass chat card rendered whenever a message is a
/// [ChatEffectSticker]. Tapping the card replays the full-screen effect.
class ChatEffectStickerBubble extends StatelessWidget {
  const ChatEffectStickerBubble({
    super.key,
    required this.sticker,
    required this.isMe,
    required this.onReplay,
  });

  final ChatEffectSticker sticker;
  final bool isMe;
  final VoidCallback onReplay;

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final bgStart = sticker.primaryColor.withValues(
      alpha: palette.isDark ? 0.24 : 0.14,
    );
    final bgEnd = sticker.secondaryColor.withValues(
      alpha: palette.isDark ? 0.18 : 0.10,
    );

    return Container(
      width: 196,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(bgStart, palette.glassCardBg),
            Color.alphaBlend(bgEnd, palette.glassCardBg),
          ],
        ),
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(20),
          topRight: const Radius.circular(20),
          bottomLeft: Radius.circular(isMe ? 20 : 6),
          bottomRight: Radius.circular(isMe ? 6 : 20),
        ),
        border: Border.all(
          color: sticker.primaryColor.withValues(
            alpha: palette.isDark ? 0.42 : 0.34,
          ),
          width: 1.1,
        ),
        boxShadow: [
          BoxShadow(
            color: sticker.primaryColor.withValues(alpha: 0.16),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey('chat_effect_bubble_${sticker.kind.name}'),
          onTap: () {
            HapticFeedback.lightImpact();
            onReplay();
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 13, 14, 11),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            sticker.primaryColor.withValues(alpha: 0.26),
                            sticker.secondaryColor.withValues(alpha: 0.18),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(15),
                        border: Border.all(
                          color: sticker.primaryColor.withValues(alpha: 0.35),
                          width: 0.9,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Builder(
                        builder: (_) {
                          final packThumb = EffectPackManager.instance
                              .thumbFile(sticker.id);
                          if (packThumb != null) {
                            return Padding(
                              padding: const EdgeInsets.all(3),
                              child: Image.file(
                                packThumb,
                                fit: BoxFit.contain,
                                errorBuilder: (_, _, _) => Text(
                                  sticker.emoji,
                                  style: const TextStyle(fontSize: 26),
                                ),
                              ),
                            );
                          }
                          if (sticker.assetPath != null) {
                            return Padding(
                              padding: const EdgeInsets.all(3),
                              child: Image.asset(
                                sticker.assetPath!,
                                fit: BoxFit.contain,
                                errorBuilder: (_, _, _) => Text(
                                  sticker.emoji,
                                  style: const TextStyle(fontSize: 26),
                                ),
                              ),
                            );
                          }
                          return Text(
                            sticker.emoji,
                            style: const TextStyle(fontSize: 26),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            sticker.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            sticker.subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: palette.textSecondary,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4.5,
                  ),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [sticker.primaryColor, sticker.secondaryColor],
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.play_arrow_rounded,
                        size: 14,
                        color: Colors.white,
                      ),
                      SizedBox(width: 3),
                      Text(
                        '点击播放全屏特效',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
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

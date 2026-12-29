import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../features/star_shop/skin.dart';
import '../../features/star_shop/themed_icons.dart';
import 'jade_glass_scaffold.dart';

/// Shared input row for private and group conversations.
///
/// The recording gesture still belongs to [editor]; this toolbar only keeps
/// the surrounding actions and spacing consistent between both chat pages.
class ChatComposerToolbar extends StatelessWidget {
  const ChatComposerToolbar({
    super.key,
    required this.editor,
    required this.isComposing,
    required this.isUploadingAudio,
    required this.isUploadingMedia,
    required this.onMedia,
    required this.onMore,
    required this.onSend,
    this.onEmoji,
    this.emojiPanelVisible = false,
    this.mediaProgress,
    this.imageUploadActive = false,
  });

  final Widget editor;
  final bool isComposing;
  final bool isUploadingAudio;
  final bool isUploadingMedia;
  final double? mediaProgress;
  final bool imageUploadActive;
  final VoidCallback onMedia;
  final VoidCallback onMore;
  final VoidCallback onSend;
  final VoidCallback? onEmoji;
  final bool emojiPanelVisible;

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final skin = ShopSkin.of(context);
    final actionGradient = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: skin.suite == 0
          ? const [Color(0xFF07C160), Color(0xFF10B981)]
          : skin.spec.buttonGradient(palette.isDark),
    );
    final actionIconColor = skin.suite != 0 && palette.isDark
        ? skin.spec.deep
        : Colors.white;
    return Row(
      children: [
        Expanded(child: editor),
        if (isUploadingAudio)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: palette.accentIcon,
              ),
            ),
          ),
        if (onEmoji != null) ...[
          const SizedBox(width: 6),
          _ComposerActionButton(
            key: const ValueKey('chat_emoji_button'),
            tooltip: emojiPanelVisible ? '收起表情' : '表情',
            icon: emojiPanelVisible
                ? Icons.keyboard_alt_outlined
                : Icons.sentiment_satisfied_alt_rounded,
            themedIcon: emojiPanelVisible ? null : ShopThemedIconKind.emoji,
            iconSize: 21,
            backgroundColor: emojiPanelVisible
                ? palette.tealTileBg
                : palette.emeraldTileBg,
            iconColor: emojiPanelVisible
                ? palette.tealIcon
                : palette.accentIcon,
            onPressed: onEmoji,
          ),
        ],
        const SizedBox(width: 6),
        _ComposerActionButton(
          key: const ValueKey('chat_media_button'),
          tooltip: '发送图片或视频',
          icon: Icons.camera_alt_outlined,
          themedIcon: ShopThemedIconKind.camera,
          iconSize: 21,
          backgroundColor: palette.emeraldTileBg,
          iconColor: palette.accentIcon,
          onPressed: isUploadingMedia || imageUploadActive ? null : onMedia,
          progress: isUploadingMedia ? mediaProgress : null,
          indeterminateProgress: isUploadingMedia && mediaProgress == null,
        ),
        const SizedBox(width: 6),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 210),
          switchInCurve: Curves.easeOutBack,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) => ScaleTransition(
            scale: Tween<double>(begin: 0.72, end: 1.0).animate(animation),
            child: RotationTransition(
              turns: Tween<double>(begin: -0.08, end: 0.0).animate(animation),
              child: FadeTransition(opacity: animation, child: child),
            ),
          ),
          child: isComposing
              ? _ComposerActionButton(
                  key: const ValueKey('chat_send_button'),
                  tooltip: '发送',
                  icon: Icons.send_rounded,
                  themedIcon: ShopThemedIconKind.send,
                  onSolidBackground: true,
                  iconSize: 20,
                  gradient: actionGradient,
                  iconColor: actionIconColor,
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    onSend();
                  },
                )
              : _ComposerActionButton(
                  key: const ValueKey('chat_more_button'),
                  tooltip: '更多',
                  icon: Icons.add_rounded,
                  themedIcon: ShopThemedIconKind.plus,
                  onSolidBackground: true,
                  iconSize: 22,
                  gradient: actionGradient,
                  iconColor: actionIconColor,
                  onPressed: onMore,
                ),
        ),
      ],
    );
  }
}

class _ComposerActionButton extends StatelessWidget {
  const _ComposerActionButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    required this.iconColor,
    this.themedIcon,
    this.onSolidBackground = false,
    this.backgroundColor,
    this.gradient,
    this.iconSize = 22,
    this.progress,
    this.indeterminateProgress = false,
  });

  final String tooltip;
  final IconData icon;
  final ShopThemedIconKind? themedIcon;
  final bool onSolidBackground;
  final VoidCallback? onPressed;
  final Color iconColor;
  final Color? backgroundColor;
  final Gradient? gradient;
  final double iconSize;
  final double? progress;
  final bool indeterminateProgress;

  @override
  Widget build(BuildContext context) {
    final disabled = onPressed == null;
    final skin = ShopSkin.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final glowColor = skin.suite == 0
        ? const Color(0x2E07C160)
        : skin.spec.accent(isDark).withValues(alpha: 0.36);
    return Tooltip(
      message: tooltip,
      child: Opacity(
        opacity: disabled && progress == null && !indeterminateProgress
            ? 0.55
            : 1,
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: gradient == null ? backgroundColor : null,
            gradient: gradient,
            shape: BoxShape.circle,
            boxShadow: gradient != null
                ? [
                    BoxShadow(
                      color: glowColor,
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Material(
            color: Colors.transparent,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onPressed,
              child: Center(
                child: progress != null || indeterminateProgress
                    ? SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(
                          value: indeterminateProgress ? null : progress,
                          strokeWidth: 2,
                          color: iconColor,
                        ),
                      )
                    : themedIcon != null
                    ? ShopThemedIcon(
                        kind: themedIcon!,
                        fallback: icon,
                        size: iconSize,
                        color: iconColor,
                        onSolidBackground: onSolidBackground,
                      )
                    : Icon(icon, size: iconSize, color: iconColor),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

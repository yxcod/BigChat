import 'dart:io';
import 'package:flutter/material.dart';

import '../../core/cache/app_image_cache.dart';
import '../../features/chat/application/chat_image_send.dart';
import '../../model/messageModel.dart';
import 'chat_image_bubble.dart';
import 'fullscreen_image_viewer.dart';
import 'media_progress_ring.dart';
import 'photo_preview.dart';

class ChatPhotoMessage extends StatelessWidget {
  const ChatPhotoMessage({
    super.key,
    required this.message,
    required this.remoteUrl,
    required this.borderRadius,
    this.maxWidth = 200,
  });

  final Message message;
  final String Function() remoteUrl;
  final BorderRadius borderRadius;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final local = ChatImageSend.of(message);
    final failed = message.isMe && message.status == MessageStatus.failed;
    final sending = message.isMe && message.status == MessageStatus.sending;
    if (local == null && (failed || sending)) {
      // A previous process may have exited before uploading the file.
      return const SizedBox(
        width: 120,
        height: 90,
        child: Center(child: Icon(Icons.broken_image_outlined)),
      );
    }
    final file = local == null ? null : FileImage(File(local.path));
    return GestureDetector(
      onTap: () => file == null
          ? showFullscreenPhoto(context, remoteUrl())
          : showFullscreenImage(context, imageProvider: file),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: Stack(
          alignment: Alignment.center,
          children: [
            PhotoPreview(
              image: file ?? AppImageCache.provider(remoteUrl()),
              placeholder: const SizedBox(width: 160, height: 120),
              maxDecodeSide: 768,
              builder: (provider) => ChatImageBubble(
                imageProvider: provider,
                borderRadius: borderRadius,
                maxWidth: maxWidth,
                showLoadingIndicator: !sending,
              ),
            ),
            if (local != null && sending)
              Positioned.fill(
                child: IgnorePointer(
                  child: ColoredBox(
                    color: const Color(0x28000000),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: ValueListenableBuilder<int>(
                          valueListenable: local.percent,
                          builder: (_, percent, _) =>
                              MediaProgressRing(progress: percent / 100),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'app_modal.dart';

import 'chat_keyboard.dart';

enum ChatMediaKind { image, video }

Future<ChatMediaKind?> showChatMediaPicker(
  BuildContext context, {
  required FocusNode editor,
  required bool capture,
}) {
  dismissChatKeyboard(context, editor);
  return showAppMenu<ChatMediaKind>(
    context: context,
    title: capture ? '拍摄' : '从相册选择',
    items: (sheetContext) => [
      ListTile(
        leading: const Icon(Icons.photo_outlined),
        title: Text(capture ? '拍摄照片' : '选择图片'),
        onTap: () => Navigator.pop(sheetContext, ChatMediaKind.image),
      ),
      ListTile(
        leading: const Icon(Icons.videocam_outlined),
        title: Text(capture ? '拍摄视频' : '选择视频'),
        onTap: () => Navigator.pop(sheetContext, ChatMediaKind.video),
      ),
    ],
  );
}

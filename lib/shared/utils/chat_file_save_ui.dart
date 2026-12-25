import 'package:flutter/material.dart';

import '../widgets/app_modal.dart';
import '../../core/media/chat_file.dart';
import '../../core/media/chat_file_saver.dart';

Future<void> saveChatFileWithFeedback(
  BuildContext context, {
  required ChatFilePayload payload,
  required String source,
}) async {
  final progress = ValueNotifier<double?>(null);
  OverlayEntry? progressEntry;

  void removeProgress() {
    progressEntry?.remove();
    progressEntry = null;
  }

  progressEntry = OverlayEntry(
    builder: (overlayContext) => Stack(
      children: [
        const Positioned.fill(
          child: ModalBarrier(dismissible: false, color: appModalBarrier),
        ),
        ValueListenableBuilder<double?>(
          valueListenable: progress,
          builder: (context, value, _) => AppDialog(
            title: Text(
              value == null ? '正在接收文件…' : '正在接收文件 ${(value * 100).round()}%',
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  payload.originalName,
                  textAlign: TextAlign.center,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 16),
                LinearProgressIndicator(
                  value: value,
                  borderRadius: BorderRadius.circular(4),
                ),
              ],
            ),
            actions: const [],
          ),
        ),
      ],
    ),
  );
  Overlay.of(context, rootOverlay: true).insert(progressEntry!);

  try {
    final saved = await const ChatFileSaver().save(
      source: source,
      fileName: payload.originalName,
      onProgress: (value) => progress.value = value,
      beforeChoosingLocation: () async => removeProgress(),
    );
    if (context.mounted && saved) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('文件已保存'), duration: Duration(seconds: 2)),
      );
    }
  } catch (_) {
    removeProgress();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('文件保存失败，请检查网络后重试'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  } finally {
    removeProgress();
    progress.dispose();
  }
}

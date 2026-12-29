import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import '../../core/network/large_transfer.dart';

import '../widgets/app_modal.dart';
import '../../core/media/chat_file.dart';
import '../../core/media/chat_file_saver.dart';

Future<void> saveChatFileWithFeedback(
  BuildContext context, {
  required ChatFilePayload payload,
  required String source,
}) async {
  final cancel = CancelToken();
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
              value == null
                  ? '正在接收文件…'
                  : value >= 0.99999 && value < 1
                  ? '正在检查文件…'
                  : '正在接收文件 ${(value * 100).floor()}%',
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
            actions: [
              AppModalAction(
                secondary: true,
                onPressed: () => cancel.cancel('手动停止下载'),
                child: const Text('停止下载'),
              ),
            ],
          ),
        ),
      ],
    ),
  );
  Overlay.of(context, rootOverlay: true).insert(progressEntry!);

  try {
    final saved = await const ChatFileSaver().save(
      source: source,
      cancelToken: cancel,
      expectedBytes: payload.sizeBytes,
      fileName: payload.originalName,
      onProgress: (value) => progress.value = value,
      beforeChoosingLocation: () async => removeProgress(),
    );
    if (context.mounted && saved) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('文件已保存'), duration: Duration(seconds: 2)),
      );
    }
  } catch (e) {
    removeProgress();
    if (cancel.isCancelled) return;
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e is TransferFailure ? e.message : '文件保存失败，请检查网络和可用空间后重试',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  } finally {
    removeProgress();
    progress.dispose();
  }
}

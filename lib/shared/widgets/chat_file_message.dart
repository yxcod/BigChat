import 'package:flutter/material.dart';

import '../../features/documents/preview.dart';
import '../../features/documents/document_source.dart';
import '../../features/documents/reader.dart';
import '../../utils/gloabl.dart';
import '../../app/theme/app_theme_context.dart';
import '../../core/media/chat_file.dart';

class ChatFileMessage extends StatelessWidget {
  const ChatFileMessage({
    super.key,
    required this.payload,
    this.fallbackOwner = '',
    this.privateMessageId,
    this.uploadProgress,
    this.uploadFailed = false,
  });

  final ChatFilePayload payload;
  final String fallbackOwner;
  final int? privateMessageId;
  final double? uploadProgress;
  final bool uploadFailed;

  @override
  Widget build(BuildContext context) {
    final progress = uploadProgress?.clamp(0.0, 1.0);
    final uploading = progress != null && progress < 1 && !uploadFailed;
    final percent = ((progress ?? 0) * 100).round();
    final ext = extension(payload.originalName);
    final (icon, color) = switch (ext) {
      'xls' ||
      'xlsx' ||
      'csv' => (Icons.grid_on_rounded, const Color(0xff168457)),
      'ppt' || 'pptx' => (Icons.slideshow_rounded, const Color(0xffd55b31)),
      'pdf' => (Icons.picture_as_pdf_rounded, const Color(0xffd44242)),
      _ => (Icons.description_rounded, const Color(0xff347bd8)),
    };
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: uploading || uploadFailed
          ? null
          : () {
              final g = GlobalUtil();
              previewDocument(
                context,
                DocumentSource(
                  name: payload.originalName,
                  account: g.userName ?? '',
                  url: g.getFileURL(
                    payload.ownerId.isEmpty ? fallbackOwner : payload.ownerId,
                    payload.storedName,
                  ),
                  size: payload.sizeBytes,
                  privateMessageId: privateMessageId,
                ),
              );
            },
      child: Container(
        width: 238,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: context.appSurface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: context.appDivider),
        ),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 52,
              decoration: BoxDecoration(
                color: color.withValues(alpha: .1),
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: Icon(icon, color: color, size: 29),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    payload.originalName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: context.appTextPrimary,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (uploadFailed)
                    const Text(
                      '发送失败',
                      style: TextStyle(color: Colors.redAccent, fontSize: 12),
                    )
                  else if (uploading) ...[
                    LinearProgressIndicator(
                      value: progress,
                      minHeight: 3,
                      borderRadius: BorderRadius.circular(2),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '正在发送 $percent%',
                      style: TextStyle(
                        color: context.appTextSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ] else
                    Text(
                      '${formatFileSize(payload.sizeBytes)} · ${officeTypes.contains(ext) || textTypes.contains(ext) || ext == 'pdf' ? '点击预览' : '打开文件'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: context.appTextSecondary,
                        fontSize: 12,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

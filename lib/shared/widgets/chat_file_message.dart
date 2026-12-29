import 'package:flutter/material.dart';

import '../../features/documents/preview.dart';
import '../../features/documents/document_source.dart';
import '../../features/documents/reader.dart';
import '../../utils/gloabl.dart';
import '../../core/media/chat_file.dart';
import '../../core/network/large_transfer.dart';
import '../../features/chat/application/chat_attachment_upload.dart';
import 'jade_glass_scaffold.dart';

class ChatFileMessage extends StatelessWidget {
  const ChatFileMessage({
    super.key,
    required this.payload,
    this.fallbackOwner = '',
    this.privateMessageId,
    this.uploadProgress,
    this.uploadSpeedBytesPerSecond,
    this.uploadFailed = false,
  });

  final ChatFilePayload payload;
  final String fallbackOwner;
  final int? privateMessageId;
  final double? uploadProgress;
  final double? uploadSpeedBytesPerSecond;
  final bool uploadFailed;

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final progress = uploadProgress?.clamp(0.0, 1.0);
    final uploading = progress != null && progress < 1 && !uploadFailed;
    final preparing =
        uploading && progress == 0 && payload.sizeBytes >= transferThreshold;
    final percent = ((progress ?? 0) * 100).floor();
    final speedText =
        uploading &&
            uploadSpeedBytesPerSecond != null &&
            uploadSpeedBytesPerSecond! > 0
        ? formatTransferSpeed(uploadSpeedBytesPerSecond!)
        : null;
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
          color: palette.glassCardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: palette.glassCardBorder, width: 1),
          boxShadow: [
            BoxShadow(
              color: palette.glassShadow,
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 52,
              decoration: BoxDecoration(
                color: color.withValues(alpha: .14),
                borderRadius: BorderRadius.circular(11),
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
                      color: palette.textPrimary,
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
                      value: preparing ? null : progress,
                      minHeight: 3.5,
                      color: palette.accentIcon,
                      backgroundColor: palette.softChipBg,
                      borderRadius: BorderRadius.circular(2),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            preparing ? '正在准备文件…' : '正在发送 $percent%',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: palette.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        if (speedText != null) ...[
                          const SizedBox(width: 6),
                          Text(
                            speedText,
                            key: const ValueKey('file_upload_speed'),
                            maxLines: 1,
                            style: TextStyle(
                              color: palette.accentIcon,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ] else
                    Text(
                      '${formatFileSize(payload.sizeBytes)} · ${officeTypes.contains(ext) || textTypes.contains(ext) || ext == 'pdf' ? '点击预览' : '打开文件'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.textSecondary,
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

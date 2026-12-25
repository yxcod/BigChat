import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme_context.dart';
import '../../../shared/widgets/app_modal.dart';

/// Shared by the inline comment row and the guestbook's swipe action.
Future<bool> confirmSpaceDeletion(
  BuildContext context, {
  required String kind,
  required String author,
  required String content,
  bool fromSwipe = false,
}) async {
  if (!fromSwipe) {
    final action = await showAppMenu<String>(
      context: context,
      title: '$kind操作',
      items: (sheet) => [
        ListTile(
          leading: const Icon(Icons.copy_rounded),
          title: const Text('复制'),
          onTap: () => Navigator.pop(sheet, 'copy'),
        ),
        ListTile(
          key: const Key('space_content_delete_action'),
          leading: const Icon(
            Icons.delete_outline_rounded,
            color: AppColors.danger,
          ),
          title: Text(
            '删除$kind',
            style: const TextStyle(color: AppColors.danger),
          ),
          onTap: () => Navigator.pop(sheet, 'delete'),
        ),
      ],
    );
    if (!context.mounted) return false;
    if (action == 'copy') {
      await Clipboard.setData(ClipboardData(text: content));
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('已复制')));
      }
      return false;
    }
    if (action != 'delete') return false;
  }
  return await showAppDialog<bool>(
        context: context,
        builder: (dialog) => AppDialog(
          title: Text('删除这条$kind？'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  vertical: 12,
                  horizontal: 14,
                ),
                decoration: BoxDecoration(
                  color: dialog.appSearchBackground,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      author,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: dialog.appTextSecondary,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      content,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        height: 1.45,
                        color: dialog.appTextPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '这条$kind删除后无法恢复。',
                style: TextStyle(
                  fontSize: 14,
                  height: 1.5,
                  color: dialog.appTextSecondary,
                ),
              ),
            ],
          ),
          actions: [
            AppModalAction(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('取消'),
            ),
            AppModalAction(
              key: const Key('confirm_space_content_delete'),
              destructive: true,
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('删除'),
            ),
          ],
        ),
      ) ??
      false;
}

import 'package:flutter/material.dart';
import 'app_modal.dart';

enum MessageActionType { copy, speaker, transcription, save, drive, delete, quote }

class MessageActionItem {
  const MessageActionItem({
    required this.type,
    required this.label,
    required this.icon,
  });

  final MessageActionType type;
  final String label;
  final IconData icon;
}

Future<MessageActionType?> showMessageActionMenu({
  required BuildContext context,
  required List<MessageActionItem> actions,
}) => showAppMenu<MessageActionType>(
  context: context,
  title: '消息操作',
  menuKey: const ValueKey('message_action_menu'),
  items: (sheet) => [
    for (final action in actions)
      ListTile(
        key: ValueKey('message_action_${action.type.name}'),
        iconColor: action.type == MessageActionType.delete
            ? Theme.of(sheet).colorScheme.error
            : null,
        textColor: action.type == MessageActionType.delete
            ? Theme.of(sheet).colorScheme.error
            : null,
        leading: Icon(action.icon),
        title: Text(action.label),
        onTap: () => Navigator.pop(sheet, action.type),
      ),
  ],
);

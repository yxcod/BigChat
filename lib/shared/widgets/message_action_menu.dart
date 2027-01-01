import 'package:flutter/material.dart';
import 'app_modal.dart';

/// Available only on delivered messages in a supported conversation.
class MessageInteractionScope extends InheritedWidget {
  const MessageInteractionScope({
    super.key,
    required this.open,
    required super.child,
  });
  final VoidCallback? open;
  static VoidCallback? of(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<MessageInteractionScope>()
      ?.open;
  @override
  bool updateShouldNotify(MessageInteractionScope oldWidget) =>
      oldWidget.open != open;
}

enum MessageActionType {
  copy,
  speaker,
  transcription,
  save,
  drive,
  delete,
  quote,
}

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
}) {
  final open = context
      .getInheritedWidgetOfExactType<MessageInteractionScope>()
      ?.open;
  return showAppMenu<MessageActionType>(
    context: context,
    title: '消息操作',
    menuKey: const ValueKey('message_action_menu'),
    items: (sheet) => [
      if (open != null)
        ListTile(
          leading: const Icon(Icons.add_reaction_outlined),
          title: const Text('消息互动'),
          onTap: () {
            Navigator.pop(sheet);
            open();
          },
        ),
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
}

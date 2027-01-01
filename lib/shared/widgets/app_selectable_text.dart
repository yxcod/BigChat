import 'package:flutter/material.dart';

import 'message_action_menu.dart';

class AppSelectableText extends StatelessWidget {
  const AppSelectableText(
    this.data, {
    super.key,
    this.style,
    this.onDelete,
    this.onQuote,
  });

  final String data;
  final TextStyle? style;
  final VoidCallback? onDelete;
  final VoidCallback? onQuote;

  @override
  Widget build(BuildContext context) {
    final open = MessageInteractionScope.of(context);
    return SelectableText(
      data,
      style: style,
      contextMenuBuilder: (context, editableTextState) {
        final items = <ContextMenuButtonItem>[
          ...editableTextState.contextMenuButtonItems.take(1),
          if (open != null)
            ContextMenuButtonItem(
              label: '互动',
              onPressed: () {
                editableTextState.hideToolbar();
                open();
              },
            ),
          ...editableTextState.contextMenuButtonItems.skip(1),
          if (onQuote != null)
            ContextMenuButtonItem(
              label: '引用',
              onPressed: () {
                editableTextState.hideToolbar();
                onQuote?.call();
              },
            ),
          if (onDelete != null)
            ContextMenuButtonItem(
              label: '删除',
              onPressed: () {
                editableTextState.hideToolbar();
                onDelete?.call();
              },
            ),
        ];
        return AdaptiveTextSelectionToolbar.buttonItems(
          anchors: editableTextState.contextMenuAnchors,
          buttonItems: items,
        );
      },
    );
  }
}

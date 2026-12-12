import 'dart:math' as math;
import 'package:flutter/material.dart';

enum _Action { settings, history, chat, leave }

/// Overlay just the local portrait's menu. The rest of the arena passes touches
/// directly to the WebView, including multi-finger input on the control pad.
class ArenaMenu extends StatelessWidget {
  const ArenaMenu({
    super.key,
    required this.onRight,
    required this.unread,
    required this.onOpen,
    required this.onClose,
    required this.onSettings,
    required this.onHistory,
    required this.onLeave,
    this.onChat,
  });

  final bool onRight, unread;
  final VoidCallback onOpen, onClose, onSettings, onHistory, onLeave;
  final VoidCallback? onChat;

  static const _gold = Color(0xffffda92);

  PopupMenuItem<_Action> _item(_Action action, IconData icon, String title) {
    final color = action == _Action.leave ? const Color(0xffffb49f) : _gold;
    return PopupMenuItem(
      value: action,
      height: 46,
      child: Row(
        children: [
          Badge(
            isLabelVisible: action == _Action.chat && unread,
            backgroundColor: const Color(0xffff4545),
            child: Icon(icon, size: 21, color: color),
          ),
          const SizedBox(width: 12),
          Text(
            title,
            style: TextStyle(color: color, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      // Use the same safe-area-relative dimensions as #hud and .side i in arena.css.
      final w = bounds.maxWidth, h = bounds.maxHeight;
      final portrait = math.min(w * .068, h * .13);
      final edge = math.max(0.0, w * .025 + portrait / 2 - 22);
      return Stack(
        children: [
          Positioned(
            // Keep the hit area clear of the layout editor toolbar on short phones.
            top: math.max(50.0, h * .014 + portrait),
            left: onRight ? null : edge,
            right: onRight ? edge : null,
            child: PopupMenuButton<_Action>(
              tooltip: '对战菜单',
              position: PopupMenuPosition.under,
              color: const Color(0xfa121e37),
              surfaceTintColor: Colors.transparent,
              elevation: 8,
              constraints: const BoxConstraints(minWidth: 128, maxWidth: 180),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: Color(0xffb79761)),
              ),
              onOpened: onOpen,
              onCanceled: onClose,
              onSelected: (action) {
                onClose();
                switch (action) {
                  case _Action.settings:
                    onSettings();
                  case _Action.history:
                    onHistory();
                  case _Action.chat:
                    onChat?.call();
                  case _Action.leave:
                    onLeave();
                }
              },
              itemBuilder: (_) => [
                _item(_Action.settings, Icons.tune_rounded, '设置'),
                _item(_Action.history, Icons.history_rounded, '对战记录'),
                if (onChat != null)
                  _item(_Action.chat, Icons.forum_outlined, '聊天'),
                const PopupMenuDivider(height: 5),
                _item(_Action.leave, Icons.logout_rounded, '离场'),
              ],
              child: SizedBox.square(
                dimension: 44,
                child: Center(
                  child: Badge(
                    isLabelVisible: unread && onChat != null,
                    backgroundColor: const Color(0xffff4545),
                    child: Container(
                      width: 38,
                      height: 25,
                      decoration: BoxDecoration(
                        color: const Color(0xe0121e37),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: _gold),
                        boxShadow: const [
                          BoxShadow(color: Colors.black38, blurRadius: 5),
                        ],
                      ),
                      child: const Icon(
                        Icons.more_horiz_rounded,
                        color: _gold,
                        size: 22,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

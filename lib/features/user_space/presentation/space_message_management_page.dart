import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../shared/widgets/user_avatar.dart';
import '../../../app/theme/app_theme_context.dart';
import '../data/user_space_repository.dart';
import '../domain/user_space.dart';
import 'space_content_actions.dart';

class SpaceMessageManagementPage extends StatefulWidget {
  const SpaceMessageManagementPage({
    super.key,
    required this.repository,
    required this.ownerUserName,
    required this.initialMessages,
    this.onDeleted,
  });

  final UserSpaceRepository repository;
  final String ownerUserName;
  final ValueChanged<String>? onDeleted;
  final List<SpaceGuestbookMessage> initialMessages;

  @override
  State<SpaceMessageManagementPage> createState() =>
      _SpaceMessageManagementPageState();
}

class _SpaceMessageManagementPageState
    extends State<SpaceMessageManagementPage> {
  late List<SpaceGuestbookMessage> _messages;
  final _busy = <String>{};
  String? _cursor;
  bool _loading = false;
  String get viewer => widget.repository.currentUserName;

  @override
  void initState() {
    super.initState();
    _messages = List.of(widget.initialMessages);
    if (_messages.length >= 50) _cursor = _messages.last.id;
  }

  Future<void> _older() async {
    if (_loading || _cursor == null) return;
    setState(() => _loading = true);
    try {
      final page = await widget.repository.fetchSpace(
        widget.ownerUserName,
        beforeMessageId: _cursor,
      );
      if (!mounted) return;
      final seen = {for (final message in _messages) message.id};
      final fresh = page.messages
          .where((message) => seen.add(message.id))
          .toList();
      _messages.addAll(fresh);
      _cursor = fresh.isNotEmpty && page.messages.length == 50
          ? page.messages.last.id
          : null;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('加载失败，请稍后重试')));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<bool> _delete(
    SpaceGuestbookMessage message, {
    bool swipe = false,
  }) async {
    final actor = viewer;
    if (!message.canDelete(actor) || !_busy.add(message.id)) return false;
    try {
      final ok = await confirmSpaceDeletion(
        context,
        kind: '留言',
        author: message.authorNickName,
        content: message.content,
        fromSwipe: swipe,
      );
      if (!mounted || !ok || viewer != actor) return false;
      await widget.repository.deleteMessage(message.id);
      if (viewer != actor) return false;
      widget.onDeleted?.call(message.id);
      if (!mounted) return false;
      if (!swipe) _remove(message.id);
      return true;
    } catch (error) {
      if (mounted) {
        final unavailable = error is UserSpaceApiException && error.code == 103;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(unavailable ? '留言已不存在或无权删除，请刷新后重试' : '留言删除失败，请稍后重试'),
          ),
        );
      }
      return false;
    } finally {
      _busy.remove(message.id);
    }
  }

  void _remove(String id) {
    setState(() => _messages.removeWhere((item) => item.id == id));
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('留言已删除')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.appPageBackground,
      appBar: AppBar(
        centerTitle: true,
        title: Text(viewer == widget.ownerUserName ? '留言管理' : '留言板'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(0.5),
          child: Divider(height: 0.5, color: context.appDivider),
        ),
      ),
      body: _messages.isEmpty && _cursor == null
          ? Center(
              child: Text(
                '暂时还没有留言',
                style: TextStyle(color: context.appTextSecondary),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
              itemCount: _messages.length + (_cursor == null ? 0 : 1),
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                if (index == _messages.length) {
                  return TextButton(
                    onPressed: _loading ? null : _older,
                    child: Text(_loading ? '加载中…' : '查看更早留言'),
                  );
                }
                final message = _messages[index];
                final key = ValueKey('space-message-${message.id}');
                if (!message.canDelete(viewer)) {
                  return _MessageCard(key: key, message: message);
                }
                return Dismissible(
                  key: key,
                  direction: DismissDirection.endToStart,
                  confirmDismiss: (_) => _delete(message, swipe: true),
                  onDismissed: (_) => _remove(message.id),
                  background: Container(
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 24),
                    decoration: BoxDecoration(
                      color: Colors.redAccent,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(
                      Icons.delete_outline,
                      color: Colors.white,
                    ),
                  ),
                  child: _MessageCard(
                    message: message,
                    onActions: () => _delete(message),
                  ),
                );
              },
            ),
    );
  }
}

class _MessageCard extends StatelessWidget {
  const _MessageCard({super.key, required this.message, this.onActions});
  final VoidCallback? onActions;

  final SpaceGuestbookMessage message;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onLongPress: onActions,
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: context.appSurface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            UserAvatar(imageUrl: message.authorAvatarUrl, radius: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          message.authorNickName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      if (onActions != null)
                        IconButton(
                          key: ValueKey('message-actions-${message.id}'),
                          onPressed: onActions,
                          tooltip: '留言操作',
                          icon: Icon(
                            Icons.more_horiz_rounded,
                            color: context.appTextSecondary,
                          ),
                          constraints: const BoxConstraints(
                            minHeight: 36,
                            minWidth: 40,
                          ),
                          padding: EdgeInsets.zero,
                        ),
                    ],
                  ),
                  const SizedBox(height: 9),
                  Text(
                    message.content,
                    style: TextStyle(
                      color: context.appTextPrimary,
                      fontSize: 15,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 9),
                  Text(
                    DateFormat('MM-dd HH:mm').format(message.createdAt),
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

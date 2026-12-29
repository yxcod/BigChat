import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../shared/widgets/jade_glass_scaffold.dart';
import '../../../shared/widgets/user_avatar.dart';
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
    final palette = JadeGlassPalette.of(context);
    return JadeGlassPageScaffold(
      title: viewer == widget.ownerUserName ? '留言管理' : '留言板',
      body: _messages.isEmpty && _cursor == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: JadeGlassCard(
                  radius: 24,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 28,
                    vertical: 30,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          color: palette.emeraldTileBg,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.forum_outlined,
                          size: 30,
                          color: palette.accentIcon,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        '暂时还没有留言',
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          : ListView.separated(
              padding: EdgeInsets.fromLTRB(
                12,
                8,
                12,
                MediaQuery.paddingOf(context).bottom + 28,
              ),
              itemCount: _messages.length + (_cursor == null ? 0 : 1),
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                if (index == _messages.length) {
                  return TextButton(
                    onPressed: _loading ? null : _older,
                    style: TextButton.styleFrom(
                      foregroundColor: palette.accentIcon,
                    ),
                    child: Text(_loading ? '加载中…' : '查看更早留言'),
                  );
                }
                final message = _messages[index];
                final key = ValueKey('space-message-${message.id}');
                if (!message.canDelete(viewer)) {
                  return _MessageCard(
                    key: key,
                    message: message,
                    palette: palette,
                  );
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
                      color: palette.dangerFg,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Icon(
                      Icons.delete_outline_rounded,
                      color: Colors.white,
                    ),
                  ),
                  child: _MessageCard(
                    message: message,
                    palette: palette,
                    onActions: () => _delete(message),
                  ),
                );
              },
            ),
    );
  }
}

class _MessageCard extends StatelessWidget {
  const _MessageCard({
    super.key,
    required this.message,
    required this.palette,
    this.onActions,
  });

  final VoidCallback? onActions;
  final SpaceGuestbookMessage message;
  final JadeGlassPalette palette;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onLongPress: onActions,
      child: JadeGlassCard(
        radius: 18,
        padding: const EdgeInsets.all(15),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(1.5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: palette.glassCardBorder, width: 1),
              ),
              child: UserAvatar(imageUrl: message.authorAvatarUrl, radius: 22),
            ),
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
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (onActions != null)
                        IconButton(
                          key: ValueKey('message-actions-${message.id}'),
                          onPressed: onActions,
                          tooltip: '留言操作',
                          icon: Icon(
                            Icons.more_horiz_rounded,
                            color: palette.textSecondary,
                          ),
                          constraints: const BoxConstraints(
                            minHeight: 36,
                            minWidth: 40,
                          ),
                          padding: EdgeInsets.zero,
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    message.content,
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 15,
                      height: 1.48,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    DateFormat('MM-dd HH:mm').format(message.createdAt),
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

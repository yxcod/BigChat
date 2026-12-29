import 'dart:async';
import 'package:flutter/material.dart';
import '../../api/getConversationAPI.dart';
import '../../api/getGroupInfoAPI.dart';
import '../../api/groupChatRecordAPI.dart';
import '../../model/groupInfoModel.dart';
import '../../model/messageModel.dart';
import '../../shared/widgets/jade_glass_scaffold.dart';
import '../../utils/friend_sort_util.dart';
import '../../utils/gloabl.dart';
import '../../utils/WebSocketManager.dart';
import '../chat/data/conversation_snapshot_store.dart';
import '../groups/data/group_data_cache.dart';
import '../privacy/application/privacy_settings_service.dart';
import 'game_room.dart';

class InviteTarget {
  final String id, name;
  final bool group;
  final int recent;
  const InviteTarget(this.id, this.name, this.group, this.recent);
  static int compare(InviteTarget a, InviteTarget b) {
    final time = b.recent.compareTo(a.recent);
    return time != 0
        ? time
        : FriendSortUtil.compare(
            leftOnline: false,
            leftDisplayName: a.name,
            leftUserName: a.id,
            rightOnline: false,
            rightDisplayName: b.name,
            rightUserName: b.id,
          );
  }
}

class InvitePicker extends StatefulWidget {
  final GameInvite invite;
  const InvitePicker(this.invite, {super.key});
  @override
  State<InvitePicker> createState() => _InvitePickerState();
}

class _InvitePickerState extends State<InvitePicker> {
  final me = GlobalUtil().userName ?? '';
  final recent = <String, int>{};
  late List<GroupInfoModel> groups;
  InviteTarget? selection;
  bool sending = false;
  @override
  void initState() {
    super.initState();
    groups = GroupDataCache().loadGroups(me);
    for (final c in ConversationSnapshotStore().load(me)) {
      recent['${c['isGroup'] == true}:${c['userName']}'] =
          c['updateTime'] as int? ?? 0;
    }
    _refresh();
  }

  Future<void> _refresh() async {
    Future<void> load(Future<void> Function() read) async {
      try {
        await read();
        if (mounted) setState(() {});
      } catch (_) {
        /* Keep the locally available contacts. */
      }
    }

    await Future.wait([
      load(() async {
        groups = await getGroups(me);
      }),
      load(() async {
        for (final c in await getConversationApi(me)) {
          final id = c.user1Id == me ? c.user2Id : c.user1Id;
          recent['false:$id'] = c.updateTime;
        }
      }),
      load(() async {
        for (final c in await getGroupConversations(me)) {
          recent['true:${c.groupId}'] = c.updateTime;
        }
      }),
    ]);
  }

  List<InviteTarget> get targets {
    final items = <InviteTarget>[];
    for (final f in GlobalUtil().userInfoModel.friendListData ?? []) {
      final String id = f.userName ?? '';
      if (id.isEmpty || id == me) continue;
      final name = [
        f.remarks,
        f.nickName,
        id,
      ].whereType<String>().firstWhere((v) => v.trim().isNotEmpty);
      items.add(InviteTarget(id, name, false, recent['false:$id'] ?? 0));
    }
    for (final g in groups) {
      items.add(
        InviteTarget(
          '${g.groupId}',
          g.groupName,
          true,
          recent['true:${g.groupId}'] ?? 0,
        ),
      );
    }
    return items..sort(InviteTarget.compare);
  }

  Future<void> send() async {
    final target = selection;
    if (target == null || sending) return;
    setState(() => sending = true);
    try {
      await sendGameInvite(widget.invite, target);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
        setState(() => sending = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final items = targets;
    return JadeGlassPageScaffold(
      title: '发送游戏邀请',
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: JadeGlassCard(
                          radius: 24,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 28,
                            vertical: 30,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              JadeGlassIconBox(
                                icon: Icons.sports_esports_outlined,
                                background: palette.emeraldTileBg,
                                color: palette.accentIcon,
                                size: 56,
                                radius: 18,
                                iconSize: 28,
                              ),
                              const SizedBox(height: 14),
                              Text(
                                '暂无可邀请的好友或群聊',
                                style: TextStyle(
                                  color: palette.textSecondary,
                                  fontSize: 14.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 16),
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (_, i) {
                        final t = items[i],
                            selected =
                                t.id == selection?.id &&
                                t.group == selection?.group;
                        return JadeGlassCard(
                          radius: 18,
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: sending
                                  ? null
                                  : () => setState(() => selection = t),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                child: Row(
                                  children: [
                                    JadeGlassIconBox(
                                      icon: t.group
                                          ? Icons.groups_outlined
                                          : Icons.person_outline_rounded,
                                      background: t.group
                                          ? palette.tealTileBg
                                          : palette.emeraldTileBg,
                                      color: t.group
                                          ? palette.tealIcon
                                          : palette.accentIcon,
                                      size: 40,
                                      radius: 13,
                                      iconSize: 21,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            t.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: palette.textPrimary,
                                              fontSize: 15.5,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          if (t.group) ...[
                                            const SizedBox(height: 3),
                                            Text(
                                              '群聊',
                                              style: TextStyle(
                                                color: palette.textSecondary,
                                                fontSize: 12.5,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Icon(
                                      selected
                                          ? Icons.check_circle_rounded
                                          : Icons.circle_outlined,
                                      color: selected
                                          ? palette.accentIcon
                                          : palette.textSecondary.withValues(
                                              alpha: 0.5,
                                            ),
                                      size: 22,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
              child: SizedBox(
                width: double.infinity,
                height: 50,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: palette.accentIcon,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: palette.accentIcon.withValues(
                      alpha: 0.36,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onPressed: selection == null || sending ? null : send,
                  child: Text(sending ? '正在发送…' : '确认发送'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> sendGameInvite(GameInvite invite, InviteTarget target) =>
    sendConversationCard(invite.content, target);

Future<void> sendConversationCard(String text, InviteTarget target) async {
  final global = GlobalUtil(),
      socket = WebSocketManager(),
      privacy = PrivacySettingsService.instance;
  final me = global.userName ?? '';
  if (me.isEmpty || !socket.isConnected) throw const GameError('offline');
  final id = DateTime.now().millisecondsSinceEpoch;
  final session = target.group
      ? target.id
      : GlobalUtil.generateSessionId(me, target.id);
  final key = target.group
      ? GlobalUtil.groupConversationKey(target.id)
      : target.id;
  final ack = Completer<bool>();
  final sub = socket.addMessageListener((e) {
    if (e is! Map || ack.isCompleted) return;
    if (target.group &&
        e['type'] == 'groupChatCallback' &&
        '${e['clientMsgId']}' == '$id') {
      ack.complete(e['code'] == 100);
    }
    if (!target.group &&
        e['type'] == 'delivery_ack' &&
        '${e['msgId']}' == '$id') {
      ack.complete(e['status'] != 'failed');
    }
  });
  try {
    if (!socket.send({
      'type': target.group ? 'groupChat' : 'chat',
      'msgId': id,
      'msgType': 1,
      'msgContent': text,
      'sendUserId': me,
      'receiveId': target.group ? int.parse(target.id) : target.id,
      'sessionId': session,
      'sendTime': id,
      'readTime': 0,
      'receiveType': target.group ? 2 : 1,
      'extendInfo': '{}',
      'msgStatus': 1,
      if (privacy.enabled) ...{
        'privacyMode': true,
        'privacyReadDelaySeconds': privacy.settings.readDestroySeconds,
        'privacyUnreadDelaySeconds': privacy.settings.unreadDestroySeconds,
      },
    })) {
      throw const GameError('offline');
    }
    global.addMessage(
      key,
      Message(
        msgId: id,
        content: text,
        isMe: true,
        time: GlobalUtil.formatChatTimestamp(id),
        isRead: false,
        conversationId: session,
        status: MessageStatus.sending,
        senderId: me,
        timestamp: id,
        isPrivacy: privacy.enabled,
        privacyReadDelaySeconds: privacy.settings.readDestroySeconds,
        privacyUnreadDelaySeconds: privacy.settings.unreadDestroySeconds,
      ),
    );
    if (!await ack.future.timeout(
      const Duration(seconds: 10),
      onTimeout: () => throw const GameError('delivery_timeout'),
    )) {
      throw const GameError('delivery');
    }
  } finally {
    sub.cancel();
  }
}

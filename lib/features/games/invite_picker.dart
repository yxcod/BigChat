import 'dart:async';
import 'package:flutter/material.dart';
import '../../api/getConversationAPI.dart';
import '../../api/getGroupInfoAPI.dart';
import '../../api/groupChatRecordAPI.dart';
import '../../model/groupInfoModel.dart';
import '../../model/messageModel.dart';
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
    final items = targets;
    return Scaffold(
      appBar: AppBar(title: const Text('发送游戏邀请')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: items.isEmpty
                  ? const Center(child: Text('暂无可邀请的好友或群聊'))
                  : ListView.builder(
                      itemCount: items.length,
                      itemBuilder: (_, i) {
                        final t = items[i],
                            selected =
                                t.id == selection?.id &&
                                t.group == selection?.group;
                        return ListTile(
                          leading: Icon(
                            t.group
                                ? Icons.groups_outlined
                                : Icons.person_outline,
                          ),
                          title: Text(t.name),
                          subtitle: t.group ? const Text('群聊') : null,
                          trailing: Icon(
                            selected
                                ? Icons.check_circle
                                : Icons.circle_outlined,
                            color: selected
                                ? Theme.of(context).colorScheme.primary
                                : null,
                          ),
                          onTap: sending
                              ? null
                              : () => setState(() => selection = t),
                        );
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: FilledButton(
                onPressed: selection == null || sending ? null : send,
                child: Text(sending ? '正在发送…' : '确认发送'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> sendGameInvite(GameInvite invite, InviteTarget target) async {
  final global = GlobalUtil(),
      socket = WebSocketManager(),
      privacy = PrivacySettingsService.instance;
  final me = global.userName ?? '';
  if (me.isEmpty || !socket.isConnected) throw const GameError('offline');
  final id = DateTime.now().millisecondsSinceEpoch, text = invite.content;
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

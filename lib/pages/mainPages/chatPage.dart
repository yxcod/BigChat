import 'package:flutter_base/features/flash/flash.dart';
import 'package:flutter_base/features/circle/circle.dart'
    show
        CircleMemberLevelCache,
        CircleNoticeAckStore,
        parseCircleNoticePreview;
import 'package:flutter_base/features/drive/drive.dart' show isDriveCard;
import 'package:flutter_base/features/plans/plans.dart' show isPlanCard;
import '../../features/star_shop/skin.dart';
import '../../features/spark/spark_store.dart';
import '../../features/spark/spark_widgets.dart';
import 'package:flutter_base/features/points/point_message.dart';
import '../../features/notices/system_inbox.dart';
import '../../features/notices/system_notice_page.dart';
import '../../features/calls/application/call_coordinator.dart';
import '../../features/games/game_room.dart';
import '../../features/chat_effects/domain/chat_effect_sticker.dart';
import 'package:flutter/material.dart';
import 'dart:async';
import '../../model/conversationModel.dart';
import '../../api/getConversationAPI.dart';
import '../../utils/gloabl.dart';
import '../../model/friendInfoModel.dart';
import '../../model/messageModel.dart';
import '../../core/media/voice_message.dart';
import '../../model/groupConversationModel.dart';
import '../../api/groupChatRecordAPI.dart';
import '../../api/getGroupInfoAPI.dart';
import '../../model/groupInfoModel.dart';
import '../../model/groupMemberModel.dart';
import '../../utils/chat_search_util.dart';
import '../../utils/WebSocketManager.dart';
import '../../shared/widgets/user_avatar.dart';
import '../../core/config/refresh_intervals.dart';
import '../../features/chat/domain/chat_realtime_event.dart';
import '../../features/chat/domain/chat_message_mapper.dart';
import '../../features/chat/domain/read_all_policy.dart';
import '../../features/chat/data/hidden_conversations_store.dart';
import '../../features/chat/data/pinned_conversations_store.dart';
import '../../features/chat/data/conversation_snapshot_store.dart';
import '../../shared/widgets/swipe_action_cell.dart';
import '../../shared/widgets/jade_glass_effects.dart';
import '../../shared/widgets/jade_glass_scaffold.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme_context.dart';
import 'package:flutter/services.dart';
import '../../utils/presence_event.dart';
import '../../features/groups/data/group_data_cache.dart';
import '../../features/groups/application/group_notification_settings_service.dart';
import '../../features/privacy/domain/privacy_message_policy.dart';

class Chatpage extends StatefulWidget {
  final List<Chat> chatList;
  final Function(int)? onUnreadCountChanged;
  final bool autoRefresh;
  final NoticeRequest loadNotices;
  final ConversationSnapshotStore? conversationSnapshotStore;
  final Future<List<ConversationModel>> Function(String) loadPrivate;
  final Future<List<GroupConversationModel>> Function(String) loadGroupChats;
  final Future<List<GroupInfoModel>> Function(String) loadGroups;

  const Chatpage({
    super.key,
    required this.chatList,
    this.onUnreadCountChanged,
    this.autoRefresh = true,
    this.loadNotices = requestNotices,
    this.conversationSnapshotStore,
    this.loadPrivate = getConversationApi,
    this.loadGroupChats = getGroupConversations,
    this.loadGroups = getGroups,
  });

  @override
  State<Chatpage> createState() => _ChatpageState();
}

class _ChatpageState extends State<Chatpage> with WidgetsBindingObserver {
  final List<Chat> _chats = [];
  late final SystemInbox _inbox;
  WebSocketStatusSubscription? _noticeConnection;

  void _inboxChanged() {
    if (!mounted || !_inbox.active) return;
    setState(() {});
    _notifyUnreadCountChanged();
  }

  Timer? _fallbackRefreshTimer;
  Timer? _refreshDebounceTimer;
  WebSocketMessageSubscription? _messageSubscription;
  StreamSubscription<String>? _clearedSubscription;
  GlobalUtil globalUtil = GlobalUtil();
  bool _isFetchingConversations = false;
  bool _refreshPending = false;
  final _changedDuringRefresh = <String>{};
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _conversationScrollController = ScrollController();
  String _searchQuery = '';
  final HiddenConversationsStore _hiddenConversationsStore =
      HiddenConversationsStore();
  final PinnedConversationsStore _pinnedConversationsStore =
      PinnedConversationsStore();
  late final ConversationSnapshotStore _conversationSnapshotStore =
      widget.conversationSnapshotStore ?? ConversationSnapshotStore();
  Map<String, int> _hiddenConversations = {};
  String _hiddenConversationsOwner = '';
  Map<String, int> _pinnedConversations = {};
  String _pinnedConversationsOwner = '';
  final Set<int> _locallyReadGroupIds = {};
  final GroupNotificationSettingsService _groupNotificationSettings =
      GroupNotificationSettingsService.instance;
  bool _isMarkingAllRead = false;
  // 头像 URL 缓存，用于避免重复加载
  final Map<String, String> _avatarCache = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    flash.addListener(_notifyUnreadCountChanged);
    if (widget.autoRefresh) unawaited(flash.sync());
    _inbox = SystemInbox(
      globalUtil.userName ?? '',
      request: widget.loadNotices,
    );
    _inbox.addListener(_inboxChanged);
    globalUtil.privacyMessagesRevision.addListener(_refreshPrivacyMessages);
    _groupNotificationSettings.addListener(
      _handleGroupNotificationSettingsChanged,
    );
    CircleNoticeAckStore.instance.addListener(_handleNoticeAckChanged);
    _loadPinnedConversationsSync();
    _chats.addAll(
      sortChatsByLatest(
        (widget.chatList.isNotEmpty
                ? widget.chatList
                : _restoreConversationSnapshot())
            .map(_applyGroupNotificationSetting)
            .map(_applyPinState),
      ),
    );
    _clearedSubscription = globalUtil.clearedConversations.listen(_onCleared);
    if (!widget.autoRefresh) return;
    // 延迟到构建完成后执行需要setState的操作
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      _notifyUnreadCountChanged();
      unawaited(_inbox.refresh());
      await _groupNotificationSettings.ensureCurrentUserLoaded();
      await _ensureHiddenConversationsLoaded();
      if (!mounted) return;
      fetchConversations();
      _startFallbackRefreshTimer();
    });

    _noticeConnection = WebSocketManager().addStatusListener((status) {
      if (status == WebSocketStatus.connected) {
        _inbox.invalidate();
        if (widget.autoRefresh) unawaited(flash.sync());
      }
    });
    _messageSubscription = WebSocketManager().addMessageListener(
      handleWebSocketMessage,
    );

    // 注册未读消息数变化的回调
    globalUtil.onUnreadCountChanged = _updateChatUnreadCount;
  }

  void _onCleared(String conversation) {
    final owner = globalUtil.userName;
    if (!mounted || owner == null) return;
    final key = conversation.startsWith('group:')
        ? conversation
        : 'private:$conversation';
    if (_isFetchingConversations) _changedDuringRefresh.add(key);
    if (!_chats.any((chat) => _hiddenKey(chat) == key)) return;
    setState(() {
      _chats.removeWhere((chat) => _hiddenKey(chat) == key);
      _notifyUnreadCountChanged();
    });
    unawaited(_saveSnapshot(owner));
  }

  List<Chat> _restoreConversationSnapshot() {
    final owner = globalUtil.userName?.trim() ?? '';
    if (owner.isEmpty) return const [];
    _hiddenConversationsOwner = owner;
    _hiddenConversations = _hiddenConversationsStore.load(owner);
    _loadPinnedConversationsSync();
    return _conversationSnapshotStore
        .load(owner)
        .map(Chat.fromCacheJson)
        .where((chat) => chat.userName.isNotEmpty)
        .where((chat) {
          return !_hiddenConversationsStore.shouldHide(
            _hiddenConversations,
            _hiddenKey(chat),
            chat.updateTime,
          );
        })
        .toList(growable: false);
  }

  void _refreshPrivacyMessages() {
    if (!mounted) return;
    // 销毁隐私消息后重新以服务端会话摘要为底，再叠加仍存活的内存消息，
    // 避免会话列表继续显示已经销毁的隐私内容。
    if (widget.autoRefresh) {
      unawaited(fetchConversations());
    } else {
      setState(() {});
    }
  }

  Message? _latestPrivacyMessage(String conversationKey) {
    Message? latest;
    for (final message in globalUtil.getChatRecords(conversationKey)) {
      if (!message.isPrivacy) continue;
      if (latest == null ||
          message.timestamp > latest.timestamp ||
          (message.timestamp == latest.timestamp &&
              message.msgId > latest.msgId)) {
        latest = message;
      }
    }
    return latest;
  }

  String _conversationTime(int timestamp) {
    final formatted = GlobalUtil.formatTimestamp(timestamp);
    return formatted.length >= 16 ? formatted.substring(11, 16) : formatted;
  }

  String _messageSenderLabel(Chat chat, Message message) {
    if (message.groupSystemEvent != null) return '';
    final senderId = message.senderId?.trim() ?? '';
    if (senderId.isEmpty) return chat.lastSenderName ?? '';
    if (senderId == globalUtil.userName) return '我';
    if (chat.isGroup) {
      final groupId = int.tryParse(chat.userName) ?? 0;
      for (final member in globalUtil.getGroupMembers(groupId)) {
        if (member.userId == senderId &&
            member.groupNickName.trim().isNotEmpty) {
          return member.groupNickName.trim();
        }
      }
    }
    return _messageSenderLabelForFriend(
      globalUtil.getFriendInfoByUserName(senderId),
      senderId,
    );
  }

  Chat _applyPrivacyConversationPreview(Chat chat) {
    final conversationKey = chat.isGroup
        ? GlobalUtil.groupConversationKey(chat.userName)
        : chat.userName;
    final message = _latestPrivacyMessage(conversationKey);
    if (message == null || message.timestamp < chat.updateTime) return chat;
    return chat.copyWith(
      lastMessage: privacyMessagePreviewLabel,
      time: _conversationTime(message.timestamp),
      updateTime: message.timestamp,
      clearLastSenderName: chat.isGroup,
    );
  }

  Chat _applyConversationPreview(Chat chat) {
    final conversationKey = chat.isGroup
        ? GlobalUtil.groupConversationKey(chat.userName)
        : chat.userName;
    if (!globalUtil.hasLocallyDeletedMessages(conversationKey)) {
      return _applyPrivacyConversationPreview(chat);
    }
    return applyVisibleLocalMessagePreview(
      chat,
      globalUtil.getChatRecords(conversationKey),
      senderLabel: chat.isGroup
          ? (message) => _messageSenderLabel(chat, message)
          : null,
    );
  }

  void _refreshLocalConversationPreviews() {
    if (!mounted) return;
    setState(() {
      for (var index = 0; index < _chats.length; index++) {
        _chats[index] = _applyPinState(_applyConversationPreview(_chats[index]));
      }
      _sortChatsInPlace();
    });
  }

  // 首条消息先入列表，不能依赖下一轮 HTTP 刷新或已有会话。
  void _showIncomingMessage(String key, Message message, {int? groupId}) {
    if (!mounted) return;
    final group = groupId != null;
    final id = groupId?.toString() ?? key;
    final index = _chats.indexWhere(
      (c) => c.isGroup == group && c.userName == id,
    );
    Chat chat;
    if (index >= 0) {
      chat = _chats[index];
    } else if (groupId != null) {
      final info = GroupDataCache()
          .loadGroups(globalUtil.userName ?? '')
          .where((g) => g.groupId == groupId)
          .firstOrNull;
      chat = Chat(
        name: info?.groupName ?? '未知群聊',
        avatar: globalUtil.getImageURL(id, info?.groupAvatar ?? ''),
        userName: id,
        isGroup: true,
        lastMessage: '',
        time: '',
        unreadCount: 0,
        updateTime: 0,
      );
    } else {
      final friend = globalUtil.getFriendInfoByUserName(id);
      chat = Chat(
        name: _messageSenderLabelForFriend(friend, id),
        avatar: globalUtil.getImageURL(id, friend.avatar ?? 'head.jpg'),
        userName: id,
        isOnline: friend.isOnline ?? false,
        lastMessage: '',
        time: '',
        unreadCount: 0,
        updateTime: 0,
      );
    }
    final muted =
        groupId != null && _groupNotificationSettings.isMuted(groupId);
    final count = muted
        ? chat.rawUnreadCount + 1
        : globalUtil.getUnreadCount(key);
    final next = message.timestamp < chat.updateTime
        ? chat
        : chat.copyWith(
            lastMessage: message.isPrivacy
                ? privacyMessagePreviewLabel
                : message.messageType == MessageType.text &&
                      message.videoCallRecord == null
                ? _chatPreview(message.content)
                : messageQuotePreview(message),
            time: _conversationTime(message.timestamp),
            updateTime: message.timestamp,
            lastSenderName: group ? _messageSenderLabel(chat, message) : null,
            clearLastSenderName: message.isPrivacy,
            mentionedMe:
                !message.isPrivacy &&
                message.mentions.any((m) => m.userId == globalUtil.userName),
          );
    if (_isFetchingConversations) _changedDuringRefresh.add(_hiddenKey(chat));
    setState(() {
      if (index >= 0) _chats.removeAt(index);
      _chats.add(
        _applyPinState(
          next.copyWith(
            unreadCount: muted ? 0 : count,
            rawUnreadCount: count,
            isMuted: muted,
            hasMutedUnread: muted && count > 0,
          ),
        ),
      );
      _sortChatsInPlace();
      _notifyUnreadCountChanged();
    });
  }

  String _messageSenderLabelForFriend(FriendInfoModel friend, String id) {
    final remark = friend.remarks?.trim() ?? '';
    if (remark.isNotEmpty) return remark;
    final nickname = friend.nickName?.trim() ?? '';
    return nickname.isNotEmpty ? nickname : id;
  }

  Chat _applyGroupNotificationSetting(Chat chat) {
    if (!chat.isGroup) return chat;
    final groupId = int.tryParse(chat.userName) ?? 0;
    final muted = _groupNotificationSettings.isMuted(groupId);
    final rawUnreadCount = chat.rawUnreadCount;
    return chat.copyWith(
      isMuted: muted,
      unreadCount: muted ? 0 : rawUnreadCount,
      hasMutedUnread: muted && rawUnreadCount > 0,
    );
  }

  void _handleGroupNotificationSettingsChanged() {
    if (!mounted) return;
    setState(() {
      for (var index = 0; index < _chats.length; index++) {
        _chats[index] = _applyGroupNotificationSetting(_chats[index]);
      }
      _notifyUnreadCountChanged();
    });
    if (widget.autoRefresh) unawaited(fetchConversations());
  }

  void _handleNoticeAckChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    flash.removeListener(_notifyUnreadCountChanged);
    globalUtil.privacyMessagesRevision.removeListener(_refreshPrivacyMessages);
    _groupNotificationSettings.removeListener(
      _handleGroupNotificationSettingsChanged,
    );
    CircleNoticeAckStore.instance.removeListener(_handleNoticeAckChanged);
    _fallbackRefreshTimer?.cancel();
    _refreshDebounceTimer?.cancel();
    _noticeConnection?.cancel();
    _inbox.dispose();
    _messageSubscription?.cancel();
    _clearedSubscription?.cancel();
    if (globalUtil.onUnreadCountChanged == _updateChatUnreadCount) {
      globalUtil.onUnreadCountChanged = null;
    }
    _searchController.dispose();
    _conversationScrollController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !widget.autoRefresh) return;
    _inbox.invalidate();
    unawaited(flash.sync());
    // 后台期间 WebSocket 可能被系统挂起；恢复后立即从服务端补拉，
    // 保证文件、视频等大消息不会看起来像“被吞掉”。
    unawaited(fetchConversations());
  }

  void _startFallbackRefreshTimer() {
    _fallbackRefreshTimer?.cancel();
    _fallbackRefreshTimer = RefreshIntervals.background(
      RefreshIntervals.conversationFallback,
      (_) {
        if (mounted && !(globalUtil.isChatting ?? false)) {
          fetchConversations();
        }
      },
    );
  }

  void handleWebSocketMessage(dynamic message) {
    if (message is! Map<String, dynamic>) {
      return;
    }
    if (message['type'] == 'systemNoticeChanged') {
      _inbox.invalidate();
      return;
    }
    if (message['type'] == 'privacyMessageRead') {
      final peer = message['reader']?.toString() ?? '';
      final id = int.tryParse(message['msgId']?.toString() ?? '');
      if (id != null &&
          globalUtil
              .getChatRecords(peer)
              .any((m) => m.isMe && m.isPrivacy && m.msgId == id)) {
        globalUtil.markMessageAsRead(peer, id);
      }
      return;
    }
    if (message['type'] == 'privacyMessageDestroy') {
      final rawId = message['msgId'];
      final msgId = rawId is num
          ? rawId.toInt()
          : int.tryParse(rawId?.toString() ?? '');
      if (msgId != null) globalUtil.destroyPrivacyMessage(msgId);
      if (mounted) setState(() {});
      return;
    }
    final presence = PresenceEvent.tryParse(message);
    if (presence != null) {
      _updatePresence(presence.userName, presence.isOnline);
      return;
    }
    final event = ChatRealtimeEvent.parse(message);
    switch (event.type) {
      case ChatRealtimeEventType.privateMessage:
        _storePrivateRealtimeMessage(event);
        break;
      case ChatRealtimeEventType.groupMessage:
        _storeGroupRealtimeMessage(event);
        break;
      case ChatRealtimeEventType.privateDelivery:
        final conversationId = globalUtil.conversationIdForMessage(
          event.messageId,
        );
        if (conversationId != null) {
          _unhideConversation('private:$conversationId');
        }
        if (CallCoordinator.instance.isPendingRecord(event.messageId)) break;
        globalUtil.updateOutgoingMessageStatus(
          event.messageId,
          event.deliveryStatus == 'failed'
              ? MessageStatus.failed
              : MessageStatus.sent,
        );
        break;
      case ChatRealtimeEventType.groupDelivery:
        final conversationId = globalUtil.conversationIdForMessage(
          event.clientMessageId,
        );
        if (conversationId != null) _unhideConversation(conversationId);
        globalUtil.reconcileOutgoingMessageId(
          event.clientMessageId,
          event.messageId,
        );
        globalUtil.updateOutgoingMessageStatus(
          event.messageId,
          event.code == 100 ? MessageStatus.sent : MessageStatus.failed,
        );
        break;
      case ChatRealtimeEventType.groupReadReceipt:
        if (event.code == 100 &&
            event.readerId == globalUtil.userName &&
            event.groupId > 0) {
          _locallyReadGroupIds.add(event.groupId);
          globalUtil.clearUnreadMessages(
            GlobalUtil.groupConversationKey(event.groupId),
          );
        }
        break;
      case ChatRealtimeEventType.groupHistoryDeleted:
        unawaited(_handleGroupHistoryDeleted(message));
        break;
      case ChatRealtimeEventType.groupMemberRemoved:
        _inbox.invalidate();
        unawaited(_handleRemovedGroup(event.groupId));
        break;
      case ChatRealtimeEventType.groupMemberRoleUpdated:
      case ChatRealtimeEventType.groupMemberMuteUpdated:
        break;
      case ChatRealtimeEventType.friendRequestUpdated:
        if (event.data['action']?.toString() == 'accepted') {
          final currentUser = globalUtil.userName?.trim() ?? '';
          final fromUser = event.data['fromUserId']?.toString().trim() ?? '';
          final toUser = event.data['toUserId']?.toString().trim() ?? '';
          final counterpart = fromUser == currentUser ? toUser : fromUser;
          if (counterpart.isNotEmpty &&
              currentUser.isNotEmpty &&
              (fromUser == currentUser || toUser == currentUser)) {
            _unhideConversation('private:$counterpart');
            _refreshDebounceTimer?.cancel();
            _refreshDebounceTimer = Timer(
              const Duration(milliseconds: 150),
              () {
                if (mounted) fetchConversations();
              },
            );
          }
        }
        break;
      case ChatRealtimeEventType.readReceipt:
      // 已读回执由应用层接收，聊天列表尚未挂载时也能更新缓存。
      case ChatRealtimeEventType.other:
        break;
    }

    if (event.type == ChatRealtimeEventType.other ||
        event.type == ChatRealtimeEventType.friendRequestUpdated ||
        event.type == ChatRealtimeEventType.readReceipt ||
        event.type == ChatRealtimeEventType.groupReadReceipt ||
        event.type == ChatRealtimeEventType.groupHistoryDeleted ||
        event.type == ChatRealtimeEventType.groupMemberRemoved) {
      return;
    }
    _refreshDebounceTimer?.cancel();
    _refreshDebounceTimer = Timer(const Duration(milliseconds: 400), () {
      if (mounted) {
        fetchConversations();
      }
    });
  }

  void _updatePresence(String userName, bool isOnline) {
    if (!mounted) return;
    final index = _chats.indexWhere(
      (chat) => !chat.isGroup && chat.userName == userName,
    );
    if (index == -1 || _chats[index].isOnline == isOnline) return;
    setState(() {
      _chats[index] = _chats[index].copyWith(isOnline: isOnline);
    });
  }

  Future<void> _handleGroupHistoryDeleted(Map<String, dynamic> message) async {
    final groupId = int.tryParse(message['groupId']?.toString() ?? '') ?? 0;
    if (groupId <= 0) return;
    final conversationKey = GlobalUtil.groupConversationKey(groupId);
    final isOpenChat = globalUtil.isConversationVisible(conversationKey);

    await globalUtil.deleteChatRecords(conversationKey);
    _locallyReadGroupIds.remove(groupId);
    if (!mounted) return;
    setState(() {
      _chats.removeWhere(
        (chat) => chat.isGroup && chat.userName == groupId.toString(),
      );
      _notifyUnreadCountChanged();
    });
    if (!isOpenChat) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            message['message']?.toString() ?? '群主或管理员已删除当前群聊的全部聊天记录',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _handleRemovedGroup(int groupId) async {
    if (groupId <= 0) return;
    final conversationKey = GlobalUtil.groupConversationKey(groupId);
    await globalUtil.deleteChatRecords(conversationKey);
    _locallyReadGroupIds.remove(groupId);
    if (!mounted) return;
    setState(() {
      _chats.removeWhere(
        (chat) => chat.isGroup && chat.userName == groupId.toString(),
      );
      _notifyUnreadCountChanged();
    });
  }

  void _storePrivateRealtimeMessage(ChatRealtimeEvent event) {
    if (event.senderId.isEmpty || event.messageId <= 0) return;
    _unhideConversation('private:${event.senderId}');
    final isOpenChat = globalUtil.isConversationVisible(event.senderId);
    if (isOpenChat) return;
    final extensions = MessageExtensions.fromExtendInfo(
      event.data['extendInfo'],
      sender: event.senderId,
      receiver: globalUtil.userName,
      messageId: event.messageId,
    );

    final incoming = Message(
      msgId: event.messageId,
      content: event.content,
      isMe: false,
      time: GlobalUtil.formatChatTimestamp(event.timestamp),
      isRead: false,
      conversationId: event.conversationId,
      messageType: switch (event.messageType) {
        2 => MessageType.image,
        3 => MessageType.audio,
        4 => MessageType.video,
        5 => MessageType.file,
        _ => MessageType.text,
      },
      status: MessageStatus.sent,
      senderId: event.senderId,
      timestamp: event.timestamp,
      quote: extensions.quote,
      videoCallRecord: extensions.videoCallRecord,
      isPrivacy: event.data['privacyMode'] == true,
      privacyReadDelaySeconds:
          int.tryParse(
            event.data['privacyReadDelaySeconds']?.toString() ?? '',
          ) ??
          10,
      privacyUnreadDelaySeconds:
          int.tryParse(
            event.data['privacyUnreadDelaySeconds']?.toString() ?? '',
          ) ??
          180,
    );
    if (!globalUtil.addMessage(event.senderId, incoming)) return;
    globalUtil.addUnreadMessage(event.senderId, event.messageId);
    _showIncomingMessage(event.senderId, incoming);
  }

  void _storeGroupRealtimeMessage(ChatRealtimeEvent event) {
    if (event.groupId <= 0 || event.senderId.isEmpty || event.messageId <= 0) {
      return;
    }
    final groupId = event.groupId.toString();
    final conversationKey = GlobalUtil.groupConversationKey(groupId);
    _unhideConversation(conversationKey);
    final isOpenChat = globalUtil.isConversationVisible(conversationKey);
    if (isOpenChat) return;
    _locallyReadGroupIds.remove(event.groupId);

    final extensions = MessageExtensions.fromExtendInfo(
      event.data['extendInfo'],
    );
    final incoming = Message(
      msgId: event.messageId,
      content: event.content,
      isMe: false,
      time: GlobalUtil.formatChatTimestamp(event.timestamp),
      isRead: false,
      conversationId: groupId,
      messageType: switch (event.messageType) {
        2 => MessageType.image,
        3 => MessageType.audio,
        4 => MessageType.video,
        5 => MessageType.file,
        6 => MessageType.system,
        _ => MessageType.text,
      },
      status: MessageStatus.sent,
      senderId: event.senderId,
      timestamp: event.timestamp,
      quote: extensions.quote,
      mentions: extensions.mentions,
      groupSystemEvent: extensions.groupSystemEvent,
      isPrivacy: event.data['privacyMode'] == true,
      privacyReadDelaySeconds:
          int.tryParse(
            event.data['privacyReadDelaySeconds']?.toString() ?? '',
          ) ??
          10,
      privacyUnreadDelaySeconds:
          int.tryParse(
            event.data['privacyUnreadDelaySeconds']?.toString() ?? '',
          ) ??
          180,
    );
    if (!globalUtil.addMessage(conversationKey, incoming)) return;
    if (!_groupNotificationSettings.isMuted(event.groupId)) {
      globalUtil.addUnreadMessage(conversationKey, event.messageId);
    }
    _showIncomingMessage(conversationKey, incoming, groupId: event.groupId);
  }

  void updateChat(String userName, Chat chat) {
    setState(() {
      final index = _chats.indexWhere(
        (element) => element.userName == userName,
      );
      if (index != -1) {
        // 存在则更新
        _chats[index] = chat;
      } else {
        // 不存在则插入
        _chats.add(chat);
      }
      _notifyUnreadCountChanged();
    });
  }

  void removeChat(String userName) {
    setState(() {
      _chats.removeWhere((element) => element.userName == userName);
      _notifyUnreadCountChanged();
    });
  }

  String _hiddenKey(Chat chat) => chat.isGroup
      ? GlobalUtil.groupConversationKey(chat.userName)
      : 'private:${chat.userName}';

  void _loadPinnedConversationsSync() {
    final owner = globalUtil.userName?.trim() ?? '';
    if (owner.isEmpty || owner == _pinnedConversationsOwner) return;
    _pinnedConversationsOwner = owner;
    _pinnedConversations = _pinnedConversationsStore.load(owner);
  }

  Chat _applyPinState(Chat chat) {
    final key = _hiddenKey(chat);
    final pinnedAt = _pinnedConversations[key];
    if (pinnedAt != null && pinnedAt > 0) {
      if (chat.isPinned && chat.pinnedAt == pinnedAt) return chat;
      return chat.copyWith(isPinned: true, pinnedAt: pinnedAt);
    }
    if (!chat.isPinned) return chat;
    return chat;
  }

  void _sortChatsInPlace() {
    final sorted = sortChatsByLatest(_chats);
    _chats
      ..clear()
      ..addAll(sorted);
  }

  Future<void> _ensureHiddenConversationsLoaded() async {
    final owner = globalUtil.userName ?? '';
    if (owner.isEmpty) return;
    if (owner != _hiddenConversationsOwner) {
      _hiddenConversationsOwner = owner;
      _hiddenConversations = _hiddenConversationsStore.load(owner);
    }
    if (owner != _pinnedConversationsOwner) {
      _pinnedConversationsOwner = owner;
      _pinnedConversations = _pinnedConversationsStore.load(owner);
    }
  }

  Future<void> _togglePinConversation(Chat chat) async {
    final owner = globalUtil.userName?.trim() ?? '';
    final key = _hiddenKey(chat);
    final nextPinned = !chat.isPinned;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (owner.isNotEmpty) {
      await _ensureHiddenConversationsLoaded();
      if (nextPinned) {
        _pinnedConversations[key] = now;
      } else {
        _pinnedConversations.remove(key);
      }
      unawaited(_pinnedConversationsStore.save(owner, _pinnedConversations));
    }
    if (!mounted) return;
    setState(() {
      final idx = _chats.indexWhere(
        (item) =>
            item.userName == chat.userName && item.isGroup == chat.isGroup,
      );
      if (idx != -1) {
        _chats[idx] = _chats[idx].copyWith(
          isPinned: nextPinned,
          pinnedAt: nextPinned ? now : 0,
        );
        _sortChatsInPlace();
      }
    });
    if (owner.isNotEmpty) {
      unawaited(_saveSnapshot(owner));
    }
  }

  void _unhideConversation(String key) {
    if (_hiddenConversations.remove(key) == null) return;
    final owner = _hiddenConversationsOwner;
    if (owner.isNotEmpty) {
      unawaited(_hiddenConversationsStore.save(owner, _hiddenConversations));
    }
  }

  Future<void> _hideConversation(Chat chat) async {
    final owner = globalUtil.userName ?? '';
    if (owner.isEmpty) return;
    await _ensureHiddenConversationsLoaded();
    final key = _hiddenKey(chat);
    _hiddenConversations[key] = DateTime.now().millisecondsSinceEpoch;
    if (_pinnedConversations.remove(key) != null) {
      unawaited(_pinnedConversationsStore.save(owner, _pinnedConversations));
    }

    if (!mounted) return;
    setState(() {
      _chats.removeWhere(
        (item) =>
            item.userName == chat.userName && item.isGroup == chat.isGroup,
      );
      _notifyUnreadCountChanged();
    });
    final messageKey = chat.isGroup
        ? GlobalUtil.groupConversationKey(chat.userName)
        : chat.userName;
    globalUtil.clearUnreadMessages(messageKey);
    await _hiddenConversationsStore.save(owner, _hiddenConversations);
  }

  void _updateChatUnreadCount(String userName, int count) {
    if (!mounted) return;
    setState(() {
      final index = _chats.indexWhere((element) {
        final key = element.isGroup
            ? GlobalUtil.groupConversationKey(element.userName)
            : element.userName;
        return key == userName;
      });
      if (index != -1) {
        // 更新未读消息数
        final chat = _chats[index];
        _chats[index] = chat.copyWith(
          unreadCount: chat.isMuted ? 0 : count,
          rawUnreadCount: count,
          hasMutedUnread: chat.isMuted && count > 0,
        );
        _notifyUnreadCountChanged();
      }
    });
  }

  int _calculateTotalUnreadCount() {
    return _chats.fold(
      (_inbox.active ? _inbox.unread : 0) + flash.unread,
      (sum, chat) => sum + chat.unreadCount,
    );
  }

  void _notifyUnreadCountChanged() {
    final totalUnreadCount = _calculateTotalUnreadCount();
    widget.onUnreadCountChanged?.call(totalUnreadCount);
  }

  List<Chat> _convertToChatList(
    List<ConversationModel> conversations,
    List<GroupConversationModel> groupConversations,
    List<GroupInfoModel> allGroups,
  ) {
    final globalUtil = GlobalUtil();
    final currentUserName = globalUtil.userName;
    final friendList = globalUtil.userInfoModel.friendListData ?? [];
    final List<Chat> chatList = [];

    // 转换单聊会话
    for (final conversation in conversations) {
      // 确定目标用户的 userName
      final targetUserName = conversation.user1Id == currentUserName
          ? conversation.user2Id
          : conversation.user1Id;

      // 查找好友信息
      final friend = friendList.firstWhere(
        (f) => f.userName == targetUserName,
        orElse: () => FriendInfoModel.formJSON({'userName': targetUserName}),
      );

      // 格式化时间
      final formattedTime = GlobalUtil.formatTimestamp(conversation.updateTime);
      // 使用好友的 avatar 字段作为头像文件名，实现缓存机制
      String avatarName = friend.avatar ?? "head.jpg";
      String newAvatarUrl = globalUtil.getImageURL(targetUserName, avatarName);

      // 检查缓存中是否已有该用户的头像，并且 URL 是否相同
      String avatarURL;
      if (_avatarCache.containsKey(targetUserName)) {
        String cachedUrl = _avatarCache[targetUserName]!;
        if (cachedUrl == newAvatarUrl) {
          // URL 相同，使用缓存的头像 URL
          avatarURL = cachedUrl;
        } else {
          // URL 不同，使用新的头像 URL 并更新缓存
          avatarURL = newAvatarUrl;
          _avatarCache[targetUserName] = newAvatarUrl;
        }
      } else {
        // 缓存中没有，使用新的头像 URL 并加入缓存
        avatarURL = newAvatarUrl;
        _avatarCache[targetUserName] = newAvatarUrl;
      }

      // 创建 Chat 对象
      chatList.add(
        Chat(
          name: _messageSenderLabelForFriend(friend, targetUserName),
          avatar: avatarURL,
          lastMessage: _chatPreview(conversation.lastMsg ?? ''),
          time: formattedTime.substring(11, 16), // 只显示时分
          unreadCount: conversation.unreadCount,
          userName: targetUserName,
          isGroup: false,
          isOnline: friend.isOnline ?? false,
          updateTime: conversation.updateTime,
        ),
      );
    }

    // 转换群聊会话
    for (final groupConversation in groupConversations) {
      try {
        // 查找对应的群聊信息
        final groupInfo = allGroups.firstWhere(
          (g) => g.groupId == groupConversation.groupId,
          orElse: () => GroupInfoModel(
            groupId: groupConversation.groupId,
            groupName: '未知群聊',
            creatorId: '',
          ),
        );
        final groupIdStr = groupConversation.groupId.toString();

        // 格式化时间
        final formattedTime = GlobalUtil.formatTimestamp(
          groupConversation.updateTime,
        );

        // 构建群聊头像 URL
        String avatarName = groupInfo.groupAvatar;
        String newAvatarUrl = globalUtil.getImageURL(groupIdStr, avatarName);

        // 检查缓存中是否已有该群聊的头像，并且 URL 是否相同
        String avatarURL;
        if (_avatarCache.containsKey(groupIdStr)) {
          String cachedUrl = _avatarCache[groupIdStr]!;
          if (cachedUrl == newAvatarUrl) {
            // URL 相同，使用缓存的头像 URL
            avatarURL = cachedUrl;
          } else {
            // URL 不同，使用新的头像 URL 并更新缓存
            avatarURL = newAvatarUrl;
            _avatarCache[groupIdStr] = newAvatarUrl;
          }
        } else {
          // 缓存中没有，使用新的头像 URL 并加入缓存
          avatarURL = newAvatarUrl;
          _avatarCache[groupIdStr] = newAvatarUrl;
        }

        // 查找最后发送者的名称
        String? lastSenderName;
        if (groupConversation.lastSenderId.isNotEmpty) {
          // 如果发送者是自身，显示为"我"
          if (groupConversation.lastSenderId == currentUserName) {
            lastSenderName = '我';
          } else {
            try {
              // 优先使用已缓存的群成员，避免会话列表刷新时产生 N+1 请求。
              final groupMembers = globalUtil.getGroupMembers(
                groupConversation.groupId,
              );
              // 从群成员列表中查找发送者的群昵称
              final senderMember = groupMembers.firstWhere(
                (member) => member.userId == groupConversation.lastSenderId,
                orElse: () => GroupMemberModel(
                  userId: groupConversation.lastSenderId,
                  groupNickName: '',
                  avatar: '',
                ),
              );
              // 如果有群昵称，使用群昵称；否则使用用户名
              if (senderMember.groupNickName.isNotEmpty) {
                lastSenderName = senderMember.groupNickName;
              } else {
                // 如果没有群昵称，从好友列表中查找
                final sender = friendList.firstWhere(
                  (f) => f.userName == groupConversation.lastSenderId,
                  orElse: () => FriendInfoModel.formJSON({
                    'userName': groupConversation.lastSenderId,
                  }),
                );
                lastSenderName = (sender.remarks?.isEmpty ?? true)
                    ? (sender.nickName?.isEmpty ?? true)
                          ? sender.userName!
                          : sender.nickName!
                    : sender.remarks!;
              }
            } catch (e) {
              debugPrint('获取群成员信息失败：$e');
              // 如果获取群成员失败，从好友列表中查找
              final sender = friendList.firstWhere(
                (f) => f.userName == groupConversation.lastSenderId,
                orElse: () => FriendInfoModel.formJSON({
                  'userName': groupConversation.lastSenderId,
                }),
              );
              lastSenderName = (sender.remarks?.isEmpty ?? true)
                  ? (sender.nickName?.isEmpty ?? true)
                        ? sender.userName!
                        : sender.nickName!
                  : sender.remarks!;
            }
          }
        }

        // 创建群聊 Chat 对象
        final serverUnreadCount = groupConversation.unreadCount;
        final locallyRead = _locallyReadGroupIds.contains(
          groupConversation.groupId,
        );
        if (serverUnreadCount == 0) {
          _locallyReadGroupIds.remove(groupConversation.groupId);
        }
        final rawUnreadCount = locallyRead ? 0 : serverUnreadCount;
        final muted = _groupNotificationSettings.isMuted(
          groupConversation.groupId,
        );
        chatList.add(
          Chat(
            name: groupInfo.groupName,
            avatar: avatarURL,
            lastMessage: _chatPreview(groupConversation.lastMsg),
            time: formattedTime.substring(11, 16), // 只显示时分
            unreadCount: muted ? 0 : rawUnreadCount,
            rawUnreadCount: rawUnreadCount,
            userName: groupIdStr,
            isGroup: true,
            isMuted: muted,
            hasMutedUnread: muted && rawUnreadCount > 0,
            lastSenderName: lastSenderName,
            mentionedMe: groupConversation.mentionedMe && rawUnreadCount > 0,
            updateTime: groupConversation.updateTime,
          ),
        );
      } catch (e) {
        debugPrint('转换群聊会话失败：$e');
        // 继续处理其他群聊会话，不中断整个流程
      }
    }

    return sortChatsByLatest(chatList);
  }

  Future<void> fetchConversations() async {
    if (!mounted) return;
    if (_isFetchingConversations) {
      _refreshPending = true;
      return;
    }
    final owner = globalUtil.userName;
    if (owner == null || owner.isEmpty) return;
    _isFetchingConversations = true;
    try {
      await _ensureHiddenConversationsLoaded();
      if (!mounted || globalUtil.userName != owner) return;
      // 两类会话独立刷新。失败的一侧保留原列表，成功的一侧可以正常清空。
      await Future.wait([_refreshPrivate(owner), _refreshGroups(owner)]);
      if (mounted && globalUtil.userName == owner) {
        _refreshLocalConversationPreviews();
      }
    } finally {
      _isFetchingConversations = false;
      _changedDuringRefresh.clear();
      if (_refreshPending && mounted && globalUtil.userName == owner) {
        _refreshPending = false;
        unawaited(fetchConversations());
      }
    }
  }

  Future<void> _refreshPrivate(String owner) async {
    try {
      final rows = await widget.loadPrivate(owner);
      if (!mounted || globalUtil.userName != owner) return;
      _replaceConversations(
        owner,
        _convertToChatList(rows, const [], const []),
        group: false,
      );
      await _loadChatRecordsForConversations(rows, owner);
    } catch (e) {
      debugPrint('刷新私聊会话失败：$e');
    }
  }

  Future<void> _refreshGroups(String owner) async {
    try {
      final (rows, groups) = await (
        widget.loadGroupChats(owner),
        widget.loadGroups(owner).catchError((Object e) {
          debugPrint('群资料暂不可用，使用缓存：$e');
          return GroupDataCache().loadGroups(owner);
        }),
      ).wait;
      if (!mounted || globalUtil.userName != owner) return;
      _replaceConversations(
        owner,
        _convertToChatList(const [], rows, groups),
        group: true,
      );
      CircleMemberLevelCache.instance.prefetchGroups(
        rows.map((r) => r.groupId),
      );
      await _loadGroupChatRecordsForConversations(rows, owner);
    } catch (e) {
      debugPrint('刷新群聊会话失败：$e');
    }
  }

  void _replaceConversations(
    String owner,
    List<Chat> rows, {
    required bool group,
  }) {
    bool keep(Chat chat) => _changedDuringRefresh.contains(_hiddenKey(chat));
    bool hiddenChanged = false;
    final visible = rows.where((chat) {
      if (keep(chat)) return false;
      final key = _hiddenKey(chat);
      if (_hiddenConversationsStore.shouldHide(
        _hiddenConversations,
        key,
        chat.updateTime,
      )) {
        return false;
      }
      if (_hiddenConversations.remove(key) != null) hiddenChanged = true;
      return true;
    }).toList();
    if (hiddenChanged) {
      unawaited(_hiddenConversationsStore.save(owner, _hiddenConversations));
    }
    setState(() {
      _chats.removeWhere((chat) => chat.isGroup == group && !keep(chat));
      _chats.addAll(
        visible.map(_applyConversationPreview).map(_applyPinState),
      );
      _sortChatsInPlace();
      _notifyUnreadCountChanged();
    });
    unawaited(_saveSnapshot(owner));
  }

  Future<void> _saveSnapshot(String owner) async {
    if (!mounted || globalUtil.userName != owner) return;
    try {
      await _conversationSnapshotStore.save(
        owner,
        _chats.map((chat) => chat.toCacheJson()),
      );
    } catch (e) {
      debugPrint('保存会话列表快照失败：$e');
    }
  }

  List<_ChatSearchResult> _getSearchResults() {
    final keyword = _searchQuery.trim();
    if (keyword.isEmpty) {
      return const [];
    }

    final results = <_ChatSearchResult>[];
    for (final chat in _chats) {
      final conversationKey = chat.isGroup
          ? GlobalUtil.groupConversationKey(chat.userName)
          : chat.userName;
      final matches = globalUtil
          .getChatRecords(conversationKey)
          .where(
            (message) =>
                message.messageType == MessageType.text &&
                ChatSearchUtil.matches(_chatPreview(message.content), keyword),
          )
          .toList();
      if (matches.isNotEmpty) {
        results.add(
          _ChatSearchResult(
            chat: chat,
            latestMatch: matches.last,
            matchCount: matches.length,
          ),
        );
      }
    }
    return results;
  }

  Future<void> _openChat(Chat chat) async {
    if (chat.isGroup) {
      final groupId = int.tryParse(chat.userName);
      if (groupId != null) {
        _locallyReadGroupIds.add(groupId);
        unawaited(CircleMemberLevelCache.instance.refresh(groupId));
      }
      final conversationKey = GlobalUtil.groupConversationKey(chat.userName);
      globalUtil.clearUnreadMessages(conversationKey);
      await Navigator.pushNamed(
        context,
        '/groupChatDialog',
        arguments: {'groupId': chat.userName, 'groupName': chat.name},
      );
      if (!mounted) return;
      globalUtil.clearUnreadMessages(conversationKey);
      await fetchConversations();
    } else {
      await Navigator.pushNamed(
        context,
        '/chatDialog',
        arguments: chat.userName,
      );
      _refreshLocalConversationPreviews();
    }
  }

  Widget _buildHighlightedMessage(String content) {
    final preview = ChatSearchUtil.buildPreview(content, _searchQuery);
    return Text.rich(
      TextSpan(
        children: ChatSearchUtil.buildHighlightedSpans(
          content: preview,
          keyword: _searchQuery,
          normalStyle: TextStyle(color: Colors.grey[600], fontSize: 13),
          highlightedStyle: TextStyle(
            color: JadeGlassPalette.of(context).accentIcon,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  Widget _buildSearchResults(_ChatGlassPalette palette) {
    final results = _getSearchResults();
    final notice = _inbox.active ? _inbox.latest : null;
    final showNotice =
        notice != null &&
        ('系统通知 ${notice.title} ${notice.preview}').contains(
          _searchQuery.trim(),
        );
    if (results.isEmpty && !showNotice) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                color: palette.iconTileBg,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.search_off_rounded,
                size: 28,
                color: palette.accentIcon,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '没有找到相关聊天记录',
              style: TextStyle(color: palette.textSecondary, fontSize: 14),
            ),
          ],
        ),
      );
    }

    return ListView.separated(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(
        10,
        4,
        10,
        MediaQuery.paddingOf(context).bottom + 18,
      ),
      itemCount: results.length + 1 + (showNotice ? 1 : 0),
      separatorBuilder: (_, index) => SizedBox(height: index == 0 ? 6 : 8),
      itemBuilder: (context, index) {
        if (showNotice && index == 1) return _noticeTile(notice, palette);
        if (showNotice && index > 1) index--;
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(4, 2, 4, 2),
            child: Text(
              '聊天记录（${results.length + (showNotice ? 1 : 0)}）',
              style: TextStyle(
                color: palette.textSecondary,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          );
        }

        final result = results[index - 1];
        return Container(
          decoration: BoxDecoration(
            color: palette.glassCardBg,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: palette.glassCardBorder, width: 1),
            boxShadow: [
              BoxShadow(
                color: palette.glassShadow,
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => _openChat(result.chat),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    _buildConversationAvatar(result.chat, palette, radius: 21),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  result.chat.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: palette.textPrimary,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                result.latestMatch.time,
                                style: TextStyle(
                                  color: palette.textSecondary,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          _buildHighlightedMessage(
                            _chatPreview(result.latestMatch.content),
                          ),
                          if (result.matchCount > 1) ...[
                            const SizedBox(height: 3),
                            Text(
                              '共 ${result.matchCount} 条相关聊天记录',
                              style: TextStyle(
                                color: palette.textSecondary,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  // 为每个会话加载最近100条聊天记录
  Future<void> _loadChatRecordsForConversations(
    List<ConversationModel> conversations,
    String currentUserName,
  ) async {
    try {
      final globalUtil = GlobalUtil();
      debugPrint('开始为${conversations.length}个会话加载聊天记录...');

      // 遍历所有会话
      for (var conversation in conversations) {
        if (!mounted || globalUtil.userName != currentUserName) return;
        // 确定目标用户的 userName
        final targetUserName = conversation.user1Id == currentUserName
            ? conversation.user2Id
            : conversation.user1Id;

        try {
          await globalUtil.hydrateChatRecords(targetUserName);
          if (!mounted || globalUtil.userName != currentUserName) return;
          if (_changedDuringRefresh.contains('private:$targetUserName')) {
            continue;
          }
          if (globalUtil.needsPrivateHistory(
            targetUserName,
            updateTime: conversation.updateTime,
            lastMsgId: conversation.lastMsgId,
            unreadCount: conversation.unreadCount,
          )) {
            await globalUtil.loadChatRecords(targetUserName, 100);
          }

          debugPrint('已恢复$targetUserName的聊天记录');
        } catch (e) {
          debugPrint('为$targetUserName加载聊天记录失败：$e');
          // 继续处理其他会话，不中断整个流程
        }
      }

      debugPrint('所有会话聊天记录加载完成');
    } catch (e) {
      debugPrint('加载会话聊天记录失败：$e');
    }
  }

  // 为每个群聊会话加载最近100条聊天记录
  Future<void> _loadGroupChatRecordsForConversations(
    List<GroupConversationModel> groupConversations,
    String currentUserName,
  ) async {
    try {
      final globalUtil = GlobalUtil();
      debugPrint('开始为${groupConversations.length}个群聊会话加载聊天记录...');

      // 遍历所有群聊会话
      for (var groupConversation in groupConversations) {
        if (!mounted || globalUtil.userName != currentUserName) return;
        final groupId = groupConversation.groupId;
        final groupIdStr = groupId.toString();
        final conversationKey = GlobalUtil.groupConversationKey(groupIdStr);

        try {
          await globalUtil.hydrateChatRecords(conversationKey);
          if (!mounted || globalUtil.userName != currentUserName) return;
          if (_changedDuringRefresh.contains(conversationKey)) continue;
          final repaired = ChatMessageMapper.repairGroupCache(
            globalUtil.getChatRecords(conversationKey),
            currentUserName,
          );
          if (repaired != null) {
            await globalUtil.replaceChatRecords(conversationKey, repaired);
            if (!mounted || globalUtil.userName != currentUserName) return;
          }
          if (globalUtil.getLatestChatTimestamp(conversationKey) >=
              groupConversation.updateTime) {
            continue;
          }

          final pager = globalUtil.historyPager(conversationKey);
          final groupMessageModel = await getGroupChatRecord(groupId, 100);
          if (!globalUtil.isCurrentHistory(conversationKey, pager)) continue;
          if (!mounted || globalUtil.userName != currentUserName) return;

          if (_changedDuringRefresh.contains(conversationKey)) continue;
          // 转换为Message对象并保存到_chatRecords
          final messages = groupMessageModel.messages
              .map(
                (model) => ChatMessageMapper.fromGroupRecord(
                  model,
                  currentUserId: currentUserName,
                  conversationId: groupIdStr,
                ),
              )
              .toList();

          await globalUtil.mergeChatRecords(conversationKey, messages);

          debugPrint('成功为群聊$groupId加载${messages.length}条聊天记录');
        } catch (e) {
          debugPrint('为群聊$groupId加载聊天记录失败：$e');
          // 继续处理其他群聊会话，不中断整个流程
        }
      }

      debugPrint('所有群聊会话聊天记录加载完成');
    } catch (e) {
      debugPrint('加载群聊会话聊天记录失败：$e');
    }
  }

  Future<void> _markAllUnreadAsRead() async {
    if (_isMarkingAllRead) return;
    final webSocket = WebSocketManager();
    if (!webSocket.isConnected &&
        _chats.any((chat) => chat.rawUnreadCount > 0)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('服务器未连接，暂时无法标记已读'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    final currentUserId = globalUtil.userName?.trim() ?? '';
    if (currentUserId.isEmpty) return;

    final targets = _chats
        .where((chat) {
          final conversationKey = chat.isGroup
              ? GlobalUtil.groupConversationKey(chat.userName)
              : chat.userName;
          return chat.rawUnreadCount > 0 ||
              globalUtil.getUnreadMessages(conversationKey).isNotEmpty;
        })
        .toList(growable: false);
    if (targets.isEmpty && _inbox.unread == 0) return;

    setState(() => _isMarkingAllRead = true);
    final readConversationKeys = <String>{};
    var failedConversationCount = await _inbox.markRead() ? 0 : 1;
    if (!mounted || globalUtil.userName != currentUserId) return;

    for (final chat in targets) {
      final conversationKey = chat.isGroup
          ? GlobalUtil.groupConversationKey(chat.userName)
          : chat.userName;
      final pending = pendingReadAcks(
        messages: globalUtil.getChatRecords(conversationKey),
        unreadMessageIds: globalUtil.getUnreadMessages(conversationKey),
        fallbackSenderId: chat.isGroup ? '' : chat.userName,
      );

      var queued = pending.isNotEmpty;
      if (chat.isGroup) {
        final groupId = int.tryParse(chat.userName) ?? 0;
        if (groupId <= 0) {
          queued = false;
        } else {
          for (final ack in pending.where((item) => item.isPrivacy)) {
            queued =
                webSocket.send({
                  'type': 'groupChatCallback',
                  'msgId': ack.messageId,
                  'receiveId': ack.senderId,
                  'sender': currentUserId,
                  'groupId': groupId,
                  'sessionId': groupId,
                  'status': 'read',
                  'privacyMode': true,
                }) &&
                queued;
          }

          final normalMessageIds = pending
              .where((item) => !item.isPrivacy)
              .map((item) => item.messageId);
          if (normalMessageIds.isNotEmpty) {
            final readThroughMsgId = normalMessageIds.reduce(
              (current, next) => next > current ? next : current,
            );
            queued =
                webSocket.send({
                  'type': 'groupChatRead',
                  'reader': currentUserId,
                  'groupId': groupId,
                  'sessionId': groupId,
                  'readThroughMsgId': readThroughMsgId,
                }) &&
                queued;
          }
        }
      } else {
        final sessionId = GlobalUtil.generateSessionId(
          currentUserId,
          chat.userName,
        );
        for (final ack in pending) {
          queued =
              webSocket.send({
                'type': 'chatCallback',
                'msgId': ack.messageId,
                'receiveId': ack.senderId,
                'sender': currentUserId,
                'sessionId': sessionId,
                if (ack.isPrivacy) 'privacyMode': true,
              }) &&
              queued;
        }
      }

      if (!queued) {
        failedConversationCount++;
        continue;
      }
      if (chat.isGroup) {
        _locallyReadGroupIds.add(int.parse(chat.userName));
      }
      globalUtil.markAllMessagesAsRead(conversationKey);
      globalUtil.clearUnreadMessages(conversationKey);
      readConversationKeys.add(conversationKey);
    }

    if (!mounted) return;
    setState(() {
      for (var i = 0; i < _chats.length; i++) {
        final chat = _chats[i];
        final conversationKey = chat.isGroup
            ? GlobalUtil.groupConversationKey(chat.userName)
            : chat.userName;
        if (readConversationKeys.contains(conversationKey)) {
          _chats[i] = chat.copyWith(
            unreadCount: 0,
            rawUnreadCount: 0,
            hasMutedUnread: false,
          );
        }
      }
      _isMarkingAllRead = false;
      _notifyUnreadCountChanged();
    });

    if (failedConversationCount > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('部分消息尚未加载，请稍后再试'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Widget _buildSearchBar(_ChatGlassPalette palette) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
      child: Container(
        height: 42,
        decoration: BoxDecoration(
          color: palette.glassCardBg,
          borderRadius: BorderRadius.circular(21),
          border: Border.all(color: palette.glassCardBorder, width: 1),
          boxShadow: [
            BoxShadow(
              color: palette.glassShadow,
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: TextField(
          controller: _searchController,
          onChanged: (value) => setState(() => _searchQuery = value),
          onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
          onSubmitted: (_) => FocusManager.instance.primaryFocus?.unfocus(),
          textInputAction: TextInputAction.search,
          textAlignVertical: TextAlignVertical.center,
          style: TextStyle(color: palette.textPrimary, fontSize: 14),
          decoration: InputDecoration(
            hintText: '搜索聊天记录',
            hintStyle: TextStyle(color: palette.textSecondary, fontSize: 13.5),
            isCollapsed: true,
            filled: false,
            prefixIcon: Icon(
              Icons.search_rounded,
              color: palette.textSecondary,
              size: 19,
            ),
            prefixIconConstraints: const BoxConstraints(
              minWidth: 42,
              minHeight: 42,
            ),
            suffixIcon: _searchQuery.isEmpty
                ? null
                : IconButton(
                    tooltip: '清除',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.cancel_rounded,
                      color: palette.textSecondary,
                      size: 18,
                    ),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _searchQuery = '');
                    },
                  ),
            suffixIconConstraints: const BoxConstraints(
              minWidth: 38,
              minHeight: 42,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(21),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(21),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(21),
              borderSide: BorderSide(
                color: palette.accentIcon,
                width: 1.2,
              ),
            ),
            contentPadding: const EdgeInsets.only(right: 14),
          ),
        ),
      ),
    );
  }

  Widget _buildUnreadSummary(_ChatGlassPalette palette) {
    final total = _calculateTotalUnreadCount();
    if (total <= 0) return const SizedBox.shrink();
    final radius = BorderRadius.circular(18);
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
      child: Container(
        decoration: BoxDecoration(
          color: palette.glassCardBg,
          borderRadius: radius,
          border: Border.all(color: palette.glassCardBorder, width: 1),
          boxShadow: [
            BoxShadow(
              color: palette.glassShadow,
              blurRadius: 16,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Material(
          key: const ValueKey('chat_unread_summary'),
          color: Colors.transparent,
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            onTap: _isMarkingAllRead
                ? null
                : () => unawaited(_markAllUnreadAsRead()),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: palette.iconTileBg,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.done_all_rounded,
                      color: palette.accentIcon,
                      size: 17,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '已收到 $total 条新消息',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    _isMarkingAllRead ? '处理中' : '一键已读',
                    style: TextStyle(
                      color: palette.accentIcon,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: palette.accentIcon,
                    size: 18,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _chatAvatarGlyph(Chat chat) {
    final trimmed = chat.name.trim();
    if (trimmed.isEmpty) return '';
    return String.fromCharCode(trimmed.runes.first).toUpperCase();
  }

  Widget _buildConversationAvatar(
    Chat chat,
    _ChatGlassPalette palette, {
    double radius = 24,
  }) {
    final isDefault = UserAvatar.isDefault(chat.avatar);
    final glyph = _chatAvatarGlyph(chat);
    final gradIndex = chat.userName.hashCode.abs() % 4;
    final lightPalettes = const <List<Color>>[
      [Color(0xFFD9F7E9), Color(0xFFBBEFD7)],
      [Color(0xFFD6F4F0), Color(0xFFB5E9E2)],
      [Color(0xFFE0F7DF), Color(0xFFC2EEBF)],
      [Color(0xFFDDF5EC), Color(0xFFC0EAD9)],
    ];
    final darkPalettes = const <List<Color>>[
      [Color(0xFF1A3A2E), Color(0xFF132A21)],
      [Color(0xFF163835), Color(0xFF112826)],
      [Color(0xFF1D3A26), Color(0xFF142A1C)],
      [Color(0xFF19372E), Color(0xFF122721)],
    ];
    final colors = palette.isDark
        ? darkPalettes[gradIndex]
        : lightPalettes[gradIndex];

    final core = isDefault
        ? Container(
            width: radius * 2,
            height: radius * 2,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: colors,
              ),
              border: Border.all(
                color: palette.isDark
                    ? const Color(0x336EE7B7)
                    : const Color(0x2E10B981),
                width: 0.8,
              ),
            ),
            alignment: Alignment.center,
            child: chat.isGroup || glyph.isEmpty
                ? Icon(
                    chat.isGroup
                        ? Icons.groups_rounded
                        : Icons.person_rounded,
                    size: radius * 1.08,
                    color: palette.isDark
                        ? const Color(0xFF6EE7B7)
                        : const Color(0xFF0F766E),
                  )
                : CustomPaint(
                    size: Size.square(radius * 2),
                    painter: _ChatAvatarGlyphPainter(
                      glyph: glyph,
                      color: palette.isDark
                          ? const Color(0xFFD1FAE5)
                          : const Color(0xFF065F46),
                      fontSize: radius * 0.72,
                    ),
                  ),
          )
        : UserAvatar(
            imageUrl: chat.avatar,
            radius: radius,
            isGroup: chat.isGroup,
          );

    final showOnline = !chat.isGroup && chat.isOnline;
    final framed = showOnline
        ? Container(
            padding: const EdgeInsets.all(2),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF10B981),
                  Color(0xFF34D399),
                  Color(0xFF86EFAC),
                ],
              ),
            ),
            child: Container(
              padding: const EdgeInsets.all(1.5),
              decoration: BoxDecoration(
                color: palette.ringInner,
                shape: BoxShape.circle,
              ),
              child: core,
            ),
          )
        : core;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        framed,
        if (showOnline)
          Positioned(
            key: ValueKey('chat_online_${chat.userName}'),
            right: -1,
            bottom: 0,
            child: Container(
              width: 11.5,
              height: 11.5,
              decoration: BoxDecoration(
                color: const Color(0xFF10B981),
                shape: BoxShape.circle,
                border: Border.all(color: palette.ringInner, width: 2),
              ),
            ),
          ),
      ],
    );
  }

  String _conversationPreview(Chat chat) {
    return conversationPreviewText(chat);
  }

  Widget _buildThemeGroupNoticeBadge(
    BuildContext context,
    _ChatGlassPalette palette, {
    required bool active,
  }) {
    final skin = ShopSkin.of(context);
    final spec = skin.spec;
    final motif = spec.ambientMotif;
    final dark = palette.isDark;

    final List<Color> grad = switch (motif) {
      ShopAmbientMotif.oceanBubbles => const [
        Color(0xFF0EA5E9),
        Color(0xFF06B6D4),
      ],
      ShopAmbientMotif.cosmicStars => const [
        Color(0xFF6366F1),
        Color(0xFFA855F7),
      ],
      ShopAmbientMotif.sakuraPetals => const [
        Color(0xFFEC4899),
        Color(0xFFF43F5E),
      ],
      ShopAmbientMotif.quantumOrbit => const [
        Color(0xFF06B6D4),
        Color(0xFFD946EF),
      ],
      ShopAmbientMotif.silverAurora => const [
        Color(0xFF38BDF8),
        Color(0xFF64748B),
      ],
      ShopAmbientMotif.summerForest => const [
        Color(0xFF10B981),
        Color(0xFFD97706),
      ],
      ShopAmbientMotif.youthfulPrism => const [
        Color(0xFFA855F7),
        Color(0xFFEC4899),
        Color(0xFF38BDF8),
      ],
      ShopAmbientMotif.none => const [
        Color(0xFFF97316),
        Color(0xFFEF4444),
      ],
    };

    final IconData icon = switch (motif) {
      ShopAmbientMotif.cosmicStars => Icons.auto_awesome_rounded,
      ShopAmbientMotif.quantumOrbit => Icons.bolt_rounded,
      ShopAmbientMotif.sakuraPetals => Icons.local_florist_rounded,
      ShopAmbientMotif.oceanBubbles => Icons.water_drop_rounded,
      ShopAmbientMotif.silverAurora => Icons.diamond_outlined,
      _ => Icons.campaign_rounded,
    };

    final double radius = switch (motif) {
      ShopAmbientMotif.quantumOrbit => 5.5,
      ShopAmbientMotif.silverAurora => 7.0,
      _ => 999.0,
    };

    final Color borderColor = switch (motif) {
      ShopAmbientMotif.cosmicStars => const Color(0xCCFDE047),
      ShopAmbientMotif.quantumOrbit => const Color(0xDD22D3EE),
      ShopAmbientMotif.silverAurora => Colors.white.withValues(alpha: 0.72),
      _ => Colors.white.withValues(alpha: dark ? 0.28 : 0.55),
    };

    return Container(
      key: const ValueKey('chat_group_notice_badge'),
      margin: const EdgeInsets.only(right: 6),
      padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: active
              ? grad
              : [
                  grad.first.withValues(alpha: dark ? 0.34 : 0.22),
                  grad.last.withValues(alpha: dark ? 0.26 : 0.16),
                ],
        ),
        border: Border.all(
          color: active ? borderColor : grad.first.withValues(alpha: 0.35),
          width: motif == ShopAmbientMotif.quantumOrbit ? 1.1 : 0.85,
        ),
        boxShadow: active
            ? [
                BoxShadow(
                  color: grad.first.withValues(alpha: dark ? 0.36 : 0.26),
                  blurRadius: 7,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 11.5,
            color: active ? Colors.white : grad.first,
          ),
          const SizedBox(width: 2.5),
          Text(
            '群公告',
            style: TextStyle(
              color: active ? Colors.white : grad.first,
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: motif == ShopAmbientMotif.quantumOrbit ? 0.5 : 0.2,
              height: 1.15,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConversationPreview(Chat chat, _ChatGlassPalette palette) {
    final notice = chat.isGroup
        ? parseCircleNoticePreview(chat.lastMessage)
        : null;
    if (notice != null) {
      final active = !CircleNoticeAckStore.instance.isAcknowledged(notice.id);
      final senderPrefix =
          chat.lastSenderName?.isNotEmpty == true
          ? '${chat.lastSenderName}：'
          : '';
      return Row(
        children: [
          _buildThemeGroupNoticeBadge(context, palette, active: active),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  if (chat.mentionedMe)
                    const TextSpan(
                      text: '[有人@我] ',
                      style: TextStyle(
                        color: AppColors.danger,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  TextSpan(
                    text: '$senderPrefix${notice.title}',
                    style: TextStyle(
                      color: active ? palette.textPrimary : palette.textSecondary,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13),
            ),
          ),
        ],
      );
    }

    final preview = _conversationPreview(chat);
    final isPoints =
        preview.contains('[星贝赠礼]') || preview.contains('[星贝福袋]');
    if (!chat.mentionedMe) {
      return Text(
        preview,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: isPoints ? palette.accentIcon : palette.textSecondary,
          fontSize: 13,
          fontWeight: isPoints ? FontWeight.w500 : FontWeight.w400,
        ),
      );
    }
    return Text.rich(
      TextSpan(
        children: [
          const TextSpan(
            text: '[有人@我] ',
            style: TextStyle(
              color: AppColors.danger,
              fontWeight: FontWeight.w500,
            ),
          ),
          TextSpan(
            text: preview,
            style: TextStyle(color: palette.textSecondary),
          ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 13),
    );
  }

  Widget _buildUnreadBadge(Chat chat) {
    final label = chat.unreadCount > 99 ? '99+' : chat.unreadCount.toString();
    return Container(
      key: ValueKey('chat_unread_badge_${chat.userName}'),
      constraints: const BoxConstraints(minWidth: 19, minHeight: 19),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.danger,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          height: 1.1,
        ),
      ),
    );
  }

  Widget _buildMutedUnreadDot(Chat chat, _ChatGlassPalette palette) {
    return Container(
      key: ValueKey('chat_muted_unread_dot_${chat.userName}'),
      width: 9,
      height: 9,
      decoration: BoxDecoration(
        color: palette.accentIcon.withValues(alpha: 0.65),
        shape: BoxShape.circle,
      ),
    );
  }

  Widget _buildConversationTile(Chat chat, _ChatGlassPalette palette) {
    final radius = BorderRadius.circular(18);
    final skin = ShopSkin.of(context);
    final accent = skin.spec.accent(palette.isDark);
    final notice = chat.isGroup
        ? parseCircleNoticePreview(chat.lastMessage)
        : null;
    final hasActiveNotice =
        notice != null &&
        !CircleNoticeAckStore.instance.isAcknowledged(notice.id);
    final Color cardBg = hasActiveNotice
        ? Color.alphaBlend(
            accent.withValues(alpha: palette.isDark ? 0.14 : 0.065),
            palette.glassCardBg,
          )
        : chat.isPinned
        ? Color.alphaBlend(
            accent.withValues(alpha: palette.isDark ? 0.12 : 0.055),
            palette.glassCardBg,
          )
        : palette.glassCardBg;
    final Color cardBorder = hasActiveNotice
        ? accent.withValues(alpha: palette.isDark ? 0.44 : 0.30)
        : chat.isPinned
        ? accent.withValues(alpha: palette.isDark ? 0.34 : 0.24)
        : palette.glassCardBorder;

    return Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(
          color: cardBorder,
          width: hasActiveNotice ? 1.2 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: hasActiveNotice
                ? accent.withValues(alpha: palette.isDark ? 0.18 : 0.11)
                : palette.glassShadow,
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: SwipeActionCell(
        key: ValueKey('chat_${chat.isGroup}_${chat.userName}'),
        backgroundColor: cardBg,
        borderRadius: radius,
        collapseBeforeDelete: true,
        isPinned: chat.isPinned,
        onPin: () => _togglePinConversation(chat),
        onDelete: () => _hideConversation(chat),
        child: _conversationRow(
          chat,
          _buildConversationAvatar(chat, palette),
          () => _openChat(chat),
          palette: palette,
        ),
      ),
    );
  }

  Widget _conversationRow(
    Chat chat,
    Widget avatar,
    VoidCallback open, {
    required _ChatGlassPalette palette,
    bool official = false,
  }) {
    return InkWell(
      onTap: open,
      borderRadius: BorderRadius.circular(18),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 72),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              avatar,
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  chat.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: palette.textPrimary,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              if (official) ...[
                                const SizedBox(width: 4),
                                Icon(
                                  Icons.verified_rounded,
                                  color: palette.accentIcon,
                                  size: 15.5,
                                  semanticLabel: '全信官方',
                                ),
                              ],
                              if (!chat.isGroup && !official)
                                ListenableBuilder(
                                  listenable: SparkStore.instance,
                                  builder: (context, _) {
                                    final spark = SparkStore.instance.of(
                                      chat.userName,
                                    );
                                    if (spark == null ||
                                        !spark.isVisibleInList) {
                                      return const SizedBox.shrink();
                                    }
                                    return Padding(
                                      padding: const EdgeInsets.only(left: 5),
                                      child: SparkMiniBadge(spark: spark),
                                    );
                                  },
                                ),
                              if (chat.isGroup) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5.5,
                                    vertical: 1.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: palette.groupTagBg,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    '群',
                                    style: TextStyle(
                                      color: palette.groupTagFg,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      height: 1.1,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (chat.isPinned) ...[
                          Icon(
                            Icons.push_pin_rounded,
                            key: ValueKey('chat_pinned_icon_${chat.userName}'),
                            size: 13,
                            color: palette.accentIcon,
                          ),
                          const SizedBox(width: 4),
                        ],
                        Text(
                          chat.time,
                          style: TextStyle(
                            color: palette.textSecondary,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Expanded(
                          child: _buildConversationPreview(chat, palette),
                        ),
                        if (chat.isGroup && chat.isMuted) ...[
                          const SizedBox(width: 6),
                          Icon(
                            Icons.notifications_off_outlined,
                            color: palette.textSecondary.withValues(alpha: 0.7),
                            size: 14.5,
                          ),
                        ],
                        if (chat.hasMutedUnread) ...[
                          const SizedBox(width: 6),
                          _buildMutedUnreadDot(chat, palette),
                        ] else if (chat.unreadCount > 0) ...[
                          const SizedBox(width: 8),
                          _buildUnreadBadge(chat),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _noticeTile(SystemNotice notice, _ChatGlassPalette palette) {
    final chat = Chat(
      name: '系统通知',
      avatar: '',
      lastMessage: notice.preview,
      time: GlobalUtil.formatChatTimestamp(notice.at),
      unreadCount: _inbox.unread,
      userName: 'system:notice',
      isOnline: false,
      updateTime: notice.at,
    );
    final radius = BorderRadius.circular(18);
    return Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(color: palette.glassCardBorder, width: 1),
        boxShadow: [
          BoxShadow(
            color: palette.glassShadow,
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        key: const ValueKey('system_notice_conversation'),
        color: palette.glassCardBg,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: _conversationRow(
          chat,
          const SizedBox.square(
            dimension: 48,
            child: FittedBox(child: NoticeAvatar()),
          ),
          () {
            FocusScope.of(context).unfocus();
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => SystemNoticePage(_inbox)),
            );
          },
          palette: palette,
          official: true,
        ),
      ),
    );
  }

  Widget _buildConversationList(_ChatGlassPalette palette) {
    final last = _inbox.active ? _inbox.latest : null;
    final pinnedCount = _chats.where((c) => c.isPinned).length;
    final entries = <(bool, int, Widget Function())>[
      for (final chat in _chats)
        (
          chat.isPinned,
          chat.updateTime,
          () => _buildConversationTile(chat, palette),
        ),
    ];
    void insertUnpinned(int stamp, Widget Function() builder) {
      final at = entries.indexWhere(
        (entry) => !entry.$1 && entry.$2 < stamp,
      );
      entries.insert(
        at < 0 ? entries.length : (at < pinnedCount ? pinnedCount : at),
        (false, stamp, builder),
      );
    }

    if (last != null) {
      insertUnpinned(last.at, () => _noticeTile(last, palette));
    }
    for (final room in flash.tiles) {
      if (room['state'] == 'formal' &&
          _chats.any(
            (chat) => chat.isGroup && chat.userName == room['id'].toString(),
          )) {
        continue;
      }
      final stamp = (room['updated'] ?? room['created']) as int;
      insertUnpinned(
        stamp,
        () => FlashTile(room, key: ValueKey("flash-row-${room['id']}")),
      );
    }
    if (entries.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: palette.iconTileBg,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.chat_bubble_outline_rounded,
                size: 28,
                color: palette.accentIcon,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '暂无聊天会话',
              style: TextStyle(color: palette.textSecondary, fontSize: 14),
            ),
            if (_inbox.active && _inbox.failed)
              TextButton.icon(
                onPressed: _inbox.refresh,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('重试同步系统通知'),
              ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      color: palette.accentIcon,
      onRefresh: () async {
        await Future.wait([fetchConversations(), _inbox.refresh(), flash.sync()]);
      },
      child: ListView.separated(
        key: const ValueKey('chat_conversation_list'),
        controller: _conversationScrollController,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          10,
          4,
          10,
          MediaQuery.paddingOf(context).bottom + 18,
        ),
        itemCount: entries.length,
        separatorBuilder: (_, _) => const SizedBox(height: 9),
        itemBuilder: (context, index) => entries[index].$3(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = _ChatGlassPalette.of(context);
    final jadePalette = JadeGlassPalette.of(context);
    final searching = _searchQuery.trim().isNotEmpty;
    final overlayStyle =
        (jadePalette.isDark
                ? SystemUiOverlayStyle.light
                : SystemUiOverlayStyle.dark)
            .copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: Colors.transparent,
            );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: Scaffold(
        backgroundColor: palette.pageBg,
        body: Stack(
          children: [
            Positioned.fill(child: JadeAmbientBackdrop(palette: jadePalette)),
            SafeArea(
            bottom: false,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  child: Stack(alignment: Alignment.center, children: [
                    Align(alignment: Alignment.centerRight, child: IconButton(
                      tooltip: '发起闪聊',
                      icon: Icon(Icons.bolt_rounded, color: palette.accentIcon),
                      onPressed: () => Navigator.push(context,
                          MaterialPageRoute(builder: (_) => const FlashCreatePage())),
                    )),
                    Text(
                      '聊天',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 17.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ]),
                ),
                _buildSearchBar(palette),
                if (!searching) _buildUnreadSummary(palette),
                Expanded(
                  child: KeyedSubtree(
                    key: const ValueKey('chat_list_surface'),
                    child: searching
                        ? _buildSearchResults(palette)
                        : ListenableBuilder(
                            listenable: flash,
                            builder: (_, _) => _buildConversationList(palette),
                          ),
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

class _ChatAvatarGlyphPainter extends CustomPainter {
  const _ChatAvatarGlyphPainter({
    required this.glyph,
    required this.color,
    required this.fontSize,
  });

  final String glyph;
  final Color color;
  final double fontSize;

  @override
  void paint(Canvas canvas, Size size) {
    final painter = TextPainter(
      text: TextSpan(
        text: glyph,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final offset = Offset(
      (size.width - painter.width) / 2,
      (size.height - painter.height) / 2,
    );
    painter.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(_ChatAvatarGlyphPainter oldDelegate) =>
      oldDelegate.glyph != glyph ||
      oldDelegate.color != color ||
      oldDelegate.fontSize != fontSize;
}

class _ChatGlassPalette {
  const _ChatGlassPalette({
    required this.isDark,
    required this.pageBg,
    required this.ringInner,
    required this.glassCardBg,
    required this.glassCardBorder,
    required this.glassShadow,
    required this.ambientGlowLeft,
    required this.ambientGlowRight,
    required this.textPrimary,
    required this.textSecondary,
    required this.accentIcon,
    required this.iconTileBg,
    required this.groupTagBg,
    required this.groupTagFg,
  });

  final bool isDark;
  final Color pageBg;
  final Color ringInner;
  final Color glassCardBg;
  final Color glassCardBorder;
  final Color glassShadow;
  final Color ambientGlowLeft;
  final Color ambientGlowRight;
  final Color textPrimary;
  final Color textSecondary;
  final Color accentIcon;
  final Color iconTileBg;
  final Color groupTagBg;
  final Color groupTagFg;

  factory _ChatGlassPalette.of(BuildContext context) {
    if (ShopSkin.of(context).suite != 0) {
      final p = JadeGlassPalette.of(context);
      return _ChatGlassPalette(
        isDark: p.isDark,
        pageBg: p.pageBg,
        glassCardBg: p.glassCardBg,
        glassCardBorder: p.glassCardBorder,
        glassShadow: p.glassShadow,
        ambientGlowLeft: p.ambientGlowLeft,
        ambientGlowRight: p.ambientGlowRight,
        textPrimary: p.textPrimary,
        textSecondary: p.textSecondary,
        accentIcon: p.accentIcon,
        iconTileBg: p.emeraldTileBg,
        ringInner: p.glassCardBg,
        groupTagBg: p.tealTileBg,
        groupTagFg: p.tealIcon,
      );
    }
    if (context.isDarkMode) {
      return const _ChatGlassPalette(
        isDark: true,
        pageBg: Color(0xFF0B1210),
        ringInner: Color(0xFF16231E),
        glassCardBg: Color(0xC2182520),
        glassCardBorder: Color(0x266EE7B7),
        glassShadow: Color(0x3D000000),
        ambientGlowLeft: Color(0x3810B981),
        ambientGlowRight: Color(0x242DD4BF),
        textPrimary: Color(0xFFEDF8F3),
        textSecondary: Color(0xFF89A599),
        accentIcon: Color(0xFF34D399),
        iconTileBg: Color(0x3310B981),
        groupTagBg: Color(0x3314B8A6),
        groupTagFg: Color(0xFF5EEAD4),
      );
    }
    return const _ChatGlassPalette(
      isDark: false,
      pageBg: Color(0xFFF3F8F6),
      ringInner: Color(0xFFFFFFFF),
      glassCardBg: Color(0xE0FFFFFF),
      glassCardBorder: Color(0xFFFFFFFF),
      glassShadow: Color(0x120F4C36),
      ambientGlowLeft: Color(0x4D6EE7B7),
      ambientGlowRight: Color(0x4099F6E4),
      textPrimary: Color(0xFF11241D),
      textSecondary: Color(0xFF677D74),
      accentIcon: Color(0xFF059669),
      iconTileBg: Color(0xFFE6F9F0),
      groupTagBg: Color(0xFFE6F7F4),
      groupTagFg: Color(0xFF0D9488),
    );
  }
}

class _ChatSearchResult {
  final Chat chat;
  final Message latestMatch;
  final int matchCount;

  const _ChatSearchResult({
    required this.chat,
    required this.latestMatch,
    required this.matchCount,
  });
}

// 聊天数据模型
class Chat {
  final String name;
  final String avatar;
  final String lastMessage;
  final String time;
  final int unreadCount;
  final int rawUnreadCount;
  final String userName;
  final bool isGroup; // 是否为群聊
  final bool isOnline;
  final String? lastSenderName; // 群聊最后一条消息的发送者名称
  final int updateTime;
  final bool isMuted;
  final bool hasMutedUnread;
  final bool mentionedMe;
  final bool isPinned;
  final int pinnedAt;

  Chat({
    required this.name,
    required this.avatar,
    required this.lastMessage,
    required this.time,
    required this.unreadCount,
    int? rawUnreadCount,
    required this.userName,
    this.isGroup = false,
    this.isOnline = false,
    this.lastSenderName,
    required this.updateTime,
    this.isMuted = false,
    this.hasMutedUnread = false,
    this.mentionedMe = false,
    this.isPinned = false,
    this.pinnedAt = 0,
  }) : rawUnreadCount = rawUnreadCount ?? unreadCount;

  Chat copyWith({
    String? lastMessage,
    String? time,
    int? unreadCount,
    int? rawUnreadCount,
    bool? isOnline,
    String? lastSenderName,
    bool clearLastSenderName = false,
    int? updateTime,
    bool? isMuted,
    bool? hasMutedUnread,
    bool? mentionedMe,
    bool? isPinned,
    int? pinnedAt,
  }) {
    return Chat(
      name: name,
      avatar: avatar,
      lastMessage: lastMessage ?? this.lastMessage,
      time: time ?? this.time,
      unreadCount: unreadCount ?? this.unreadCount,
      rawUnreadCount: rawUnreadCount ?? this.rawUnreadCount,
      userName: userName,
      isGroup: isGroup,
      isOnline: isOnline ?? this.isOnline,
      lastSenderName: clearLastSenderName
          ? null
          : lastSenderName ?? this.lastSenderName,
      updateTime: updateTime ?? this.updateTime,
      isMuted: isMuted ?? this.isMuted,
      hasMutedUnread: hasMutedUnread ?? this.hasMutedUnread,
      mentionedMe: mentionedMe ?? this.mentionedMe,
      isPinned: isPinned ?? this.isPinned,
      pinnedAt: pinnedAt ?? this.pinnedAt,
    );
  }

  factory Chat.fromCacheJson(Map<String, dynamic> json) {
    int readInt(String key) => int.tryParse(json[key]?.toString() ?? '') ?? 0;
    bool readBool(String key) => json[key] == true || json[key] == 1;
    return Chat(
      name: json['name']?.toString() ?? '',
      avatar: json['avatar']?.toString() ?? '',
      lastMessage: _chatPreview(json['lastMessage']?.toString() ?? ''),
      time: json['time']?.toString() ?? '',
      unreadCount: readInt('unreadCount'),
      rawUnreadCount: readInt('rawUnreadCount'),
      userName: json['userName']?.toString() ?? '',
      isGroup: readBool('isGroup'),
      isOnline: readBool('isOnline'),
      lastSenderName: json['lastSenderName']?.toString(),
      updateTime: readInt('updateTime'),
      isMuted: readBool('isMuted'),
      hasMutedUnread: readBool('hasMutedUnread'),
      mentionedMe: readBool('mentionedMe'),
      isPinned: readBool('isPinned'),
      pinnedAt: readInt('pinnedAt'),
    );
  }

  Map<String, dynamic> toCacheJson() => {
    'name': name,
    'avatar': avatar,
    'lastMessage': lastMessage,
    'time': time,
    'unreadCount': unreadCount,
    'rawUnreadCount': rawUnreadCount,
    'userName': userName,
    'isGroup': isGroup,
    'isOnline': isOnline,
    if (lastSenderName != null) 'lastSenderName': lastSenderName,
    'updateTime': updateTime,
    'isMuted': isMuted,
    'hasMutedUnread': hasMutedUnread,
    'mentionedMe': mentionedMe,
    'isPinned': isPinned,
    if (pinnedAt > 0) 'pinnedAt': pinnedAt,
  };
}

List<Chat> sortChatsByLatest(Iterable<Chat> chats) {
  final sortedChats = List<Chat>.of(chats);
  sortedChats.sort((a, b) {
    if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
    final byTime = b.updateTime.compareTo(a.updateTime);
    if (byTime != 0) return byTime;
    return b.pinnedAt.compareTo(a.pinnedAt);
  });
  return sortedChats;
}

Chat applyVisibleLocalMessagePreview(
  Chat chat,
  Iterable<Message> visibleMessages, {
  String Function(Message message)? senderLabel,
}) {
  Message? latest;
  for (final message in visibleMessages) {
    if (latest == null ||
        message.timestamp > latest.timestamp ||
        (message.timestamp == latest.timestamp &&
            message.msgId > latest.msgId)) {
      latest = message;
    }
  }
  if (latest == null) {
    return chat.copyWith(
      lastMessage: '',
      time: '',
      updateTime: 0,
      clearLastSenderName: true,
      mentionedMe: false,
    );
  }
  final formatted = GlobalUtil.formatTimestamp(latest.timestamp);
  return chat.copyWith(
    lastMessage: latest.isPrivacy
        ? privacyMessagePreviewLabel
        : messageQuotePreview(latest),
    time: formatted.length >= 16 ? formatted.substring(11, 16) : formatted,
    updateTime: latest.timestamp,
    lastSenderName: latest.isPrivacy ? null : senderLabel?.call(latest),
    clearLastSenderName:
        latest.isPrivacy || (chat.isGroup && senderLabel == null),
    mentionedMe: false,
  );
}

String conversationPreviewText(Chat chat) {
  if (chat.lastMessage == privacyMessagePreviewLabel) {
    return privacyMessagePreviewLabel;
  }
  if (chat.isGroup && chat.lastSenderName?.isNotEmpty == true) {
    return '${chat.lastSenderName}：${chat.lastMessage}';
  }
  return chat.lastMessage;
}

String _chatPreview(String content) {
  if (isDriveCard(content)) return '[全信云盘]';
  if (isPlanCard(content)) return '[计划导图]';
  return chatVoicePreview(
    ChatEffectSticker.formatPreview(GameInvite.preview(pointPreview(content))),
  );
}

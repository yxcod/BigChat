import 'package:flutter_base/core/network/media_capacity.dart';
import 'package:flutter_base/features/star_shop/shop.dart';
import 'package:flutter_base/features/spark/spark_store.dart';
import 'package:flutter_base/features/star_shop/space_theme_fx.dart';
import '../core/cache/image_download_service.dart';
import '../features/chat/domain/chat_realtime_event.dart';
import '../features/chat/domain/history_pager.dart';
import '../features/lan/lan_history.dart';
import '../features/games/game_session.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';
import '../utils/storageUtil.dart';
import '../model/userInfoModel.dart';
import '../model/friendInfoModel.dart';
import '../model/messageModel.dart';
import '../model/groupMemberModel.dart';
import '../utils/http.dart';
import '../api/getChatMessagesAPI.dart';
import '../core/config/app_config.dart';
import '../features/chat/application/chat_store.dart';
import '../features/chat/domain/chat_message_mapper.dart';
import '../features/chat/domain/chat_time_formatter.dart';
import '../features/chat/domain/read_all_policy.dart';
import '../features/chat/data/chat_local_cache.dart';
import '../features/chat/data/hidden_messages_store.dart';
import '../features/groups/application/group_member_cache.dart';
import '../features/account/data/user_info_cache.dart';
import '../features/groups/data/group_data_cache.dart';

class GlobalUtil {
  String? _token;
  String? _userName;
  bool? _isLoading;
  UserInfoModel? _userInfoModel;
  bool? _isChatting;
  String? _currentChatUserName;
  bool _isOnChatTab = true;
  final privacyUnlocked = ValueNotifier<int>(0);
  bool _isAppForeground = true;
  Function(String, int)? onUnreadCountChanged;

  final ChatStore _chatStore = ChatStore();
  final _historyChanges = StreamController<String>.broadcast();
  Stream<String> get historyChanges => _historyChanges.stream;

  void receivePrivateReceipt(String peer, int id, String session) {
    final me = userName ?? '';
    if (me.isEmpty ||
        peer.isEmpty ||
        id <= 0 ||
        session != generateSessionId(me, peer)) {
      return;
    }
    if (_chatStore.applyPrivateReceipt(peer, id, session)) {
      _scheduleChatCacheWrite(peer);
      _historyChanges.add(peer);
    }
  }

  void receiveReadEvent(ChatRealtimeEvent event) {
    if (event.data['type'] == 'read_ack') {
      receivePrivateReceipt(
        event.readerId,
        event.messageId,
        event.conversationId,
      );
      return;
    }
    if (event.code != 100) return;
    final time = int.tryParse(event.data['readTime']?.toString() ?? '') ?? 0;
    if (event.type == ChatRealtimeEventType.groupReadReceipt) {
      receiveGroupReceipt(
        event.groupId,
        event.readThroughMessageId,
        event.readerId,
        time,
        through: true,
      );
    } else if (event.data['type'] == 'groupChatCallback' &&
        event.deliveryStatus == 'read' &&
        !event.isPrivacy) {
      receiveGroupReceipt(
        event.groupId,
        event.messageId,
        event.data['sender']?.toString() ?? '',
        time,
      );
    }
  }

  void receiveGroupReceipt(
    int groupId,
    int id,
    String reader,
    int time, {
    bool through = false,
  }) {
    if (groupId <= 0 || id <= 0 || reader.isEmpty || reader == userName) return;
    final key = groupConversationKey(groupId);
    var changed = false;
    for (final message in getChatRecords(key)) {
      if (through ? message.msgId > id : message.msgId != id) continue;
      if (message.recordGroupRead(reader, time)) changed = true;
    }
    if (changed) {
      _scheduleChatCacheWrite(key);
      _historyChanges.add(key);
    }
  }

  final _clearedConversations = StreamController<String>.broadcast(sync: true);
  Stream<String> get clearedConversations => _clearedConversations.stream;
  final _pagers = <String, HistoryPager>{};
  HistoryPager historyPager(String key) => _pagers.putIfAbsent(
    key,
    () => HistoryPager(group: key.startsWith('group:')),
  );

  bool isCurrentHistory(String key, HistoryPager pager) =>
      identical(_pagers[key], pager);

  final Map<String, int> _historyVersions = {};
  final Map<String, String> _acceptedRequests = {};
  final Map<(String, String), Future<void>> _cacheWrites = {};

  // 同一账号同一会话按顺序写盘，避免较早的保存覆盖后来的删除。
  Future<void> _writeChatCache(
    String owner,
    String key,
    Future<void> Function() write,
  ) async {
    final id = (owner, key);
    final previous = _cacheWrites[id];
    final next = () async {
      if (previous != null) {
        try {
          await previous;
        } catch (_) {
          /* 继续执行本次写入 */
        }
      }
      await write();
    }();
    _cacheWrites[id] = next;
    try {
      await next;
    } finally {
      if (identical(_cacheWrites[id], next)) _cacheWrites.remove(id);
    }
  }

  final ChatLocalCache _chatLocalCache = ChatLocalCache();
  final HiddenMessagesStore _hiddenMessagesStore = HiddenMessagesStore();
  final GroupMemberCache _groupMemberCache = GroupMemberCache();
  final UserInfoCache _userInfoCache = UserInfoCache();
  final GroupDataCache _groupDataCache = GroupDataCache();
  final Map<String, Timer> _chatCacheWriteTimers = {};
  final _privacyMessageTimers =
      <int, ({String peer, Timer timer, bool read})>{};
  final ValueNotifier<int> privacyMessagesRevision = ValueNotifier<int>(0);
  final ValueNotifier<int> friendshipRevision = ValueNotifier<int>(0);

  static final GlobalUtil _instance = GlobalUtil._internal();
  factory GlobalUtil() {
    return _instance;
  }
  GlobalUtil._internal();

  static String groupConversationKey(Object groupId) => 'group:$groupId';

  UserInfoModel get userInfoModel =>
      _userInfoModel ?? UserInfoModel.formJSON({});
  String get baseURL => AppConfig.apiBaseUrl;
  String get baseWebSocketURL => AppConfig.webSocketBaseUrl;
  String? get token => _token ?? StorageUtil.getString('global_token');
  String? get userName => _userName ?? StorageUtil.getString('global_userName');
  bool? get isLoading => _isLoading ?? StorageUtil.getBool('global_isLoading');
  bool? get isChatting => _isChatting ?? false;
  String? get currentChatUserName => _currentChatUserName;
  bool get isOnChatTab => _isOnChatTab;
  bool get isAppForeground => _isAppForeground;

  bool isConversationVisible(String conversationKey) {
    return _isAppForeground &&
        (_isChatting ?? false) &&
        _currentChatUserName == conversationKey;
  }

  void activateConversation(String conversationKey) {
    _isChatting = true;
    _currentChatUserName = conversationKey;
  }

  void deactivateConversation(String conversationKey) {
    if (_currentChatUserName != conversationKey) return;
    _isChatting = false;
    _currentChatUserName = null;
  }

  void setAppForeground(bool value) {
    _isAppForeground = value;
  }

  set token(String? value) {
    _token = value;
    if (value != null) {
      StorageUtil.setString('global_token', value);
    }
  }

  set userName(String? value) {
    final previousValue = _userName ?? StorageUtil.getString('global_userName');
    if (previousValue != null &&
        previousValue.isNotEmpty &&
        value != null &&
        value.isNotEmpty &&
        previousValue != value) {
      resetSessionState();
    }
    _userName = value;
    if (value != null) {
      StorageUtil.setString('global_userName', value);
    }
  }

  bool hasPrivacyMessage(int id) => _privacyMessageTimers.containsKey(id);

  Future<void> discardChatState() async {
    resetSessionState();
    await Future.wait(
      _cacheWrites.values.toList().map((f) => f.catchError((_) {})),
    );
    await _hiddenMessagesStore.discard();
    resetSessionState();
  }

  void resetSessionState() {
    Wardrobe.clear();
    SparkStore.instance.clear();
    PeerOutfitCache.clear(clearOverride: false);
    ImageDiagnostics.active = null;
    GameSession.current.clear();
    for (final timer in _imageReceipts.values) {
      timer.cancel();
    }
    _imageReceipts.clear();
    for (final timer in _chatCacheWriteTimers.values) {
      timer.cancel();
    }
    _chatCacheWriteTimers.clear();
    for (final item in _privacyMessageTimers.values) {
      item.timer.cancel();
    }
    _privacyMessageTimers.clear();
    privacyMessagesRevision.value++;
    _chatStore.clearAllMessages();
    _chatStore.clearAllUnreadMessages();
    _historyVersions.clear();
    _pagers.clear();
    _acceptedRequests.clear();
    _groupMemberCache.clear();
    _userInfoModel = null;
    friendshipRevision.value++;
    _isChatting = false;
    _currentChatUserName = null;
    _isAppForeground = true;
    onUnreadCountChanged = null;
    _userName = null;
    _token = null;
  }

  set isLoading(bool? value) {
    _isLoading = value;
    if (value != null) {
      StorageUtil.setBool('global_isLoading', value);
    }
  }

  set isChatting(bool? value) {
    _isChatting = value;
  }

  set isOnChatTab(bool value) {
    _isOnChatTab = value;
  }

  set currentChatUserName(String? value) {
    _currentChatUserName = value;
  }

  set userInfoModel(UserInfoModel? value) {
    _userInfoModel = value;
    final ownerId = userName?.trim() ?? '';
    if (value != null && ownerId.isNotEmpty) {
      unawaited(_userInfoCache.save(ownerId, value));
    }
  }

  bool hydrateUserInfoFromLocal() {
    final ownerId = userName?.trim() ?? '';
    if (ownerId.isEmpty) return false;
    final cached = _userInfoCache.load(ownerId);
    if (cached == null) return false;
    _userInfoModel = cached;
    return true;
  }

  // 管理未读消息的方法

  // 添加一条未读消息
  void addUnreadMessage(String userName, int msgId) {
    final owner = this.userName;
    _chatStore.addUnreadMessage(userName, msgId);

    // 通知未读消息数变化，使用addPostFrameCallback确保不在构建过程中调用
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (owner == this.userName) {
        onUnreadCountChanged?.call(userName, getUnreadCount(userName));
      }
    });
  }

  // 获取某个用户的所有未读消息ID
  List<int> getUnreadMessages(String userName) {
    return _chatStore.unreadMessageIds(userName);
  }

  // 清除某个用户的所有未读消息
  void clearUnreadMessages(String userName) {
    final owner = this.userName;
    _chatStore.clearUnreadMessages(userName);

    // 通知未读消息数变化，使用addPostFrameCallback确保不在构建过程中调用
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (owner == this.userName) {
        onUnreadCountChanged?.call(userName, getUnreadCount(userName));
      }
    });
  }

  // 获取某个用户的未读消息数
  int getUnreadCount(String userName) {
    return _chatStore.unreadCount(userName);
  }

  // 聊天记录管理方法

  // 添加消息到聊天记录
  bool addMessage(String userName, Message message) {
    if (_isMessageHidden(userName, message.msgId)) return false;
    if (_chatStore.addMessage(userName, message)) {
      if (message.isPrivacy) {
        _schedulePrivacyDestroy(
          userName,
          message.msgId,
          Duration(seconds: message.privacyUnreadDelaySeconds),
        );
      } else {
        _scheduleChatCacheWrite(userName);
      }
      return true;
    }
    return false;
  }

  // 获取某个用户的所有聊天记录
  List<Message> getChatRecords(String userName) {
    return _chatStore.messages(userName);
  }

  // 获取聊天记录的当前加载数量
  int getChatRecordsCount(String userName) {
    return _chatStore.messageCount(userName);
  }

  String? conversationIdForMessage(int messageId) {
    return _chatStore.conversationIdForMessage(messageId);
  }

  Future<bool> hydrateChatRecords(String conversationId) async {
    if (_chatStore.messageCount(conversationId) > 0) return true;
    final ownerId = userName ?? '';
    if (ownerId.isEmpty) return false;

    final version = _historyVersions[conversationId];
    final pending = _cacheWrites[(ownerId, conversationId)];
    if (pending != null) await pending;
    var messages = _filterHiddenMessages(
      conversationId,
      await _chatLocalCache.load(ownerId, conversationId),
    );
    if (ownerId != userName || version != _historyVersions[conversationId]) {
      return false;
    }
    if (messages.isEmpty && conversationId.startsWith('group:')) {
      final legacyId = conversationId.substring('group:'.length);
      messages = _filterHiddenMessages(
        conversationId,
        await _chatLocalCache.load(ownerId, legacyId),
      );
      if (messages.isNotEmpty) {
        if (userName != ownerId ||
            version != _historyVersions[conversationId]) {
          return false;
        }
        _chatStore.restoreMessages(conversationId, messages);
        await persistChatRecords(conversationId);
        return true;
      }
    }
    if (messages.isEmpty || userName != ownerId) return false;
    final changed = _chatStore.restoreMessages(conversationId, messages);
    if (changed) _scheduleChatCacheWrite(conversationId);
    return true;
  }

  int getLatestChatTimestamp(String conversationId) {
    return _chatStore
        .messages(conversationId)
        .fold<int>(
          0,
          (latest, message) =>
              message.timestamp > latest ? message.timestamp : latest,
        );
  }

  bool needsPrivateHistory(
    String peer, {
    required int updateTime,
    required String lastMsgId,
    required int unreadCount,
  }) {
    if (getLatestChatTimestamp(peer) < updateTime) return true;
    // A local send or clock skew can put the cache ahead of an offline message.
    final id = int.tryParse(lastMsgId);
    return unreadCount > 0 &&
        id != null &&
        id > 0 &&
        !_isMessageHidden(peer, id) &&
        !getChatRecords(peer).any((message) => message.msgId == id);
  }

  void _scheduleChatCacheWrite(String conversationId) {
    _chatCacheWriteTimers[conversationId]?.cancel();
    _chatCacheWriteTimers[conversationId] = Timer(
      const Duration(milliseconds: 400),
      () => unawaited(persistChatRecords(conversationId)),
    );
  }

  Future<void> persistChatRecords(String conversationId) async {
    final ownerId = userName ?? '';
    if (ownerId.isEmpty) return;
    final messages = _chatStore
        .messageSnapshot(conversationId)
        .where((message) => !message.isPrivacy)
        .toList();
    await _writeChatCache(
      ownerId,
      conversationId,
      () => _chatLocalCache.save(ownerId, conversationId, messages),
    );
  }

  Future<void> replaceChatRecords(
    String conversationId,
    List<Message> messages,
  ) async {
    final localQuotes = <int, MessageQuote>{
      for (final message in _chatStore.messages(conversationId))
        if (message.quote != null) message.msgId: message.quote!,
    };
    final visibleMessages = _filterHiddenMessages(conversationId, messages).map(
      (message) {
        final localQuote = localQuotes[message.msgId];
        return message.quote == null && localQuote != null
            ? message.withQuote(localQuote)
            : message;
      },
    ).toList();
    _chatStore.replaceMessages(conversationId, visibleMessages);
    await persistChatRecords(conversationId);
  }

  Future<void> mergeChatRecords(
    String conversationId,
    List<Message> messages, {
    bool restoreUnread = false,
    bool privateHistory = false,
  }) async {
    final visible = _filterHiddenMessages(conversationId, messages);
    _chatStore.mergeMessages(
      conversationId,
      visible,
      privateHistory: privateHistory,
    );
    if (restoreUnread) {
      for (final message in visible) {
        // The unread endpoint is authoritative even when a previous socket
        // accepted a callback locally but disconnected before delivery.
        if (!message.isMe) {
          _chatStore.addUnreadMessage(conversationId, message.msgId);
        }
      }
      final owner = userName;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (owner == userName) {
          onUnreadCountChanged?.call(
            conversationId,
            getUnreadCount(conversationId),
          );
        }
      });
    }
    _historyChanges.add(conversationId);
    await persistChatRecords(conversationId);
  }

  final _imageReceipts = <Message, Timer>{};

  void waitForImageReceipt(String key, Message image) {
    if (image.status != MessageStatus.sending) return;
    _imageReceipts[image] = Timer(const Duration(seconds: 30), () {
      _imageReceipts.remove(image);
      failPendingImage(key, image);
    });
  }

  void failPendingImage(String key, Message image) {
    if (image.status != MessageStatus.sending ||
        !getChatRecords(key).contains(image)) {
      return;
    }
    if (image.isRead) {
      image.status = MessageStatus.read;
      _historyChanges.add(key);
      return;
    }
    image.status = MessageStatus.failed;
    _historyChanges.add(key);
    if (!image.isPrivacy) _scheduleChatCacheWrite(key);
  }

  void updateOutgoingMessageStatus(int messageId, MessageStatus status) {
    final conversationId = _chatStore.updateMessageStatus(messageId, status);
    if (_imageReceipts.isNotEmpty && status != MessageStatus.sending) {
      _imageReceipts.removeWhere((image, timer) {
        if (image.msgId != messageId) return false;
        timer.cancel();
        return true;
      });
    }
    if (conversationId != null) _scheduleChatCacheWrite(conversationId);
  }

  void reconcileOutgoingMessageId(int clientMessageId, int serverMessageId) {
    if (clientMessageId <= 0 || serverMessageId <= 0) return;
    final conversationId = _chatStore.reconcileMessageId(
      clientMessageId,
      serverMessageId,
    );
    if (conversationId != null) _scheduleChatCacheWrite(conversationId);
  }

  Future<void> flushChatRecordsToLocal() async {
    for (final timer in _chatCacheWriteTimers.values) {
      timer.cancel();
    }
    _chatCacheWriteTimers.clear();
    await Future.wait(_chatStore.conversationIds.map(persistChatRecords));
  }

  // 对话框、会话列表和重连可能同时请求同一个窗口。
  final _privateLoads = <(HistoryPager, bool, int), Future<void>>{};

  Future<void> loadChatRecords(String peer, int count, {bool older = false}) {
    final owner = userName ?? '';
    if (owner.isEmpty) return Future.error(StateError('当前用户未登录'));
    final pager = historyPager(peer);
    final key = (pager, older, count);
    return _privateLoads.putIfAbsent(key, () async {
      try {
        final rows = await getChatMessagesApi(
          pager: pager,
          older: older,
          conversationId: generateSessionId(owner, peer),
          userName: owner,
          count: count,
        );
        if (userName != owner ||
            !isCurrentHistory(peer, pager) ||
            rows.isEmpty) {
          return;
        }
        final messages = rows
            .map(
              (row) => ChatMessageMapper.fromPrivateRecord(
                row,
                currentUserId: owner,
              ),
            )
            .toList();
        await mergeChatRecords(peer, messages, privateHistory: true);
      } finally {
        _privateLoads.remove(key);
      }
    });
  }

  // 加载更多聊天记录
  Future<void> loadMoreChatRecords(String userName) async {
    final pager = historyPager(userName);
    if (pager.hasOlder) {
      await loadChatRecords(userName, pager.limit(older: true), older: true);
    }
  }

  // 清除某个用户的所有聊天记录
  void clearChatRecords(String userName) {
    _pagers.remove(userName);
    _chatStore.clearMessages(userName);
  }

  // HTTP 接受申请和 WebSocket 通知可能以任意顺序到达，只重置一次。
  void beginFriendship(String peer, Map request) {
    final requestId = request['id'];
    if (requestId == null || peer.isEmpty) return;
    final key = "${requestId}_${request['updateTime']}";
    if (_acceptedRequests[peer] == key) return;
    _acceptedRequests[peer] = key;
    unawaited(deleteChatRecords(peer));
  }

  Future<void> removeFriendAndChat(String peer) async {
    if (peer.isEmpty) return;
    _acceptedRequests.remove(peer);
    removeCachedFriend(peer);
    friendshipRevision.value++;
    await deleteChatRecords(peer);
  }

  // 删除内存及磁盘中的指定会话记录，防止下次启动从本地缓存恢复。
  Future<void> deleteChatRecords(String conversationId) async {
    final ownerId = userName ?? '';
    _historyVersions[conversationId] =
        (_historyVersions[conversationId] ?? 0) + 1;
    _chatCacheWriteTimers.remove(conversationId)?.cancel();
    _privacyMessageTimers.removeWhere((_, entry) {
      if (entry.peer != conversationId) return false;
      entry.timer.cancel();
      return true;
    });
    _pagers.remove(conversationId);
    _chatStore.clearMessages(conversationId);
    privacyMessagesRevision.value++;
    _chatStore.clearUnreadMessages(conversationId);
    _clearedConversations.add(conversationId);
    _historyChanges.add(conversationId);
    if (ownerId.isEmpty) return;
    try {
      await _writeChatCache(ownerId, conversationId, () async {
        await _chatLocalCache.delete(ownerId, conversationId);
        if (!conversationId.startsWith('group:'))
          await LanHistory(ownerId, conversationId).clear();
        if (conversationId.startsWith('group:')) {
          await _chatLocalCache.delete(
            ownerId,
            conversationId.substring('group:'.length),
          );
        }
      });
    } catch (error) {
      debugPrint('清理本地聊天缓存失败：$error');
    }
  }

  // 清除所有聊天记录
  void clearAllChatRecords() {
    _pagers.clear();
    _chatStore.clearAllMessages();
  }

  // 标记特定消息为已读
  void markMessageAsRead(String userName, int msgId) {
    _chatStore.markMessageAsRead(userName, msgId);
    final message = _chatStore
        .messages(userName)
        .where((item) => item.msgId == msgId)
        .firstOrNull;
    if (message?.isPrivacy != true) _scheduleChatCacheWrite(userName);
  }

  // History can arrive before the socket reconnects. Only consume IDs for
  // callbacks queued on the live connection, so a reconnect can drain the rest.
  void acknowledgeVisiblePrivateMessages(
    String peer,
    bool Function(Map<String, dynamic>) send,
  ) {
    final me = userName ?? '';
    if (!isConversationVisible(peer) || me.isEmpty || peer.isEmpty) return;
    final pending = pendingReadAcks(
      messages: getChatRecords(peer),
      unreadMessageIds: getUnreadMessages(peer),
      fallbackSenderId: peer,
    );
    if (pending.isEmpty) return;
    final session = generateSessionId(me, peer);
    for (final ack in pending) {
      if (!send({
        'type': 'chatCallback',
        'msgId': ack.messageId,
        'receiveId': peer,
        'sender': me,
        'sessionId': session,
        if (ack.isPrivacy) 'privacyMode': true,
      })) {
        break;
      }
      _chatStore.removeUnreadMessage(peer, ack.messageId);
      _chatStore.markMessageAsRead(peer, ack.messageId);
      if (ack.isPrivacy) {
        startLocalPrivacyRead(peer, ack.messageId);
      } else {
        _scheduleChatCacheWrite(peer);
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (userName == me) {
        onUnreadCountChanged?.call(peer, getUnreadCount(peer));
      }
    });
  }

  // 标记所有消息为已读
  void markAllMessagesAsRead(String userName) {
    for (final m in getChatRecords(userName)) {
      if (m.isPrivacy && !m.isMe) {
        schedulePrivacyReadDestroy(m.msgId, m.privacyReadDelaySeconds);
      }
    }
    _chatStore.markAllIncomingMessagesAsRead(userName);
    _scheduleChatCacheWrite(userName);
  }

  // 删除指定消息
  void deleteMessage(String userName, int msgId) {
    final message = _chatStore
        .messages(userName)
        .where((item) => item.msgId == msgId)
        .firstOrNull;
    if (message?.isPrivacy == true) {
      destroyPrivacyMessage(msgId);
      return;
    }
    final ownerId = this.userName ?? '';
    if (ownerId.isNotEmpty) {
      unawaited(_hiddenMessagesStore.hide(ownerId, userName, msgId));
    }
    _chatStore.deleteMessage(userName, msgId);
    _scheduleChatCacheWrite(userName);
  }

  /// 服务器销毁隐私消息时只改内存，绝不写隐藏记录或聊天缓存。
  String? destroyPrivacyMessage(int msgId) {
    final entry = _privacyMessageTimers.remove(msgId);
    if (entry == null) return null;
    entry.timer.cancel();
    final conversationId = entry.peer;
    if (!getChatRecords(
      conversationId,
    ).any((m) => m.msgId == msgId && m.isPrivacy)) {
      return null;
    }
    _chatStore.deleteMessage(conversationId, msgId);
    _chatStore.removeUnreadMessage(conversationId, msgId);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      onUnreadCountChanged?.call(
        conversationId,
        _chatStore.unreadCount(conversationId),
      );
    });
    privacyMessagesRevision.value++;
    return conversationId;
  }

  // Start on local acknowledgement even if the server echo is lost.
  void startLocalPrivacyRead(String peer, int id) {
    final m = getChatRecords(
      peer,
    ).where((m) => m.msgId == id && m.isPrivacy && !m.isMe).firstOrNull;
    if (m != null) schedulePrivacyReadDestroy(id, m.privacyReadDelaySeconds);
  }

  void schedulePrivacyReadDestroy(int msgId, int seconds) {
    final entry = _privacyMessageTimers[msgId];
    if (entry == null || entry.read) return;
    // A group sender waits for all_read or the original unread timeout.
    if (entry.peer.startsWith('group:') &&
        getChatRecords(entry.peer).any((m) => m.msgId == msgId && m.isMe)) {
      return;
    }
    _schedulePrivacyDestroy(
      entry.peer,
      msgId,
      Duration(seconds: seconds.clamp(5, 60)),
      read: true,
    );
  }

  void _schedulePrivacyDestroy(
    String peer,
    int msgId,
    Duration delay, {
    bool read = false,
  }) {
    _privacyMessageTimers.remove(msgId)?.timer.cancel();
    _privacyMessageTimers[msgId] = (
      peer: peer,
      read: read,
      timer: Timer(delay, () => destroyPrivacyMessage(msgId)),
    );
  }

  bool _isMessageHidden(String conversationId, int messageId) {
    final ownerId = userName ?? '';
    if (ownerId.isEmpty) return false;
    return _hiddenMessagesStore.isHidden(ownerId, conversationId, messageId);
  }

  bool hasLocallyDeletedMessages(String conversationId) {
    final ownerId = userName ?? '';
    if (ownerId.isEmpty || conversationId.isEmpty) return false;
    return _hiddenMessagesStore.load(ownerId, conversationId).isNotEmpty;
  }

  List<Message> _filterHiddenMessages(
    String conversationId,
    Iterable<Message> messages,
  ) {
    final ownerId = userName ?? '';
    if (ownerId.isEmpty) return List<Message>.from(messages);
    final hidden = _hiddenMessagesStore.load(ownerId, conversationId);
    if (hidden.isEmpty) return List<Message>.from(messages);
    return messages
        .where((message) => !hidden.contains(message.msgId))
        .toList();
  }

  // 群成员列表管理方法

  // 添加群成员列表
  void addGroupMembers(int groupId, List<GroupMemberModel> members) {
    _groupMemberCache.put(groupId, members);
    final ownerId = userName?.trim() ?? '';
    if (ownerId.isNotEmpty && members.isNotEmpty) {
      unawaited(_groupDataCache.saveMembers(ownerId, groupId, members));
    }
  }

  // 获取群成员列表
  List<GroupMemberModel> getGroupMembers(int groupId) {
    final inMemory = _groupMemberCache.get(groupId);
    if (inMemory.isNotEmpty) return inMemory;
    final ownerId = userName?.trim() ?? '';
    final persisted = _groupDataCache.loadMembers(ownerId, groupId);
    if (persisted.isNotEmpty) _groupMemberCache.put(groupId, persisted);
    return persisted;
  }

  // 清除群成员列表
  void clearGroupMembers(int groupId) {
    _groupMemberCache.remove(groupId);
    final ownerId = userName?.trim() ?? '';
    if (ownerId.isNotEmpty) {
      unawaited(_groupDataCache.removeMembers(ownerId, groupId));
    }
  }

  // 清除所有群成员列表
  void clearAllGroupMembers() {
    _groupMemberCache.clear();
  }

  //根据图片名生成图片的URL
  String getImageURL(String userName, String imageName, {Object? version}) {
    if (token == null) {
      throw Exception('Token is null');
    }
    const path = '/api/image/download';
    final baseUri = Uri.parse(AppConfig.downloadBase(path));
    return baseUri
        .replace(
          path: '${baseUri.path}$path',
          queryParameters: {
            'userName': userName,
            'imageName': imageName,
            if (version != null && version.toString().trim().isNotEmpty)
              'version': version.toString(),
          },
        )
        .toString();
  }

  // 根据视频名生成支持 HTTP Range 分段播放的视频 URL。
  String getVideoURL(String userName, String videoName) {
    if (token == null) {
      throw Exception('Token is null');
    }
    const path = '/api/video/download';
    final baseUri = Uri.parse(AppConfig.downloadBase(path));
    return baseUri
        .replace(
          path: '${baseUri.path}$path',
          queryParameters: {
            'userName': userName,
            'videoName': videoName,
          },
        )
        .toString();
  }

  String getAudioURL(String userName, String audioName) {
    const path = '/api/audio/download';
    final baseUri = Uri.parse(AppConfig.downloadBase(path));
    return baseUri
        .replace(
          path: '${baseUri.path}$path',
          queryParameters: {'userName': userName, 'audioName': audioName},
        )
        .toString();
  }

  String getFileURL(String userName, String fileName) {
    const path = '/api/file/download';
    final baseUri = Uri.parse(AppConfig.downloadBase(path));
    return baseUri
        .replace(
          path: '${baseUri.path}$path',
          queryParameters: {'userName': userName, 'fileName': fileName},
        )
        .toString();
  }

  String getChatWebSocketURL(String userName) {
    final baseUri = Uri.parse(baseWebSocketURL);
    return baseUri
        .replace(
          path: '${baseUri.path}/api/chat',
          queryParameters: {'userName': userName},
        )
        .toString();
  }

  // 保存聊天记录到本地
  Future<void> saveChatRecordsToLocal(
    String myUserName,
    String otherUserName,
    List<Message> messages,
  ) async {
    try {
      await _chatLocalCache.save(
        myUserName,
        otherUserName,
        _filterHiddenMessages(otherUserName, messages),
      );
    } catch (e) {
      // 处理保存失败的情况
      if (kDebugMode) {
        debugPrint('保存聊天记录到本地失败: $e');
      }
      rethrow;
    }
  }

  // 从本地读取聊天记录到内存
  Future<List<Message>> loadChatRecordsFromLocal(
    String myUserName,
    String otherUserName,
  ) async {
    try {
      return _filterHiddenMessages(
        otherUserName,
        await _chatLocalCache.load(myUserName, otherUserName),
      );
    } catch (e) {
      // 处理读取失败的情况
      if (kDebugMode) {
        debugPrint('从本地读取聊天记录失败: $e');
      }
      return [];
    }
  }

  //获取当前时间戳
  static int getCurrentTimestamp() {
    return DateTime.now().millisecondsSinceEpoch;
  }

  // 生成会话ID：将userName转换为数字比较大小，较大的放在前面
  static String generateSessionId(
    String currentUserName,
    String otherUserName,
  ) {
    String firstUserName;
    String secondUserName;

    try {
      // 尝试将userName转换为int进行比较
      int currentUserId = int.parse(currentUserName);
      int otherUserId = int.parse(otherUserName);

      if (currentUserId > otherUserId) {
        firstUserName = currentUserName;
        secondUserName = otherUserName;
      } else {
        firstUserName = otherUserName;
        secondUserName = currentUserName;
      }
    } catch (e) {
      // 如果转换失败，使用字母顺序排序作为备选方案
      List<String> userNames = [currentUserName, otherUserName];
      userNames.sort();
      firstUserName = userNames[1];
      secondUserName = userNames[0];
    }

    return '${firstUserName}_$secondUserName';
  }

  //将时间戳转成string时间格式
  static String formatTimestamp(
    int timestamp, {
    bool showMilliseconds = false,
  }) {
    final dateTime = DateTime.fromMillisecondsSinceEpoch(timestamp);
    final formatter = DateFormat('yyyy-MM-dd HH:mm:ss');
    return formatter.format(dateTime);
  }

  /// 聊天消息时间：当天显示时分，今年显示月日时分，往年显示年月日时分。
  static String formatChatTimestamp(int timestamp, {DateTime? referenceTime}) {
    return ChatTimeFormatter.format(timestamp, referenceTime: referenceTime);
  }

  //根据userName查找FriendInfoModel
  FriendInfoModel getFriendInfoByUserName(String userName) {
    final friendList = _userInfoModel?.friendListData ?? [];
    return friendList.firstWhere(
      (f) => f.userName == userName,
      orElse: () => FriendInfoModel.formJSON({'userName': userName}),
    );
  }

  bool hasFriend(String userName) {
    final normalizedUserName = userName.trim();
    if (normalizedUserName.isEmpty) return false;
    return (_userInfoModel?.friendListData ?? const <FriendInfoModel>[]).any(
      (friend) => friend.userName?.trim() == normalizedUserName,
    );
  }

  bool updateCachedFriendRemark(String userName, String remark) {
    final normalizedUserName = userName.trim();
    final friendList = _userInfoModel?.friendListData;
    if (normalizedUserName.isEmpty || friendList == null) return false;
    for (final friend in friendList) {
      if (friend.userName == normalizedUserName) {
        friend.remarks = remark.trim();
        return true;
      }
    }
    return false;
  }

  bool removeCachedFriend(String userName) {
    final normalizedUserName = userName.trim();
    final friendList = _userInfoModel?.friendListData;
    if (normalizedUserName.isEmpty || friendList == null) return false;
    final previousLength = friendList.length;
    friendList.removeWhere((friend) => friend.userName == normalizedUserName);
    final changed = friendList.length != previousLength;
    if (changed) userInfoModel = _userInfoModel;
    return changed;
  }

  // 打开相册选择图片并上传头像
  Future<Uint8List?> selectAndUploadAvatar(String imageName) async {
    try {
      // 打开相册选择图片
      final ImagePicker picker = ImagePicker();
      final XFile? image = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80, // 图片质量
        maxWidth: 800, // 最大宽度
        maxHeight: 800, // 最大高度
      );

      if (image == null) {
        // 用户取消了选择
        debugPrint("图片读取失败");
        return null;
      }

      // 获取当前用户名
      final String userName = this.userName ?? '';
      if (userName.isEmpty) {
        throw Exception('无法获取当前用户信息');
      }

      // 上传图片
      final imageLength = await image.length();
      if (imageLength > 5 * 1024 * 1024) {
        throw Exception('图片压缩后仍超过5MB，请选择较小的图片');
      }

      final bool isSuccess = await HttpUtil().uploadImageFile(
        imageName,
        image.path,
        cachePhoto: true,
        userName: userName,
      );

      // 检查上传结果
      if (isSuccess) {
        // 上传成功，更新全局用户信息中的头像
        final UserInfoModel currentUserInfo = userInfoModel;
        userInfoModel = UserInfoModel(
          userName: currentUserInfo.userName,
          nickName: currentUserInfo.nickName,
          avatar: imageName, // 头像图片名
          gender: currentUserInfo.gender,
          region: currentUserInfo.region,
          signature: currentUserInfo.signature,
          friendListData: currentUserInfo.friendListData,
        );

        return image.readAsBytes();
      } else {
        throw Exception('上传失败');
      }
    } catch (e) {
      if (serverStorageFull(e)) rethrow;
      debugPrint('选择或上传头像失败: $e');
      return null;
    }
  }
}

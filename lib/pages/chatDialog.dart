import 'package:flutter_base/features/points/point_message.dart';
import 'package:flutter_base/features/points/point_gift.dart';
import '../shared/widgets/app_modal.dart';
import '../features/lan/lan_page.dart';
import '../features/lan/lan_history.dart';
import '../features/games/game_room.dart';
import '../features/games/invite_card.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
// import 'package:image_gallery_saver/image_gallery_saver.dart'; // 暂时禁用，等待修复兼容性问题
import 'package:dio/dio.dart';
import '../core/config/app_config.dart';
import '../utils/gloabl.dart';
import '../model/friendInfoModel.dart';
import '../utils/WebSocketManager.dart';
import '../model/messageModel.dart';
import '../utils/http.dart';
import '../utils/user_profile_navigator.dart';
import '../utils/presence_event.dart';
import '../shared/widgets/user_avatar.dart';
import '../shared/widgets/app_back_button.dart';
import '../shared/widgets/chat_more_actions_sheet.dart';
import '../shared/widgets/chat_composer_panel.dart';
import '../shared/widgets/chat_keyboard.dart';
import '../shared/widgets/chat_media_picker.dart';
import '../shared/widgets/chat_composer_toolbar.dart';
import '../shared/widgets/chat_time_separator.dart';
import '../shared/utils/chat_scroll_util.dart';
import '../shared/widgets/chat_background.dart';
import '../features/location/data/app_location_service.dart';
import '../features/location/domain/distance_retry.dart';
import '../features/location/presentation/chat_location_draft.dart';
import '../core/media/video_media.dart';
import '../core/media/video_thumbnail_cache.dart';
import '../core/media/chat_file.dart';
import '../core/media/app_media_url.dart';
import '../shared/widgets/app_video_player.dart';
import '../shared/widgets/chat_file_message.dart';
import '../shared/widgets/app_voice_message.dart';
import '../shared/widgets/hold_to_record_field.dart';
import '../shared/widgets/message_action_menu.dart';
import '../shared/widgets/quoted_message_view.dart';
import '../shared/widgets/top_aligned_reversed_list.dart';
import '../shared/widgets/app_selectable_text.dart';
import '../shared/widgets/chat_photo_message.dart';
import '../core/media/chat_media_saver.dart';
import '../shared/utils/chat_file_save_ui.dart';
import '../core/media/voice_message.dart';
import '../core/media/voice_media.dart';
import '../features/calls/application/call_coordinator.dart';
import '../app/theme/app_colors.dart';
import '../app/theme/app_theme_context.dart';
import '../features/privacy/application/privacy_settings_service.dart';
import '../core/navigation/app_route_observer.dart';
import '../features/chat/application/chat_image_send.dart';
import '../features/chat/domain/private_delivery_failure.dart';

class ChatDialogPage extends StatefulWidget {
  ChatDialogPage({Key? key}) : super(key: key);
  @override
  _ChatDialogPageState createState() => _ChatDialogPageState();
}

class _ChatDialogPageState extends State<ChatDialogPage>
    with RouteAware, WidgetsBindingObserver {
  PrivacySettingsService get _privacy => PrivacySettingsService.instance;

  bool _canSendInCurrentMode() {
    if (_peerNoLongerFriend) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('信息发送失败，对方已不是你的好友'),
            duration: Duration(seconds: 2),
          ),
        );
      }
      return false;
    }
    if (!_privacy.enabled || friendInfo?.isOnline == true) return true;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('隐私模式下无法向离线用户发送消息'),
          duration: Duration(seconds: 2),
        ),
      );
    }
    return false;
  }

  String? id;
  FriendInfoModel? friendInfo;
  WebSocketManager _wsManager = WebSocketManager();
  WebSocketMessageSubscription? _messageSubscription;
  WebSocketStatusSubscription? _statusSubscription;
  StreamSubscription<String>? _lanCleared;
  StreamSubscription<String>? _historySubscription;
  final FocusNode _textFieldFocusNode = FocusNode();
  final _scrollController = ScrollController();
  bool _isLoadingMore = false;
  bool _refreshingHistory = false;
  bool _isUploadingImage = false;
  bool _isUploadingVideo = false;
  double _videoUploadProgress = 0;
  CancelToken? _videoUploadCancelToken;
  final Map<int, String> _localVideoPaths = {};
  final Map<int, double> _videoMessageProgress = {};
  final Set<int> _failedVideoMessageIds = {};
  bool _isUploadingFile = false;
  double _fileUploadProgress = 0;
  CancelToken? _fileUploadCancelToken;
  final Map<int, double> _fileMessageProgress = {};
  final Set<int> _failedFileMessageIds = {};
  CancelToken? _audioUploadCancelToken;
  bool _isUploadingAudio = false;
  bool _isResolvingLocation = false;
  bool _isMoreActionsVisible = false;
  MessageQuote? _pendingQuote;
  Timer? _distanceTimer;
  String? _distanceStartedFor;
  int? _distanceMeters;
  bool _distanceLoading = false;
  String? _distanceStatus;
  bool _peerNoLongerFriend = false;
  static const int _distanceMaxAttempts = 2;
  static const Duration _distanceAttemptTimeout = Duration(seconds: 5);
  PageRoute<dynamic>? _observedRoute;

  bool get _isConversationActuallyVisible {
    final peer = id;
    return peer != null &&
        mounted &&
        ModalRoute.of(context)?.isCurrent == true &&
        GlobalUtil().isConversationVisible(peer);
  }

  void _onUnlocked() {
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    _activateCurrentConversation();
    unawaited(_loadInitialChatRecords());
  }

  void _activateCurrentConversation() {
    final peer = id;
    if (peer == null || !mounted || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    GlobalUtil().activateConversation(peer);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_isConversationActuallyVisible) return;
      _acknowledgeVisibleUnreadMessages();
    });
  }

  void _deactivateCurrentConversation() {
    final peer = id;
    if (peer != null) GlobalUtil().deactivateConversation(peer);
  }

  @override
  void didPush() => _activateCurrentConversation();

  @override
  void didPopNext() {
    _activateCurrentConversation();
    if (mounted) setState(() {});
  }

  @override
  void didPushNext() => _deactivateCurrentConversation();

  @override
  void didPop() => _deactivateCurrentConversation();

  @override
  void initState() {
    super.initState();
    GlobalUtil().privacyUnlocked.addListener(_onUnlocked);
    WidgetsBinding.instance.addObserver(this);
    _lanCleared = GlobalUtil().clearedConversations.listen((peer) {
      if (mounted && peer == id) {
        final h = _lan;
        if (h != null) _lan = LanHistory(h.owner, h.peer);
        for (final r in _local.where((e) => e.expires > 0)) {
          unawaited(r.remove().catchError((_) {}));
        }
        setState(_local.clear);
      }
    });
    _historySubscription = GlobalUtil().historyChanges.listen((peer) {
      if (!mounted || peer != id) return;
      setState(() {});
      _acknowledgeVisibleUnreadMessages();
    });
    _statusSubscription = _wsManager.addStatusListener((status) {
      if (status == WebSocketStatus.connected &&
          _isConversationActuallyVisible) {
        _acknowledgeVisibleUnreadMessages();
        unawaited(_loadInitialChatRecords());
      }
    });
    CallCoordinator.instance.recordRevision.addListener(_refreshMessages);
    GlobalUtil().privacyMessagesRevision.addListener(_refreshMessages);
    GlobalUtil().friendshipRevision.addListener(_handleFriendshipChanged);
    _textFieldFocusNode.addListener(_handleComposerFocusChanged);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _activateCurrentConversation();
      _fetchFriendInfo();
      if (_isConversationActuallyVisible) unawaited(_loadInitialChatRecords());
      unawaited(_refreshDistance());
    }
  }

  void _refreshMessages() {
    if (mounted) setState(() {});
  }

  void _handleFriendshipChanged() {
    final peer = id;
    if (!mounted || peer == null || peer.isEmpty) return;
    final global = GlobalUtil();
    if (!global.hasFriend(peer)) return;
    setState(() {
      _peerNoLongerFriend = false;
      friendInfo = global.getFriendInfoByUserName(peer);
    });
  }

  void _handleComposerFocusChanged() {
    if (_textFieldFocusNode.hasFocus && _isMoreActionsVisible && mounted) {
      setState(() => _isMoreActionsVisible = false);
    }
  }

  // 加载更多聊天记录
  Future<void> _loadMoreChatRecords() async {
    final peer = id;
    if (peer == null ||
        _refreshingHistory ||
        _isLoadingMore ||
        !GlobalUtil().historyPager(peer).hasOlder) {
      return;
    }
    _isLoadingMore = true;
    try {
      await GlobalUtil().loadMoreChatRecords(peer);
      if (mounted && id == peer) setState(() {});
    } catch (error) {
      debugPrint('加载更多聊天记录失败: ${error.runtimeType}');
    } finally {
      _isLoadingMore = false;
    }
  }

  Future<void> _pickImage({ImageSource source = ImageSource.gallery}) async {
    if (_isUploadingImage || _isUploadingVideo || _isUploadingFile) return;
    final owner = GlobalUtil().userName;
    try {
      final image = await ImagePicker().pickImage(
        source: source,
        imageQuality: 82,
        maxWidth: 2048,
        maxHeight: 2048,
      );
      if (!mounted || image == null || GlobalUtil().userName != owner) return;
      if (!_canSendInCurrentMode()) return;
      final receiver = friendInfo?.userName ?? id ?? '';
      if (receiver.isEmpty) return;
      setState(() => _isUploadingImage = true);
      await ChatImageSend.send(
        path: image.path,
        peer: receiver,
        group: false,
        privacy: _privacy.settings,
        connected: () => _wsManager.isConnected,
        onInserted: () {
          if (!mounted) return;
          setState(() {});
          _scrollToBottom();
        },
        enqueue: (message) {
          if (message.isPrivacy != _privacy.enabled) return false;
          return _sendWebSocketMessage(
            msgId: message.msgId,
            content: message.content,
            receiver: receiver,
            conversationId: message.conversationId,
            messageType: MessageType.image,
          );
        },
      );
    } catch (error) {
      if (mounted && GlobalUtil().userName == owner) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is FormatException ? error.message : '图片发送失败，请检查网络或图片大小后重试',
            ),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } finally {
      if (mounted && _isUploadingImage)
        setState(() => _isUploadingImage = false);
    }
  }

  Future<void> _pickVideo({ImageSource source = ImageSource.gallery}) async {
    if (!_canSendInCurrentMode()) return;
    if (_isUploadingVideo || _isUploadingImage) return;
    Message? pendingMessage;
    int? pendingMessageId;
    String? privacyCoverPath;
    try {
      final video = await ImagePicker().pickVideo(source: source);
      if (video == null) return;
      await validateVideoFile(video.path);
      final receiver = friendInfo?.userName ?? '';
      if (receiver.isEmpty) throw Exception('无法获取接收者信息');
      final global = GlobalUtil();
      final msgId = DateTime.now().millisecondsSinceEpoch;
      pendingMessageId = msgId;
      final videoName =
          '${global.userName}_${receiver}_${msgId}.${videoExtension(video.path)}';
      pendingMessage = Message(
        msgId: msgId,
        content: videoName,
        isMe: true,
        time: _getTime(),
        isRead: false,
        conversationId: _generateConversationId(),
        messageType: MessageType.video,
        status: MessageStatus.sending,
        senderId: global.userName,
        isPrivacy: _privacy.enabled,
        privacyReadDelaySeconds: _privacy.settings.readDestroySeconds,
        privacyUnreadDelaySeconds: _privacy.settings.unreadDestroySeconds,
      );
      global.addMessage(receiver, pendingMessage);
      if (mounted) {
        setState(() {
          _isUploadingVideo = true;
          _videoUploadProgress = 0;
          _localVideoPaths[msgId] = video.path;
          _videoMessageProgress[msgId] = 0;
          _failedVideoMessageIds.remove(msgId);
        });
        _scrollToBottom();
      }

      if (!_wsManager.isConnected) throw Exception('当前网络未连接，请稍后重试');
      final videoUrl = global.getVideoURL(global.userName ?? '', videoName);
      final cachedVideoPath = _privacy.enabled
          ? video.path
          : await cacheUploadedVideo(
              video.path,
              videoUrl,
              suggestedFileName: videoName,
            );
      if (cachedVideoPath == null) throw Exception('无法将视频保存到本地缓存');
      final coverPath = await VideoThumbnailCache.resolve(cachedVideoPath);
      if (coverPath == null) throw Exception('无法生成视频封面');
      if (_privacy.enabled) privacyCoverPath = coverPath;
      if (mounted) {
        setState(() => _localVideoPaths[msgId] = cachedVideoPath);
      }
      final cancelToken = CancelToken();
      _videoUploadCancelToken = cancelToken;
      await HttpUtil().uploadImageFile(
        videoCoverName(videoName),
        coverPath,
        queryParameters: _privacy.enabled ? {'privacy': '1'} : null,
        cancelToken: cancelToken,
      );
      await HttpUtil().uploadVideoFile(
        videoName,
        cachedVideoPath,
        privacy: _privacy.enabled,
        cancelToken: cancelToken,
        onSendProgress: (sent, total) {
          if (mounted && total > 0) {
            final progress = (sent / total).clamp(0.0, 1.0);
            setState(() {
              _videoUploadProgress = progress;
              _videoMessageProgress[msgId] = progress;
            });
          }
        },
      );
      if (mounted) setState(() => _videoMessageProgress[msgId] = 1);
      final queued = _sendWebSocketMessage(
        msgId: msgId,
        content: videoName,
        receiver: receiver,
        conversationId: pendingMessage.conversationId,
        messageType: MessageType.video,
      );
      if (!queued) {
        throw Exception('消息发送失败，请检查网络连接');
      }
    } catch (error) {
      if (pendingMessage != null) pendingMessage.status = MessageStatus.failed;
      if (mounted) {
        if (pendingMessageId != null) {
          setState(() {
            _videoMessageProgress.remove(pendingMessageId);
            _failedVideoMessageIds.add(pendingMessageId!);
          });
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('视频发送失败：$error'),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } finally {
      if (privacyCoverPath != null) {
        try {
          await File(privacyCoverPath).delete();
        } catch (_) {}
      }
      _videoUploadCancelToken = null;
      if (mounted) {
        setState(() {
          _isUploadingVideo = false;
          _videoUploadProgress = 0;
        });
      }
    }
  }

  Future<void> _pickFile() async {
    if (!_canSendInCurrentMode()) return;
    if (_isUploadingFile || _isUploadingVideo || _isUploadingImage) return;
    Message? pendingMessage;
    int? pendingMessageId;
    try {
      final result = await FilePicker.pickFiles(
        allowMultiple: false,
        withData: false,
      );
      if (result == null || result.files.isEmpty) return;
      final selected = result.files.single;
      final path = selected.path;
      if (path == null || path.isEmpty) throw Exception('无法读取所选文件');
      final sizeBytes = await validateChatFile(path);
      final receiver = friendInfo?.userName ?? '';
      if (receiver.isEmpty) throw Exception('无法获取接收者信息');
      final global = GlobalUtil();
      final owner = global.userName ?? '';
      if (owner.isEmpty) throw Exception('无法获取当前用户信息');
      final msgId = DateTime.now().millisecondsSinceEpoch;
      pendingMessageId = msgId;
      final storedName = chatFileStoredName(
        ownerId: owner,
        targetId: receiver,
        messageId: msgId,
        originalName: selected.name,
      );
      final payload = ChatFilePayload(
        storedName: storedName,
        originalName: selected.name,
        sizeBytes: sizeBytes,
        ownerId: owner,
      );
      pendingMessage = Message(
        msgId: msgId,
        content: payload.encode(),
        isMe: true,
        time: _getTime(),
        isRead: false,
        conversationId: _generateConversationId(),
        messageType: MessageType.file,
        status: MessageStatus.sending,
        senderId: owner,
        isPrivacy: _privacy.enabled,
        privacyReadDelaySeconds: _privacy.settings.readDestroySeconds,
        privacyUnreadDelaySeconds: _privacy.settings.unreadDestroySeconds,
      );
      global.addMessage(receiver, pendingMessage);
      if (mounted) {
        setState(() {
          _isUploadingFile = true;
          _fileUploadProgress = 0;
          _fileMessageProgress[msgId] = 0;
          _failedFileMessageIds.remove(msgId);
        });
        _scrollToBottom();
      }
      if (!_wsManager.isConnected) throw Exception('当前网络未连接，请稍后重试');
      final cancelToken = CancelToken();
      _fileUploadCancelToken = cancelToken;
      await HttpUtil().uploadChatFile(
        storedName,
        path,
        userName: owner,
        privacy: _privacy.enabled,
        cancelToken: cancelToken,
        onSendProgress: (sent, total) {
          if (!mounted || total <= 0) return;
          final progress = (sent / total).clamp(0.0, 1.0);
          setState(() {
            _fileUploadProgress = progress;
            _fileMessageProgress[msgId] = progress;
          });
        },
      );
      if (mounted) setState(() => _fileMessageProgress[msgId] = 1);
      final queued = _sendWebSocketMessage(
        msgId: msgId,
        content: payload.encode(),
        receiver: receiver,
        conversationId: pendingMessage.conversationId,
        messageType: MessageType.file,
      );
      if (!queued) throw Exception('消息发送失败，请检查网络连接');
    } catch (error) {
      if (pendingMessage != null) pendingMessage.status = MessageStatus.failed;
      if (mounted) {
        if (pendingMessageId != null) {
          setState(() {
            _fileMessageProgress.remove(pendingMessageId);
            _failedFileMessageIds.add(pendingMessageId!);
          });
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('文件发送失败：$error'),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } finally {
      _fileUploadCancelToken = null;
      if (mounted) {
        setState(() {
          _isUploadingFile = false;
          _fileUploadProgress = 0;
        });
      }
    }
  }

  // 处理WebSocket接收的消息
  void _handleWebSocketMessage(dynamic message) {
    try {
      final parsed = message is String ? json.decode(message) : message;
      if (parsed is Map<String, dynamic>) _processParsedMessage(parsed);
    } catch (error) {
      debugPrint('处理私聊事件失败: ${error.runtimeType}');
    }
  }

  // 处理解析后的消息
  void _processParsedMessage(dynamic message) {
    if (message is Map<String, dynamic>) {
      // 处理不同类型的消息
      String messageType = message['type'] ?? 'message';

      switch (messageType) {
        case 'presence':
          final event = PresenceEvent.tryParse(message);
          if (event != null && event.userName == id) {
            final globalFriend = GlobalUtil().userInfoModel.friendListData
                ?.where((friend) => friend.userName == event.userName)
                .firstOrNull;
            if (globalFriend != null) globalFriend.isOnline = event.isOnline;
            if (mounted) {
              setState(() {
                friendInfo?.isOnline = event.isOnline;
              });
              unawaited(_refreshDistance());
            }
          }
          break;
        case 'message':
          // 普通消息
          debugPrint('处理普通消息');
          _handleReceivedMessage(message);
          break;
        case 'read_ack':
          // 已读确认
          debugPrint('处理已读确认');
          _handleReadAck(message);
          break;
        case 'delivery_ack':
          // 送达确认
          debugPrint('处理送达确认');
          _handleDeliveryAck(message);
          break;
        case 'friendRequestUpdated':
          if (message['action'] == 'accepted' ||
              message['action'] == 'deleted') {
            final currentUser = GlobalUtil().userName?.trim() ?? '';
            final fromUser = message['fromUserId']?.toString().trim() ?? '';
            final toUser = message['toUserId']?.toString().trim() ?? '';
            if (id != null &&
                ((fromUser == currentUser && toUser == id) ||
                    (toUser == currentUser && fromUser == id))) {
              setState(
                () => _peerNoLongerFriend = message['action'] == 'deleted',
              );
            }
          }
          break;
        case 'privacyMessageRead':
          _handleReadAck(message);
          break;
        case 'privacyMessageDestroy':
          final rawId = message['msgId'];
          final msgId = rawId is num
              ? rawId.toInt()
              : int.tryParse(rawId?.toString() ?? '');
          if (msgId != null) GlobalUtil().destroyPrivacyMessage(msgId);
          if (mounted) setState(() {});
          break;
        case 'videoCallAccept':
          // 视频通话接受
          debugPrint('处理视频通话接受');
          break;
        case 'videoCallReject':
          // 视频通话拒绝
          debugPrint('处理视频通话拒绝');
          _handleVideoCallReject(message);
          break;
        default:
          debugPrint('未知消息类型: $messageType');
      }
    } else {
      debugPrint('消息不是Map<String, dynamic>类型，类型: ${message.runtimeType}');
    }
  }

  // 处理接收到的普通消息
  void _handleReceivedMessage(Map<String, dynamic> messageData) {
    // 打印接收到的消息数据，用于调试

    // 解析消息内容
    String content = messageData['msgContent'] ?? '';
    // 修复类型不匹配：sendUserId可能是int或String类型
    dynamic senderValue = messageData['sendUserId'];
    String sender = senderValue != null ? senderValue.toString() : '';

    // 处理时间戳：必须确保是int类型
    dynamic timeValue = messageData['sendTime'];
    int timestamp = timeValue != null
        ? (timeValue is int
              ? timeValue
              : int.tryParse(timeValue.toString()) ??
                    DateTime.now().millisecondsSinceEpoch)
        : DateTime.now().millisecondsSinceEpoch;
    // 转换为UI显示的时间格式
    String time = _formatTimestamp(timestamp);

    // 确保msgId是int类型
    dynamic msgIdValue = messageData['msgId'];
    int msgId = msgIdValue != null
        ? (msgIdValue is int
              ? msgIdValue
              : int.tryParse(msgIdValue.toString()) ??
                    DateTime.now().millisecondsSinceEpoch)
        : DateTime.now().millisecondsSinceEpoch;

    final globalUtil = GlobalUtil();

    // 根据msgType判断消息类型：1文本 2图片
    final rawMsgType = messageData['msgType'];
    final msgType = rawMsgType is num
        ? rawMsgType.toInt()
        : int.tryParse(rawMsgType?.toString() ?? '') ?? 1;
    final messageType = switch (msgType) {
      2 => MessageType.image,
      3 => MessageType.audio,
      4 => MessageType.video,
      5 => MessageType.file,
      _ => MessageType.text,
    };

    final extensions = MessageExtensions.fromExtendInfo(
      messageData['extendInfo'],
      sender: sender,
      receiver: globalUtil.userName,
      messageId: msgId,
    );

    // 创建新消息对象
    Message newMessage = Message(
      msgId: msgId,
      content: content,
      isMe: false,
      time: time,
      isRead: false,
      conversationId: GlobalUtil.generateSessionId(
        globalUtil.userName ?? '',
        sender,
      ),
      messageType: messageType,
      status: MessageStatus.sent,
      senderId: sender,
      timestamp: timestamp,
      quote: extensions.quote,
      videoCallRecord: extensions.videoCallRecord,
      isFriendVerification: isFriendVerificationExtendInfo(
        messageData['extendInfo'],
      ),
      isPrivacy: messageData['privacyMode'] == true,
      privacyReadDelaySeconds:
          int.tryParse(
            messageData['privacyReadDelaySeconds']?.toString() ?? '',
          ) ??
          10,
      privacyUnreadDelaySeconds:
          int.tryParse(
            messageData['privacyUnreadDelaySeconds']?.toString() ?? '',
          ) ??
          180,
    );

    // 无论是否在当前聊天界面，都将消息添加到全局聊天记录中
    globalUtil.addMessage(sender, newMessage);

    // 检查是否在当前聊天界面且是当前聊天对象的消息
    final isCurrentChat = sender == id && _isConversationActuallyVisible;
    if (isCurrentChat) {
      debugPrint('在当前聊天界面，立即发送已读确认');
      // 在当前聊天界面，立即发送已读确认
      _acknowledgeVisibleUnreadMessages();
    } else {
      debugPrint('不在当前聊天界面，添加到未读消息列表');
      // 不在当前聊天界面，添加到未读消息列表
      globalUtil.addUnreadMessage(sender, msgId);
    }

    // 更新UI
    setState(() {});
  }

  void _handleReadAck(Map<String, dynamic> data) {
    final peer = id;
    final messageId = int.tryParse(data['msgId']?.toString() ?? '');
    if (peer == null ||
        messageId == null ||
        data['reader']?.toString() != peer) {
      return;
    }
    if (data['type'] == 'privacyMessageRead') {
      GlobalUtil().markMessageAsRead(peer, messageId);
    }
    _videoMessageProgress.remove(messageId);
    if (mounted) setState(() {});
  }

  // 处理送达确认
  void _handleDeliveryAck(Map<String, dynamic> messageData) {
    // 修复类型不匹配：msgId可能是int或String类型
    dynamic msgIdValue = messageData['msgId'];
    int? msgId;
    if (msgIdValue is int) {
      msgId = msgIdValue;
    } else if (msgIdValue is String) {
      msgId = int.tryParse(msgIdValue);
    }

    if (msgId != null && CallCoordinator.instance.isPendingRecord(msgId)) {
      return;
    }
    final isNotFriends = PrivateDeliveryFailure.isNotFriends(messageData);
    if (msgId != null && id != null) {
      // 使用全局聊天记录管理功能更新消息状态
      final globalUtil = GlobalUtil();
      List<Message> friendMessages = globalUtil.getChatRecords(id!);
      for (var message in friendMessages) {
        if (message.msgId == msgId && message.isMe) {
          final failed = messageData['status'] == 'failed';
          if (message.status != MessageStatus.read) {
            message.status = failed ? MessageStatus.failed : MessageStatus.sent;
          }
          _videoMessageProgress.remove(msgId);
          if (failed && message.messageType == MessageType.video) {
            _failedVideoMessageIds.add(msgId);
          }
          if (failed && message.messageType == MessageType.file) {
            _failedFileMessageIds.add(msgId);
          }
          break;
        }
      }
      if (isNotFriends) _peerNoLongerFriend = true;
      // 更新UI
      setState(() {});
      if (isNotFriends) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('信息发送失败，对方已不是你的好友'),
            duration: Duration(seconds: 3),
          ),
        );
      }
    }
  }

  // 处理视频通话拒绝
  void _handleVideoCallReject(Map<String, dynamic> messageData) {
    // 获取拒绝者信息
    String sender = messageData['sender'] ?? '';

    if (sender.isNotEmpty) {
      // 显示拒绝通知
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$sender 拒绝了您的视频通话邀请'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  //进入聊天界面后调该函数
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 从路由参数中获取userName
    final previousPeer = id;
    id = ModalRoute.of(context)?.settings.arguments as String?;
    final route = ModalRoute.of(context);
    if (route is PageRoute<dynamic> && !identical(route, _observedRoute)) {
      if (_observedRoute != null) appRouteObserver.unsubscribe(this);
      _observedRoute = route;
      appRouteObserver.subscribe(this, route);
    }
    final owner = GlobalUtil().userName;
    if (id != null &&
        owner != null &&
        (_lan?.owner != owner || _lan?.peer != id)) {
      final history = _lan = LanHistory(owner, id!);
      _local.clear();
      unawaited(_restoreLocal(history));
    }
    if (id != null && id != previousPeer) {
      _activateCurrentConversation();
      // 获取好友信息
      _fetchFriendInfo();

      // 确保WebSocket已连接
      _ensureWebSocketConnected();

      // 初始加载100条聊天记录
      _loadInitialChatRecords();
    }
  }

  // 初始加载聊天记录
  Future<void> _loadInitialChatRecords() async {
    if (id == null || _refreshingHistory) return;
    _refreshingHistory = true;
    try {
      final globalUtil = GlobalUtil();

      // 先立即展示本地缓存，再与服务端最近记录合并，避免在线期间漏收后永久缺失。
      final peer = id!;
      final owner = globalUtil.userName;
      await globalUtil.hydrateChatRecords(peer);
      if (!mounted || peer != id || owner != globalUtil.userName) return;
      setState(() {});
      await globalUtil.loadChatRecords(peer, 100);
      if (!mounted || peer != id || owner != globalUtil.userName) return;
      _acknowledgeVisibleUnreadMessages();

      if (mounted) setState(() {});
    } catch (e) {
      debugPrint('初始加载聊天记录失败: ${e.runtimeType}');
    } finally {
      _refreshingHistory = false;
    }
  }

  // 确保WebSocket已连接
  void _ensureWebSocketConnected() {
    _messageSubscription?.cancel();
    _messageSubscription = _wsManager.addMessageListener(
      _handleWebSocketMessage,
    );

    if (!_wsManager.isConnected) {
      _wsManager.connect(
        GlobalUtil().getChatWebSocketURL(GlobalUtil().userName ?? ''),
      );
    }
  }

  void _fetchFriendInfo() {
    final globalUtil = GlobalUtil();
    //final friendList = globalUtil.userInfoModel.friendListData ?? [];
    debugPrint("chatDia-------:$id");
    final foundFriend = globalUtil.getFriendInfoByUserName(id ?? "");
    setState(() {
      friendInfo = foundFriend;
    });
    _startDistanceRefresh();

    _acknowledgeVisibleUnreadMessages();
  }

  void _acknowledgeVisibleUnreadMessages() {
    if (!_isConversationActuallyVisible || !_wsManager.isConnected) return;
    GlobalUtil().acknowledgeVisiblePrivateMessages(id!, _wsManager.send);
  }

  void _startDistanceRefresh() {
    final peer = id;
    if (peer == null || peer.isEmpty || _distanceStartedFor == peer) return;
    _distanceStartedFor = peer;
    _distanceTimer?.cancel();
    unawaited(_refreshDistance());
  }

  void _scheduleNextDistanceRefresh() {
    _distanceTimer?.cancel();
    _distanceTimer = Timer(
      const Duration(minutes: 5),
      () => unawaited(_refreshDistance()),
    );
  }

  Future<void> _refreshDistance() async {
    final peer = id;
    if (peer == null || peer.isEmpty || _distanceLoading) return;
    if (mounted) {
      setState(() {
        _distanceLoading = true;
        _distanceStatus = null;
      });
    }
    try {
      final distance = await runDistanceAttempts<int?>(
        maxAttempts: _distanceMaxAttempts,
        attemptTimeout: _distanceAttemptTimeout,
        operation: () => AppLocationService().refreshDistance(
          peer,
          timeout: _distanceAttemptTimeout,
        ),
        shouldRetry: (error) {
          if (!mounted || id != peer) return false;
          final message = error.toString();
          // Permission/settings failures cannot be fixed by an immediate retry.
          return !message.contains('设置中开启') &&
              !message.contains('权限') &&
              !message.contains('定位服务');
        },
      );
      if (!mounted) return;
      setState(() {
        _distanceMeters = distance;
        _distanceStatus = distance == null ? '对方暂无位置' : null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        final message = error.toString();
        _distanceMeters = null;
        _distanceStatus = message.contains('设置中开启') ? '位置已关闭' : '未知';
      });
    } finally {
      if (mounted) setState(() => _distanceLoading = false);
      if (mounted) _scheduleNextDistanceRefresh();
    }
  }

  // 反向列表天然停在最新消息。只有用户主动发送时才改变阅读位置。
  void _scrollToBottom() {
    ChatScrollUtil.showLatest(_scrollController);
  }

  final TextEditingController _textController = TextEditingController();
  bool _isComposing = false;

  Future<void> _showMediaTypePicker(ImageSource source) async {
    if (_isMoreActionsVisible && mounted) {
      setState(() => _isMoreActionsVisible = false);
    }
    final mediaType = await showChatMediaPicker(
      context,
      editor: _textFieldFocusNode,
      capture: source == ImageSource.camera,
    );
    if (!mounted || mediaType == null) return;
    if (mediaType == ChatMediaKind.image) {
      await _pickImage(source: source);
    } else {
      await _pickVideo(source: source);
    }
  }

  void _toggleMoreActions() {
    dismissChatKeyboard(context, _textFieldFocusNode);
    setState(() => _isMoreActionsVisible = !_isMoreActionsVisible);
  }

  Future<void> _fillCurrentLocationDraft() async {
    if (_isResolvingLocation) return;
    setState(() => _isResolvingLocation = true);
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      const SnackBar(
        content: Text('正在获取当前位置…'),
        duration: const Duration(seconds: 2),
      ),
    );
    try {
      final place = await AppLocationService().locate();
      if (!mounted) return;
      final locationText = place.address.trim();
      if (locationText.isEmpty) throw Exception('未能解析当前位置');
      messenger.hideCurrentSnackBar();
      replaceChatDraftWithLocation(_textController, locationText);
      setState(() => _isComposing = true);
      _textFieldFocusNode.requestFocus();
    } catch (error) {
      if (!mounted) return;
      messenger.hideCurrentSnackBar();
      final message = error.toString().replaceFirst('Exception: ', '').trim();
      messenger.showSnackBar(
        SnackBar(
          content: Text(message.isEmpty ? '位置获取失败，请稍后重试' : message),
          duration: const Duration(seconds: 2),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isResolvingLocation = false);
      }
    }
  }

  LanHistory? _lan;
  final _local = <LanRecord>[];
  Future<void> _restoreLocal(LanHistory history) async {
    try {
      final saved = await history.load();
      if (!mounted || _lan != history) return;
      if (saved.isEmpty) return;
      final paths = _local.map((r) => r.file.path).toSet();
      setState(() => _local.addAll(saved.where((r) => paths.add(r.file.path))));
    } on FileSystemException {
      return;
    }
  }

  Future<void> _transfer() async {
    final h = _lan;
    if (h == null || h.owner != GlobalUtil().userName || _peerNoLongerFriend)
      return;
    setState(() => _isMoreActionsVisible = false);
    final record = await Navigator.push<LanRecord>(
      context,
      MaterialPageRoute(
        builder: (_) => LanPage(history: h, title: _privateChatTitle),
      ),
    );
    if (!mounted || record == null || _lan != h) return;
    setState(() => _local.add(record));
    _scrollToBottom();
    if (record.expires > 0) {
      await Future.delayed(
        DateTime.fromMillisecondsSinceEpoch(
          record.expires,
        ).difference(DateTime.now()),
      );
      if (mounted) setState(() => _local.remove(record));
    }
  }

  Future<void> _removeTransfer(LanRecord r) async {
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (c) => AppDialog(
        title: const Text('删除本机传输记录和文件？'),
        actions: [
          AppModalAction(
            onPressed: () => Navigator.pop(c),
            child: const Text('取消'),
          ),
          AppModalAction(
            destructive: true,
            onPressed: () => Navigator.pop(c, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await r.remove();
    if (mounted) setState(() => _local.remove(r));
  }

  Future<void> _handleMoreAction(ChatMoreActionType action) async {
    if (_isMoreActionsVisible && mounted) {
      setState(() => _isMoreActionsVisible = false);
    }
    switch (action) {
      case ChatMoreActionType.points:
        if (_privacy.enabled || !_canSendInCurrentMode()) return;
        final peer = friendInfo?.userName ?? id ?? '';
        if (peer.isEmpty) return;
        final name = [
          friendInfo?.remarks,
          friendInfo?.nickName,
          peer,
        ].whereType<String>().firstWhere((it) => it.trim().isNotEmpty);
        final msg = await composePoints(
          context,
          target: peer,
          name: name,
          avatar: friendInfo?.avatar ?? '',
          group: false,
        );
        if (!mounted ||
            msg == null ||
            msg['sendUserId'] != GlobalUtil().userName)
          return;
        final at = msg['sendTime'] as int;
        GlobalUtil().addMessage(
          peer,
          Message(
            msgId: msg['msgId'],
            content: msg['msgContent'],
            isMe: true,
            time: _formatTimestamp(at),
            timestamp: at,
            isRead: false,
            conversationId: msg['sessionId'],
            messageType: MessageType.text,
            status: MessageStatus.sent,
            senderId: msg['sendUserId'],
          ),
        );
        setState(() {});
        _scrollToBottom();
      case ChatMoreActionType.gallery:
        await _showMediaTypePicker(ImageSource.gallery);
      case ChatMoreActionType.capture:
        await _showMediaTypePicker(ImageSource.camera);
      case ChatMoreActionType.location:
        await _fillCurrentLocationDraft();
      case ChatMoreActionType.file:
        await _pickFile();
    }
  }

  void _quoteMessage(Message message) {
    final senderLabel = message.isMe
        ? '我'
        : (friendInfo?.remarks ??
              friendInfo?.nickName ??
              friendInfo?.userName ??
              message.senderId ??
              '对方');
    setState(() {
      _pendingQuote = MessageQuote(
        messageId: message.msgId,
        senderId:
            message.senderId ??
            (message.isMe ? GlobalUtil().userName ?? '' : id ?? ''),
        senderLabel: senderLabel,
        preview: messageQuotePreview(message),
        messageType: message.messageType,
      );
      _isMoreActionsVisible = false;
    });
    _textFieldFocusNode.requestFocus();
  }

  void _deleteLocalMessage(Message message) {
    ChatImageSend.of(message)?.cancel();
    final conversation = id ?? '';
    if (conversation.isEmpty) return;
    GlobalUtil().deleteMessage(conversation, message.msgId);
    setState(() {
      if (_pendingQuote?.messageId == message.msgId) _pendingQuote = null;
    });
  }

  String get _privateChatStatus {
    final onlinePrefix = friendInfo?.isOnline == true ? '在线 · ' : '';
    if (_distanceLoading) return '${onlinePrefix}距离计算中';
    if (_distanceMeters != null) {
      return '${onlinePrefix}距你 ${formatDistance(_distanceMeters!)}';
    }
    final status = _distanceStatus?.trim() ?? '';
    return '$onlinePrefix${status.isEmpty ? '位置未知' : status}';
  }

  String get _privateChatTitle {
    for (final candidate in <String?>[
      friendInfo?.remarks,
      friendInfo?.nickName,
      friendInfo?.userName,
      id,
    ]) {
      final value = candidate?.trim() ?? '';
      if (value.isNotEmpty) return value;
    }
    return '未知用户';
  }

  @override
  Widget build(BuildContext context) {
    final chat = GlobalUtil().getChatRecords(id ?? '');
    final friendMessages = _local.isEmpty
        ? chat
        : (<Message>[...chat, ..._local]
            ..sort((a, b) => a.timestamp.compareTo(b.timestamp)));
    return Scaffold(
      backgroundColor: context.appPageBackground,
      appBar: AppBar(
        centerTitle: true,
        titleSpacing: 0,
        leadingWidth: 56,
        leading: AppBackButton(
          onPressed: () {
            Navigator.pop(context);
          },
        ),
        title: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: !_distanceLoading ? _refreshDistance : null,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _privateChatTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: context.appTextPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.1,
                ),
              ),
              const SizedBox(height: 3),
              Row(
                key: const Key('private_chat_online_status'),
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (friendInfo?.isOnline == true) ...[
                    const SizedBox.square(
                      dimension: 7,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                  ],
                  Icon(
                    Icons.location_on_outlined,
                    size: 13,
                    color: context.appTextSecondary,
                  ),
                  const SizedBox(width: 2),
                  Flexible(
                    child: Text(
                      _privateChatStatus,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: context.appTextSecondary,
                        fontSize: 11.5,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        backgroundColor: context.appSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: context.appDivider),
        ),
        actions: [
          IconButton(
            key: const ValueKey('private_video_call_button'),
            tooltip: '视频通话',
            icon: Icon(
              Icons.videocam_outlined,
              color: context.appTextPrimary,
              size: 25,
            ),
            onPressed: () async {
              final peerId = friendInfo?.userName ?? id ?? '';
              final peerName = friendInfo?.remarks?.trim().isNotEmpty == true
                  ? friendInfo!.remarks!.trim()
                  : friendInfo?.nickName ?? peerId;
              final started = await CallCoordinator.instance.startPrivateCall(
                peerId: peerId,
                peerName: peerName,
              );
              if (!started && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('当前无法发起视频通话，请检查网络或结束现有通话')),
                );
              }
            },
          ),
        ],
      ),
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          // 点击空白区域隐藏键盘
          dismissChatKeyboard(context, _textFieldFocusNode);
          if (_isMoreActionsVisible) {
            setState(() => _isMoreActionsVisible = false);
          }
        },
        child: ChatBackground(
          child: Column(
            //聊天气泡
            children: [
              Expanded(
                child: TopAlignedReversedList(
                  padding: const EdgeInsets.fromLTRB(4, 12, 4, 16),
                  controller: _scrollController,
                  onLoadOlder: _loadMoreChatRecords,
                  // 使用当前聊天好友的全局消息列表，如果不存在则使用空列表
                  itemCount: friendMessages.length,
                  itemBuilder: (context, index) {
                    // 获取当前聊天好友的全局消息列表
                    final globalUtil = GlobalUtil();

                    final sourceIndex = friendMessages.length - 1 - index;
                    final message = friendMessages[sourceIndex];
                    final previous = sourceIndex > 0
                        ? friendMessages[sourceIndex - 1]
                        : null;
                    return Column(
                      children: [
                        if (shouldShowChatTimeSeparator(
                          current: message,
                          previous: previous,
                        ))
                          ChatTimeSeparator(label: message.time),
                        if (message is LanRecord)
                          LanBubble(
                            record: message,
                            onRemove: () => _removeTransfer(message),
                          )
                        else
                          MessageBubble(
                            message: message,
                            friendInfo: friendInfo,
                            currentUserAvatar: globalUtil.userInfoModel.avatar,
                            onProfileUpdated: () {
                              if (mounted) _fetchFriendInfo();
                            },
                            localVideoPath: _localVideoPaths[message.msgId],
                            videoUploadProgress:
                                _videoMessageProgress[message.msgId],
                            videoUploadFailed: _failedVideoMessageIds.contains(
                              message.msgId,
                            ),
                            fileUploadProgress:
                                _fileMessageProgress[message.msgId],
                            fileUploadFailed: _failedFileMessageIds.contains(
                              message.msgId,
                            ),
                            onDelete: () => _deleteLocalMessage(message),
                            onQuote: () => _quoteMessage(message),
                          ),
                        if (message.isFriendVerification)
                          const FriendVerificationDivider(),
                      ],
                    );
                  },
                ),
              ),
              if (_peerNoLongerFriend) _buildFriendshipInvalidNotice(),
              Divider(height: 1, color: context.appDivider),
              ChatComposerPanel(
                composer: _buildTextComposer(),
                moreActionsVisible: _isMoreActionsVisible,
                moreActions: ChatMoreActionsSheet(
                  pointsLabel: _privacy.enabled || _peerNoLongerFriend
                      ? null
                      : '赠送星贝',
                  onTransfer: _peerNoLongerFriend ? null : _transfer,
                  onSelected: (action) {
                    unawaited(_handleMoreAction(action));
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFriendshipInvalidNotice() {
    return Container(
      key: const ValueKey('private_chat_friendship_invalid_notice'),
      width: double.infinity,
      color: context.appSurface.withValues(alpha: 0.96),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '对方已不是你的好友，消息无法送达',
              style: TextStyle(color: context.appTextSecondary, fontSize: 12.5),
            ),
          ),
          TextButton(
            key: const ValueKey('private_chat_readd_friend_button'),
            onPressed: _openReaddFriendPage,
            child: const Text('添加对方为好友'),
          ),
        ],
      ),
    );
  }

  void _openReaddFriendPage() {
    final peer = friendInfo?.userName ?? id ?? '';
    if (peer.isEmpty) return;
    Navigator.of(context).pushNamed(
      '/addFriendRequestPage',
      arguments: <String, dynamic>{
        'phone': peer,
        'nickname': friendInfo?.nickName ?? peer,
        'avatar': friendInfo?.avatar ?? '',
        'region': friendInfo?.region ?? '',
      },
    );
  }

  Widget _buildTextComposer() {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 7, 6, 7),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_pendingQuote != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: QuoteComposerPreview(
                quote: _pendingQuote!,
                onClose: () => setState(() => _pendingQuote = null),
              ),
            ),
          ChatComposerToolbar(
            editor: HoldToRecordField(
              controller: _textController,
              focusNode: _textFieldFocusNode,
              enabled: !_isUploadingAudio,
              onChanged: (text) =>
                  setState(() => _isComposing = text.trim().isNotEmpty),
              onSubmitted: _handleSubmitted,
              onRecorded: _handleVoiceRecorded,
              onError: _showVoiceError,
            ),
            isComposing: _isComposing,
            isUploadingAudio: _isUploadingAudio,
            imageUploadActive: _isUploadingImage,
            isUploadingMedia: _isUploadingVideo || _isUploadingFile,
            mediaProgress: _isUploadingVideo && _videoUploadProgress > 0
                ? _videoUploadProgress
                : _isUploadingFile && _fileUploadProgress > 0
                ? _fileUploadProgress
                : null,
            onMedia: () => _showMediaTypePicker(ImageSource.gallery),
            onMore: _toggleMoreActions,
            onSend: () => _handleSubmitted(_textController.text),
          ),
        ],
      ),
    );
  }

  void _showVoiceError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  Future<void> _handleVoiceRecorded(VoiceRecordingResult recording) async {
    if (!_canSendInCurrentMode()) return;
    final receiver = friendInfo?.userName ?? id ?? '';
    final sender = GlobalUtil().userName ?? '';
    if (receiver.isEmpty || sender.isEmpty || _isUploadingAudio) return;
    final msgId = DateTime.now().millisecondsSinceEpoch;
    final audioName = '${sender}_${receiver}_$msgId.m4a';
    final cancelToken = CancelToken();
    _audioUploadCancelToken = cancelToken;
    setState(() => _isUploadingAudio = true);
    try {
      await HttpUtil().uploadAudioFile(
        audioName,
        recording.path,
        userName: sender,
        privacy: _privacy.enabled,
        cancelToken: cancelToken,
      );
      final payload = VoiceMessagePayload(
        audioName: audioName,
        durationMs: recording.durationMs,
        ownerId: sender,
      ).encode();
      if (!_privacy.enabled) {
        await cacheUploadedVoice(
          recording.path,
          GlobalUtil().getAudioURL(sender, audioName),
        );
      }
      final conversationId = _generateConversationId();
      final message = Message(
        msgId: msgId,
        content: payload,
        isMe: true,
        time: _getTime(),
        isRead: false,
        conversationId: conversationId,
        messageType: MessageType.audio,
        status: MessageStatus.sending,
        senderId: sender,
        isPrivacy: _privacy.enabled,
        privacyReadDelaySeconds: _privacy.settings.readDestroySeconds,
        privacyUnreadDelaySeconds: _privacy.settings.unreadDestroySeconds,
      );
      GlobalUtil().addMessage(receiver, message);
      final queued = _sendWebSocketMessage(
        msgId: msgId,
        content: payload,
        receiver: receiver,
        conversationId: conversationId,
        messageType: MessageType.audio,
      );
      if (!queued) message.status = MessageStatus.failed;
      if (mounted) {
        setState(() {});
        _scrollToBottom();
      }
    } catch (error) {
      if (error is! DioException || !CancelToken.isCancel(error)) {
        _showVoiceError('语音发送失败，请稍后重试');
      }
    } finally {
      _audioUploadCancelToken = null;
      final file = File(recording.path);
      if (await file.exists()) await file.delete();
      if (mounted) setState(() => _isUploadingAudio = false);
    }
  }

  void _handleSubmitted(String text) {
    if (text.trim().isEmpty || !_canSendInCurrentMode()) return;
    final quote = _pendingQuote;
    _textController.clear();

    // 获取当前时间和消息ID
    String time = _getTime();
    int msgId = DateTime.now().millisecondsSinceEpoch;
    String conversationId = _generateConversationId();
    String receiver = friendInfo?.userName ?? '';

    if (receiver.isEmpty) {
      debugPrint('ERROR: 无法发送消息，接收者userName为空');
      return;
    }

    final globalUtil = GlobalUtil();

    setState(() {
      _isComposing = false;
      _pendingQuote = null;
    });

    // 创建消息对象，状态为发送中
    Message newMessage = Message(
      msgId: msgId,
      content: text,
      isMe: true,
      time: time,
      isRead: false,
      conversationId: conversationId,
      messageType: MessageType.text,
      status: MessageStatus.sending,
      senderId: globalUtil.userName,
      quote: quote,
      isPrivacy: _privacy.enabled,
      privacyReadDelaySeconds: _privacy.settings.readDestroySeconds,
      privacyUnreadDelaySeconds: _privacy.settings.unreadDestroySeconds,
    );

    // 添加消息到全局聊天记录
    globalUtil.addMessage(receiver, newMessage);

    // 更新UI并滚动到底部
    setState(() {});
    _scrollToBottom();

    // 使用WebSocket发送消息
    if (_wsManager.isConnected) {
      // 构建并发送WebSocket消息
      final queued = _sendWebSocketMessage(
        msgId: msgId,
        content: text,
        receiver: receiver,
        conversationId: conversationId,
        messageType: MessageType.text,
        extendInfo: quote?.encodeExtendInfo(),
      );

      if (!queued) newMessage.status = MessageStatus.failed;

      setState(() {});
    } else {
      debugPrint('WebSocket未连接,消息发送失败');
      newMessage.status = MessageStatus.failed;
      setState(() {});
    }
  }

  // 发送WebSocket消息的通用方法
  bool _sendWebSocketMessage({
    required int msgId,
    required String content,
    required String receiver,
    required String conversationId,
    required MessageType messageType,
    String? extendInfo,
  }) {
    if (_privacy.enabled && friendInfo?.isOnline != true) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('隐私模式下无法向离线用户发送消息'),
            duration: Duration(seconds: 2),
          ),
        );
      }
      return false;
    }
    // 根据消息类型设置msgType
    final msgType = switch (messageType) {
      MessageType.image => 2,
      MessageType.audio => 3,
      MessageType.video => 4,
      MessageType.file => 5,
      _ => 1,
    };

    // 构建消息数据
    Map<String, dynamic> messageData = {
      'type': 'chat',
      'msgType': msgType, // 1文本 2图片
      'msgId': msgId,
      'msgContent': content,
      'sendUserId': GlobalUtil().userName,
      'receiveId': receiver,
      'sendTime': GlobalUtil.getCurrentTimestamp(),
      'readTime': 0,
      'sessionId': conversationId,
      "receiveType": 1,
      'extendInfo': extendInfo ?? '{}',
      'msgStatus': 1, //1 发送成功  3 已读
      if (_privacy.enabled) ...{
        'privacyMode': true,
        'privacyReadDelaySeconds': _privacy.settings.readDestroySeconds,
        'privacyUnreadDelaySeconds': _privacy.settings.unreadDestroySeconds,
      },
    };

    // 发送WebSocket消息
    return _wsManager.send(messageData);
  }

  String _getTime() {
    return GlobalUtil.formatChatTimestamp(
      DateTime.now().millisecondsSinceEpoch,
    );
  }

  // 将时间戳转换为聊天消息时间格式。
  String _formatTimestamp(int timestamp) {
    return GlobalUtil.formatChatTimestamp(timestamp);
  }

  // 生成会话ID，规则：较大的手机号放在前面，用下划线分隔
  String _generateConversationId() {
    final globalUtil = GlobalUtil();
    String myUserName = globalUtil.userName ?? '';
    String otherUserName = friendInfo?.userName ?? '';
    return GlobalUtil.generateSessionId(myUserName, otherUserName);
  }

  @override
  void dispose() {
    GlobalUtil().privacyUnlocked.removeListener(_onUnlocked);
    WidgetsBinding.instance.removeObserver(this);
    appRouteObserver.unsubscribe(this);
    CallCoordinator.instance.recordRevision.removeListener(_refreshMessages);
    GlobalUtil().privacyMessagesRevision.removeListener(_refreshMessages);
    GlobalUtil().friendshipRevision.removeListener(_handleFriendshipChanged);
    _videoUploadCancelToken?.cancel('聊天页面已关闭');
    _audioUploadCancelToken?.cancel('聊天页面已关闭');
    _fileUploadCancelToken?.cancel('聊天页面已关闭');
    _distanceTimer?.cancel();
    _messageSubscription?.cancel();
    _statusSubscription?.cancel();
    _lanCleared?.cancel();
    _historySubscription?.cancel();
    _textFieldFocusNode.removeListener(_handleComposerFocusChanged);
    _textController.dispose();
    _textFieldFocusNode.dispose();
    _scrollController.dispose();

    // 离开聊天页面时，更新全局聊天状态
    _deactivateCurrentConversation();

    super.dispose();
  }
}

class MessageBubble extends StatelessWidget {
  final Message message;
  final FriendInfoModel? friendInfo;
  final String? currentUserAvatar;
  final VoidCallback? onProfileUpdated;
  final String? localVideoPath;
  final double? videoUploadProgress;
  final bool videoUploadFailed;
  final double? fileUploadProgress;
  final bool fileUploadFailed;
  final VoidCallback onDelete;
  final VoidCallback onQuote;
  final globalUtil = GlobalUtil();
  final dio = Dio();
  // 头像 URL 缓存，用于避免重复加载
  static Map<String, String> _avatarCache = {};
  MessageBubble({
    required this.message,
    required this.friendInfo,
    required this.currentUserAvatar,
    this.onProfileUpdated,
    this.localVideoPath,
    this.videoUploadProgress,
    this.videoUploadFailed = false,
    this.fileUploadProgress,
    this.fileUploadFailed = false,
    required this.onDelete,
    required this.onQuote,
  });

  void _startVideoCall() {
    final record = message.videoCallRecord;
    if (record == null) return;
    final friendId = friendInfo?.userName?.trim() ?? '';
    final peerId = friendId.isNotEmpty
        ? friendId
        : message.isMe
        ? record.peerId
        : record.callerId;
    if (peerId.isEmpty) return;
    final remarks = friendInfo?.remarks?.trim() ?? '';
    final nickname = friendInfo?.nickName?.trim() ?? '';
    unawaited(
      CallCoordinator.instance.startPrivateCall(
        peerId: peerId,
        peerName: remarks.isNotEmpty
            ? remarks
            : nickname.isNotEmpty
            ? nickname
            : peerId,
      ),
    );
  }

  Future<void> _showMessageActions(BuildContext context) async {
    final actions = <MessageActionItem>[
      if (message.messageType == MessageType.text)
        const MessageActionItem(
          type: MessageActionType.copy,
          label: '复制',
          icon: Icons.copy_rounded,
        ),
      if ((message.messageType == MessageType.image &&
              message.status != MessageStatus.sending &&
              message.status != MessageStatus.failed) ||
          message.messageType == MessageType.video ||
          (message.messageType == MessageType.file &&
              !message.isPrivacy &&
              !fileUploadFailed &&
              (fileUploadProgress == null || fileUploadProgress! >= 1)))
        MessageActionItem(
          type: MessageActionType.save,
          label: message.messageType == MessageType.file ? '保存文件' : '保存到本地',
          icon: Icons.download_rounded,
        ),
      const MessageActionItem(
        type: MessageActionType.delete,
        label: '删除',
        icon: Icons.delete_outline_rounded,
      ),
      const MessageActionItem(
        type: MessageActionType.quote,
        label: '引用',
        icon: Icons.format_quote_rounded,
      ),
    ];
    final action = await showMessageActionMenu(
      context: context,
      actions: actions,
    );
    if (!context.mounted || action == null) return;
    switch (action) {
      case MessageActionType.copy:
        await Clipboard.setData(ClipboardData(text: pointPreview(message.content)));
      case MessageActionType.save:
        await _saveMedia(context);
      case MessageActionType.delete:
        onDelete();
      case MessageActionType.quote:
        onQuote();
      case MessageActionType.speaker:
      case MessageActionType.transcription:
        break;
    }
  }

  Future<void> _saveMedia(BuildContext context) async {
    try {
      if (message.messageType == MessageType.file) {
        final payload = ChatFilePayload.parse(message.content);
        final owner = payload.ownerId.isNotEmpty
            ? payload.ownerId
            : message.senderId ?? globalUtil.userName ?? '';
        await saveChatFileWithFeedback(
          context,
          payload: payload,
          source: globalUtil.getFileURL(owner, payload.storedName),
        );
        return;
      }
      const saver = ChatMediaSaver();
      if (message.messageType == MessageType.image) {
        await saver.saveImage(
          source: ChatImageSend.of(message)?.path ?? _resolveImageUrl(),
          fileName: message.content,
        );
      } else if (message.messageType == MessageType.video) {
        await saver.saveVideo(
          source: _resolveVideoUrl(),
          fileName: message.content,
          localPath: localVideoPath,
        );
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('已保存到系统相册'),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('保存失败，请检查相册权限'),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }

  // 旧版图片菜单，保留用于兼容历史页面结构。
  // ignore: unused_element
  void _showImageActions(BuildContext context) {
    showAppMenu<void>(
      context: context,
      title: '图片操作',
      items: (sheet) => [
        ListTile(
          leading: const Icon(Icons.download_outlined),
          title: const Text('保存'),
          onTap: () {
            Navigator.pop(sheet);
            _saveImageToGallery(context);
          },
        ),
        ListTile(
          leading: const Icon(Icons.delete_outline, color: Colors.red),
          title: const Text('删除', style: TextStyle(color: Colors.red)),
          onTap: () {
            Navigator.pop(sheet);
            _deleteImageMessage(context);
          },
        ),
      ],
    );
  }

  // 删除图片消息
  void _deleteImageMessage(BuildContext context) {
    // 从全局聊天记录中删除消息
    String receiver = message.isMe
        ? friendInfo?.userName ?? ""
        : globalUtil.userName ?? "";
    globalUtil.deleteMessage(receiver, message.msgId);
  }

  // 显示文本上下文菜单
  // ignore: unused_element
  void _showTextContextMenu(BuildContext context) async {
    final result = await showMessageActionMenu(
      context: context,
      actions: const [
        MessageActionItem(
          type: MessageActionType.copy,
          label: '复制',
          icon: Icons.copy,
        ),
        MessageActionItem(
          type: MessageActionType.delete,
          label: '删除',
          icon: Icons.delete_outline,
        ),
      ],
    );
    // 处理菜单选择
    if (result == MessageActionType.copy) {
      // 复制文本到剪贴板
      Clipboard.setData(ClipboardData(text: pointPreview(message.content)));
    } else if (result == MessageActionType.delete) {
      // 删除消息
      String receiver = message.isMe
          ? friendInfo?.userName ?? ""
          : globalUtil.userName ?? "";
      globalUtil.deleteMessage(receiver, message.msgId);
    }
  }

  // 显示SnackBar提示的辅助方法
  void _showSnackBar(BuildContext context, bool isSuccess) {
    if (kDebugMode) {
      debugPrint('执行_showSnackBar方法');
      debugPrint('SnackBar Context mounted状态: ${context.mounted}');
    }
    if (context.mounted) {
      try {
        final snackBar = SnackBar(
          content: Text(isSuccess ? '图片保存成功' : '图片保存失败'),
          duration: Duration(seconds: 2),
          action: SnackBarAction(
            label: '关闭',
            onPressed: () {
              if (kDebugMode) {
                debugPrint('SnackBar关闭按钮点击');
              }
              ScaffoldMessenger.of(context).hideCurrentSnackBar();
            },
          ),
        );
        if (kDebugMode) {
          debugPrint('创建SnackBar成功');
        }
        ScaffoldMessenger.of(context).showSnackBar(snackBar);
        if (kDebugMode) {
          debugPrint('SnackBar显示成功');
        }
      } catch (e) {
        if (kDebugMode) {
          debugPrint('显示SnackBar失败: $e');
        }
      }
    }
  }

  // 保存图片到相册
  Future<void> _saveImageToGallery(BuildContext context) async {
    try {
      // 获取图片URL
      String imageURL;
      if (message.isMe) {
        imageURL = globalUtil.getImageURL(
          globalUtil.userName ?? "",
          message.content,
        );
      } else {
        imageURL = globalUtil.getImageURL(
          friendInfo?.userName ?? "",
          message.content,
        );
      }

      // 下载图片
      final response = await dio.get(
        imageURL,
        options: Options(
          responseType: ResponseType.bytes,
          headers: AppConfig.mediaHeaders(imageURL),
          followRedirects: false,
        ),
      );
      final Uint8List imageBytes = response.data;

      if (kDebugMode) {
        debugPrint('已下载图片大小: ${imageBytes.lengthInBytes} bytes');
      }

      // 暂时禁用图片保存功能
      // final result = await ImageGallerySaver.saveImage(
      //   Uint8List.fromList(imageBytes),
      //   quality: 100,
      //   name: message.content,
      // );

      // 调试输出结果
      if (kDebugMode) {
        debugPrint('=== 图片保存调试信息 ===');
        debugPrint('图片保存功能已暂时禁用');
      }

      // 暂时总是返回保存成功
      bool saveSuccess = true;
      try {
        // 暂时禁用保存结果判断
        // if (result is Map) {
        //   // 处理Map类型结果
        //   if (result.containsKey('isSuccess')) {
        //     saveSuccess =
        //         result['isSuccess'] == true || result['isSuccess'] == 'true';
        //   } else if (result.containsKey('success')) {
        //     saveSuccess =
        //         result['success'] == true || result['success'] == 'true';
        //   } else if (result.containsKey('result')) {
        //     saveSuccess = result['result'] != null && result['result'] != false;
        //   } else if (result.containsKey('status')) {
        //     saveSuccess =
        //         result['status'] == 1 ||
        //         result['status'] == '1' ||
        //         result['status'] == 'success';
        //   }
        // } else if (result != null) {
        //   // 处理非Map类型结果
        //   saveSuccess = true;
        // }
        if (kDebugMode) {
          debugPrint('保存成功判断结果: $saveSuccess');
        }
      } catch (e) {
        if (kDebugMode) {
          debugPrint('判断保存结果时出错: $e');
        }
        // 出错时默认认为保存成功，因为用户反馈实际已保存
        saveSuccess = true;
      }

      // 显示保存结果 - 确保在任何情况下都能显示
      if (kDebugMode) {
        debugPrint('准备显示保存结果提示');
        debugPrint('Context mounted状态: ${context.mounted}');
        debugPrint('要显示的提示类型: ${saveSuccess ? '成功' : '失败'}');
      }

      // 确保在UI线程执行
      if (context.mounted) {
        // 尝试多种方式显示提示
        try {
          // 方式1: 直接显示AppDialog
          if (kDebugMode) {
            debugPrint('尝试方式1: 直接显示AppDialog');
          }
          showAppDialog(
                context: context,
                barrierDismissible: true,
                builder: (BuildContext dialogContext) {
                  if (kDebugMode) {
                    debugPrint('AppDialog builder执行');
                  }
                  return AppDialog(
                    title: Text(saveSuccess ? '保存成功' : '保存失败'),
                    content: Text(saveSuccess ? '图片已成功保存到相册' : '图片保存到相册失败'),
                    actions: [
                      AppModalAction(
                        onPressed: () {
                          if (kDebugMode) {
                            debugPrint('AppDialog确定按钮点击');
                          }
                          Navigator.of(dialogContext).pop();
                        },
                        child: Text('确定'),
                      ),
                    ],
                  );
                },
              )
              .then((_) {
                if (kDebugMode) {
                  debugPrint('AppDialog显示完成');
                }
              })
              .catchError((error) {
                if (kDebugMode) {
                  debugPrint('AppDialog显示失败: $error');
                }
                // 方式2: 如果AppDialog失败，使用ScaffoldMessenger
                if (context.mounted) {
                  _showSnackBar(context, saveSuccess);
                }
              });
        } catch (e) {
          if (kDebugMode) {
            debugPrint('方式1执行出错: $e');
          }
          // 方式2: 如果AppDialog失败，使用ScaffoldMessenger
          if (context.mounted) {
            _showSnackBar(context, saveSuccess);
          }
        }
      } else {
        if (kDebugMode) {
          debugPrint('Context已销毁，无法显示任何提示');
        }
      }
    } catch (e) {
      // 仅在开发环境下打印错误
      if (kDebugMode) {
        debugPrint('保存图片失败: $e');
      }
      // 使用BuildContext前检查它是否仍然可用
      if (context.mounted) {
        showAppDialog(
          context: context,
          builder: (context) => AppDialog(
            title: Text('保存失败'),
            content: Text('图片保存到相册失败'),
            actions: [
              AppModalAction(
                onPressed: () => Navigator.of(context).pop(),
                child: Text('确定'),
              ),
            ],
          ),
        );
      }
    }
  }

  // 构建对方头像
  Widget _buildOtherAvatar(BuildContext context) {
    String userName = friendInfo?.userName ?? "";
    String avatarName = friendInfo?.avatar ?? "head.jpg";
    String newAvatarUrl = globalUtil.getImageURL(userName, avatarName);

    // 检查缓存中是否已有该用户的头像，并且 URL 是否相同
    String avatarUrl;
    if (_avatarCache.containsKey(userName)) {
      String cachedUrl = _avatarCache[userName]!;
      if (cachedUrl == newAvatarUrl) {
        // URL 相同，使用缓存的头像 URL
        avatarUrl = cachedUrl;
      } else {
        // URL 不同，使用新的头像 URL 并更新缓存
        avatarUrl = newAvatarUrl;
        _avatarCache[userName] = newAvatarUrl;
      }
    } else {
      // 缓存中没有，使用新的头像 URL 并加入缓存
      avatarUrl = newAvatarUrl;
      _avatarCache[userName] = newAvatarUrl;
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: userName.isEmpty
          ? null
          : () => openUserProfile(
              context,
              userName: userName,
              fallbackNickname: friendInfo?.nickName,
              fallbackAvatarName: avatarName,
              onProfileUpdated: onProfileUpdated,
            ),
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: UserAvatar(imageUrl: avatarUrl, radius: 20),
      ),
    );
  }

  // 构建自己的头像
  Widget _buildSelfAvatar() {
    String userName = globalUtil.userInfoModel.userName ?? "";
    String avatarName = currentUserAvatar ?? "head.jpg";
    String newAvatarUrl = globalUtil.getImageURL(userName, avatarName);

    // 检查缓存中是否已有该用户的头像，并且 URL 是否相同
    String avatarUrl;
    if (_avatarCache.containsKey(userName)) {
      String cachedUrl = _avatarCache[userName]!;
      if (cachedUrl == newAvatarUrl) {
        // URL 相同，使用缓存的头像 URL
        avatarUrl = cachedUrl;
      } else {
        // URL 不同，使用新的头像 URL 并更新缓存
        avatarUrl = newAvatarUrl;
        _avatarCache[userName] = newAvatarUrl;
      }
    } else {
      // 缓存中没有，使用新的头像 URL 并加入缓存
      avatarUrl = newAvatarUrl;
      _avatarCache[userName] = newAvatarUrl;
    }

    return UserAvatar(imageUrl: avatarUrl, radius: 20);
  }

  // 构建图片消息
  String _resolveImageUrl() {
    final url = AppMediaUrl.resolveMessageImage(
      content: message.content,
      senderId: message.isMe ? globalUtil.userName : friendInfo?.userName,
      currentUserId: globalUtil.userName ?? '',
      isMine: message.isMe,
      buildServerUrl: globalUtil.getImageURL,
    );
    return privacyAwareMediaUrl(url, privacy: message.isPrivacy);
  }

  String _resolveVideoUrl() {
    final fallbackOwner = message.isMe
        ? (globalUtil.userName ?? '')
        : (message.senderId ?? friendInfo?.userName ?? '');
    final owner = videoOwnerFromName(
      message.content,
      fallbackOwner: fallbackOwner,
    );
    return privacyAwareMediaUrl(
      globalUtil.getVideoURL(owner, message.content),
      privacy: message.isPrivacy,
    );
  }

  String _resolveVideoCoverUrl() {
    final fallbackOwner = message.isMe
        ? (globalUtil.userName ?? '')
        : (message.senderId ?? friendInfo?.userName ?? '');
    final owner = videoOwnerFromName(
      message.content,
      fallbackOwner: fallbackOwner,
    );
    return privacyAwareMediaUrl(
      globalUtil.getImageURL(owner, videoCoverName(message.content)),
      privacy: message.isPrivacy,
    );
  }

  String _resolveAudioUrl() {
    final payload = VoiceMessagePayload.parse(message.content);
    final owner =
        payload.ownerId ??
        (message.isMe
            ? (globalUtil.userName ?? '')
            : (message.senderId ?? friendInfo?.userName ?? ''));
    return privacyAwareMediaUrl(
      globalUtil.getAudioURL(owner, payload.audioName),
      privacy: message.isPrivacy,
    );
  }

  @override
  Widget build(BuildContext context) {
    final pointsCard = PointMessageCard.parse(message, group: false);
    final invite = GameInvite.parse(message.content);
    final normalBubbleColor = message.isMe
        ? AppColors.primary
        : context.appSurface;
    final bubbleColor = message.isPrivacy
        ? Color.alphaBlend(
            Colors.black.withValues(alpha: message.isMe ? .28 : .14),
            normalBubbleColor,
          )
        : normalBubbleColor;
    final textColor = message.isMe ? Colors.white : context.appTextPrimary;
    final borderRadius = BorderRadius.only(
      topLeft: const Radius.circular(16),
      topRight: const Radius.circular(16),
      bottomLeft: Radius.circular(message.isMe ? 16 : 5),
      bottomRight: Radius.circular(message.isMe ? 5 : 16),
    );

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisAlignment: message.isMe
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        children: [
          // 对方消息：头像在左
          if (!message.isMe) _buildOtherAvatar(context),

          // 对方消息：头像和消息之间的间距
          if (!message.isMe) SizedBox(width: 8),

          // 消息内容区域
          Flexible(
            child: Column(
              crossAxisAlignment: message.isMe
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: [
                // 消息气泡
                GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: message.videoCallRecord == null
                      ? null
                      : _startVideoCall,
                  onLongPressStart:
                      message.messageType == MessageType.audio ||
                          message.messageType == MessageType.text
                      ? null
                      : (_) => _showMessageActions(context),
                  child: message.videoCallRecord != null
                      ? Container(
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.of(context).size.width * 0.68,
                          ),
                          margin: const EdgeInsets.symmetric(vertical: 2),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 11,
                          ),
                          decoration: BoxDecoration(
                            color: bubbleColor,
                            borderRadius: borderRadius,
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x10000000),
                                blurRadius: 5,
                                offset: Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  message.videoCallRecord!.displayText(
                                    isMe: message.isMe,
                                  ),
                                  style: TextStyle(
                                    color: textColor,
                                    fontSize: 15.5,
                                    height: 1.25,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 9),
                              Icon(
                                Icons.videocam_outlined,
                                size: 23,
                                color: textColor,
                              ),
                            ],
                          ),
                        )
                      : message.messageType == MessageType.video
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: AppVideoPreview(
                            source: localVideoPath ?? _resolveVideoUrl(),
                            isLocal: localVideoPath != null,
                            coverSource: localVideoPath == null
                                ? _resolveVideoCoverUrl()
                                : null,
                            autoCacheRemote: !message.isPrivacy,
                            allowSave: !message.isPrivacy,
                            uploadProgress: videoUploadProgress,
                            uploadFailed: videoUploadFailed,
                          ),
                        )
                      : message.messageType == MessageType.audio
                      ? AppVoiceMessage(
                          source: _resolveAudioUrl(),
                          payload: VoiceMessagePayload.parse(message.content),
                          isMe: message.isMe,
                          cacheEnabled: !message.isPrivacy,
                          onDelete: onDelete,
                          onQuote: onQuote,
                        )
                      : message.messageType == MessageType.file
                      ? ChatFileMessage(
                          privateMessageId: message.isPrivacy
                              ? message.msgId
                              : null,
                          fallbackOwner:
                              message.senderId ?? globalUtil.userName ?? '',
                          payload: ChatFilePayload.parse(message.content),
                          uploadProgress: fileUploadProgress,
                          uploadFailed: fileUploadFailed,
                        )
                      : message.messageType == MessageType.image
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: ChatPhotoMessage(
                            message: message,
                            remoteUrl: _resolveImageUrl,
                            borderRadius: borderRadius,
                          ),
                        )
                      : pointsCard != null
                      ? pointsCard
                      : invite != null
                      ? GameInviteCard(invite, privateInvite: message.isPrivacy)
                      : message.quote != null
                      ? QuotedTextMessageBubble(
                          quote: message.quote!,
                          text: message.content,
                          bubbleColor: bubbleColor,
                          textColor: textColor,
                          borderRadius: borderRadius,
                        )
                      : Container(
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.of(context).size.width * 0.68,
                          ),
                          margin: const EdgeInsets.symmetric(vertical: 2),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 13,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: bubbleColor,
                            borderRadius: borderRadius,
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x10000000),
                                blurRadius: 5,
                                offset: Offset(0, 2),
                              ),
                            ],
                          ),
                          child: AppSelectableText(
                            message.content,
                            onDelete: onDelete,
                            onQuote: onQuote,
                            style: TextStyle(
                              color: textColor,
                              fontSize: 15.5,
                              height: 1.35,
                            ),
                          ),
                        ),
                ),

                if (message.isPrivacy) ...[
                  const SizedBox(height: 4),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.shield_moon_outlined,
                        size: 12,
                        color: context.appTextSecondary,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        '隐私消息 · 阅后销毁',
                        style: TextStyle(
                          color: context.appTextSecondary,
                          fontSize: 10.5,
                        ),
                      ),
                    ],
                  ),
                ],

                if (message.isMe) ...[
                  const SizedBox(height: 4),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (message.status == MessageStatus.failed)
                        const Icon(
                          Icons.error_outline_rounded,
                          size: 12,
                          color: AppColors.danger,
                        ),
                      if (message.status == MessageStatus.failed)
                        const SizedBox(width: 2),
                      Text(
                        message.status == MessageStatus.failed
                            ? '发送失败'
                            : (message.videoCallRecord != null ||
                                      message.messageType ==
                                          MessageType.image) &&
                                  message.status == MessageStatus.sending &&
                                  !message.isRead
                            ? '发送中'
                            : (message.isRead ? '已读' : '未读'),
                        style: TextStyle(
                          color: message.status == MessageStatus.failed
                              ? AppColors.danger
                              : context.appTextSecondary,
                          fontSize: 10.5,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),

          // 自己消息：消息和头像之间的间距
          if (message.isMe) SizedBox(width: 8),

          // 自己消息：头像在右
          if (message.isMe) _buildSelfAvatar(),
        ],
      ),
    );
  }
}

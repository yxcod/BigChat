import 'package:flutter_base/features/flash/flash.dart';
import 'package:flutter_base/features/circle/circle.dart';
import 'package:flutter_base/features/drive/drive.dart' show isDriveCard, DriveCard, saveChatToDrive;
import "package:flutter_base/features/plans/plans.dart";
import 'package:flutter_base/core/network/media_capacity.dart';
import 'package:flutter_base/features/star_shop/skin.dart';
import 'package:flutter_base/features/star_shop/themed_icons.dart';
import 'package:flutter_base/features/points/point_message.dart';
import 'package:flutter_base/features/points/point_gift.dart';
import '../../shared/widgets/app_modal.dart';
import '../../features/games/game_room.dart';
import '../../features/games/invite_card.dart';
import '../../features/chat_effects/data/effect_pack_manager.dart';
import '../../features/chat_effects/domain/chat_effect_sticker.dart';
import '../../features/chat_effects/presentation/chat_effect_bubble.dart';
import '../../features/chat_effects/presentation/chat_effect_overlay.dart';
import '../../features/chat_effects/presentation/chat_emoji_panel.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:dio/dio.dart';
import '../../utils/gloabl.dart';
import '../../model/groupMemberModel.dart';
import '../../model/groupInfoModel.dart';
import '../../utils/WebSocketManager.dart';
import '../../model/messageModel.dart';
import '../../features/calls/application/call_coordinator.dart';
import '../../utils/http.dart';
import '../../api/getGroupInfoAPI.dart';
import '../../shared/widgets/jade_glass_effects.dart';
import '../../shared/widgets/jade_glass_scaffold.dart';
import '../../shared/widgets/chat_more_actions_sheet.dart';
import '../../shared/widgets/chat_composer_panel.dart';
import '../../shared/widgets/chat_keyboard.dart';
import '../../shared/widgets/chat_media_picker.dart';
import '../../shared/widgets/chat_composer_toolbar.dart';
import '../../shared/widgets/chat_time_separator.dart';
import '../../api/getGroupMemberAPI.dart';
import '../../api/groupChatRecordAPI.dart';
import '../../utils/user_profile_navigator.dart';
import '../../features/chat/application/chat_attachment_upload.dart';
import '../../features/chat/domain/chat_message_mapper.dart';
import '../../shared/widgets/user_avatar.dart';
import '../../core/config/refresh_intervals.dart';
import '../../core/media/app_media_url.dart';
import '../../shared/utils/chat_scroll_util.dart';
import '../../shared/widgets/chat_background.dart';
import '../../features/groups/presentation/group_read_status_sheet.dart';
import '../../features/groups/presentation/group_route_registry.dart';
import '../../features/groups/data/group_data_cache.dart';
import '../../features/groups/application/group_membership_verifier.dart';
import '../../features/location/data/app_location_service.dart';
import '../../features/location/presentation/chat_location_draft.dart';
import '../../core/media/video_media.dart';
import '../../core/media/video_thumbnail_cache.dart';
import '../../core/media/chat_file.dart';
import '../../shared/widgets/app_video_player.dart';
import '../../shared/widgets/chat_file_message.dart';
import '../../shared/widgets/app_voice_message.dart';
import '../../shared/widgets/hold_to_record_field.dart';
import '../../shared/widgets/top_aligned_reversed_list.dart';
import '../../core/media/voice_message.dart';
import '../../core/media/voice_media.dart';
import '../../shared/widgets/message_action_menu.dart';
import '../../shared/widgets/quoted_message_view.dart';
import '../../shared/widgets/app_selectable_text.dart';
import '../../shared/widgets/chat_photo_message.dart';
import '../../core/media/chat_media_saver.dart';
import '../../shared/utils/chat_file_save_ui.dart';
import '../../app/theme/app_theme_context.dart';
import '../../features/privacy/application/privacy_settings_service.dart';
import '../../features/privacy/domain/privacy_message_policy.dart';
import '../../core/navigation/app_route_observer.dart';
import '../../features/chat/application/chat_image_send.dart';

class GroupChatDialogPage extends StatefulWidget {
  final int groupId;
  final String groupName;

  GroupChatDialogPage({
    Key? key,
    required this.groupId,
    required this.groupName,
  }) : super(key: key);

  @override
  _GroupChatDialogPageState createState() => _GroupChatDialogPageState();
}

class _GroupChatDialogPageState extends State<GroupChatDialogPage>
    with RouteAware, WidgetsBindingObserver {
  final int _openedAtMs = DateTime.now().millisecondsSinceEpoch;
  PrivacySettingsService get _privacy => PrivacySettingsService.instance;
  String get _conversationKey =>
      GlobalUtil.groupConversationKey(widget.groupId);
  WebSocketManager _wsManager = WebSocketManager();
  WebSocketMessageSubscription? _messageSubscription;
  StreamSubscription<String>? _historySubscription;
  WebSocketStatusSubscription? _statusSubscription;
  final FocusNode _textFieldFocusNode = FocusNode();
  final _scrollController = ScrollController();
  bool _refreshingHistory = false;
  bool _isUploadingImage = false;
  bool _isUploadingVideo = false;
  double _videoUploadProgress = 0;
  CancelToken? _videoUploadCancelToken;
  final Map<int, String> _localVideoPaths = {};
  final Map<int, double> _videoMessageProgress = {};
  final Map<int, TransferSpeedMeter> _videoMessageSpeed = {};
  final Set<int> _failedVideoMessageIds = {};
  bool _isUploadingFile = false;
  double _fileUploadProgress = 0;
  CancelToken? _fileUploadCancelToken;
  final Map<int, double> _fileMessageProgress = {};
  final Map<int, TransferSpeedMeter> _fileMessageSpeed = {};
  final Set<int> _failedFileMessageIds = {};
  CancelToken? _audioUploadCancelToken;
  bool _isUploadingAudio = false;
  bool _isResolvingLocation = false;
  bool _isMoreActionsVisible = false;
  bool _isEmojiPanelVisible = false;
  final ChatEffectOverlayController _effectController =
      ChatEffectOverlayController();
  MessageQuote? _pendingQuote;
  final Map<String, MessageMention> _pendingMentions = {};
  int get _recipientCount {
    final count = _currentMemberCount ?? 0;
    return count > 0 ? count - 1 : 0;
  }

  int _lastReadThrough = 0;
  final Set<int> _sentReadAckMessageIds = {};
  late Timer _groupInfoTimer; // 定时器，用于定期获取群信息
  late Timer _groupMembersTimer; // 定时器，用于定期检查群成员列表
  String _currentGroupName = ''; // 当前显示的群名称
  int? _currentMemberCount; // 当前群成员人数，未加载完成前不显示
  bool _isCurrentUserMuted = false;
  bool _isHandlingHistoryDeletion = false;
  PageRoute<dynamic>? _observedRoute;
  bool _routeDependenciesReady = false;

  bool get _isConversationActuallyVisible =>
      mounted &&
      _routeDependenciesReady &&
      ModalRoute.of(context)?.isCurrent == true &&
      GlobalUtil().isConversationVisible(_conversationKey);

  void _onUnlocked() {
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    _activateCurrentConversation();
    unawaited(_loadGroupChatRecords());
  }

  void _activateCurrentConversation() {
    if (!mounted ||
        !_routeDependenciesReady ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    GlobalUtil().activateConversation(_conversationKey);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_isConversationActuallyVisible) return;
      GlobalUtil().clearUnreadMessages(_conversationKey);
      _sendReadAcksForLoadedMessages();
    });
  }

  void _deactivateCurrentConversation() {
    GlobalUtil().deactivateConversation(_conversationKey);
  }

  @override
  void didPush() => _activateCurrentConversation();

  @override
  void didPopNext() => _activateCurrentConversation();

  @override
  void didPushNext() => _deactivateCurrentConversation();

  @override
  void didPop() => _deactivateCurrentConversation();

  @override
  void initState() {
    super.initState();
    GlobalUtil().privacyUnlocked.addListener(_onUnlocked);
    WidgetsBinding.instance.addObserver(this);
    GlobalUtil().privacyMessagesRevision.addListener(_refreshPrivacyMessages);
    _textFieldFocusNode.addListener(_handleComposerFocusChanged);
    GroupRouteRegistry.enter(widget.groupId);
    _historySubscription = GlobalUtil().historyChanges.listen((key) {
      if (mounted && key == _conversationKey) setState(() {});
    });
    final globalUtil = GlobalUtil();
    // isMe 属于当前账号的视图状态，不能直接信任上一个登录账号留下的缓存。
    unawaited(_normalizeCachedMessageOwnership());

    // 初始化群名称
    _currentGroupName = widget.groupName;
    final cachedMembers = globalUtil.getGroupMembers(widget.groupId);
    if (cachedMembers.isNotEmpty) {
      _currentMemberCount = cachedMembers.length;
    }

    // 初始化WebSocket连接
    _ensureWebSocketConnected();

    // WebSocket 暂未推送群资料变更，使用低频刷新作为兜底。
    _groupInfoTimer = RefreshIntervals.background(
      RefreshIntervals.groupFallback,
      (timer) => _fetchGroupInfo(),
    );

    // 先加载群成员，再加载带已读状态的群聊记录。
    _initializeGroupChatData();

    _groupMembersTimer = Timer.periodic(
      RefreshIntervals.groupFallback,
      (timer) => _checkGroupMembership(),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _activateCurrentConversation();
      if (_isConversationActuallyVisible) {
        unawaited(_loadGroupChatRecords());
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _routeDependenciesReady = true;
    final route = ModalRoute.of(context);
    if (route is PageRoute<dynamic> && !identical(route, _observedRoute)) {
      if (_observedRoute != null) appRouteObserver.unsubscribe(this);
      _observedRoute = route;
      appRouteObserver.subscribe(this, route);
    }
    _activateCurrentConversation();
  }

  void _refreshPrivacyMessages() {
    if (mounted) setState(() {});
  }

  void _handleComposerFocusChanged() {
    if (_textFieldFocusNode.hasFocus &&
        (_isMoreActionsVisible || _isEmojiPanelVisible) &&
        mounted) {
      setState(() {
        _isMoreActionsVisible = false;
        _isEmojiPanelVisible = false;
      });
    }
  }

  Future<void> _initializeGroupChatData() async {
    final restored = await GlobalUtil().hydrateChatRecords(_conversationKey);
    if (restored) {
      await _normalizeCachedMessageOwnership();
      if (mounted) {
        setState(() {});
      }
    }
    if (!mounted) return;
    await _checkGroupMembership();
    if (!mounted) {
      return;
    }
    await _loadGroupChatRecords();
  }

  int _parseInt(dynamic value, {int fallback = 0}) {
    if (value is int) {
      return value;
    }
    if (value is num) {
      return value.toInt();
    }
    return int.tryParse(value?.toString() ?? '') ?? fallback;
  }

  Future<void> _loadGroupChatRecords({bool older = false}) async {
    if (_refreshingHistory || _isHandlingHistoryDeletion) return;
    _refreshingHistory = true;
    try {
      final globalUtil = GlobalUtil();
      final currentUserId = globalUtil.userName ?? '';
      final pager = globalUtil.historyPager(_conversationKey);
      if (older && !pager.hasOlder) return;
      final previousRows = older
          ? const <Message>{}
          : globalUtil.getChatRecords(_conversationKey).toSet();
      final groupRecord = await getGroupChatRecord(
        widget.groupId,
        pager.limit(older: older),
        pager: pager,
        older: older,
      );
      if (_isHandlingHistoryDeletion ||
          currentUserId != globalUtil.userName ||
          !globalUtil.isCurrentHistory(_conversationKey, pager)) {
        return;
      }
      final messages = groupRecord.messages
          .map(
            (record) => ChatMessageMapper.fromGroupRecord(
              record,
              currentUserId: currentUserId,
              conversationId: widget.groupId.toString(),
            ),
          )
          .toList();

      // 仅首页的成功空响应表示群记录已被清空，翻到末页不能清空本地消息。
      if (messages.isNotEmpty) {
        await globalUtil.mergeChatRecords(_conversationKey, messages);
      } else if (!older) {
        final local = globalUtil.getChatRecords(_conversationKey);
        final retained = local
            .where(
              (m) =>
                  m.isPrivacy ||
                  m.status == MessageStatus.sending ||
                  m.status == MessageStatus.failed ||
                  !previousRows.contains(m),
            )
            .toList();
        if (retained.length != local.length) {
          await globalUtil.replaceChatRecords(_conversationKey, retained);
        }
      }
      if (!mounted ||
          _isHandlingHistoryDeletion ||
          currentUserId != globalUtil.userName) {
        return;
      }
      setState(() {});
      _sendReadAcksForLoadedMessages();
    } catch (e) {
      debugPrint('加载群聊记录及已读状态失败: ${e.runtimeType}');
    } finally {
      _refreshingHistory = false;
    }
  }

  Future<void> _normalizeCachedMessageOwnership() async {
    final globalUtil = GlobalUtil();
    final currentUserId = globalUtil.userName ?? '';
    if (currentUserId.isEmpty) return;
    final repaired = ChatMessageMapper.repairGroupCache(
      globalUtil.getChatRecords(_conversationKey),
      currentUserId,
    );
    if (repaired != null) {
      await globalUtil.replaceChatRecords(_conversationKey, repaired);
    }
  }

  void _sendReadAcksForLoadedMessages() {
    if (!_isConversationActuallyVisible) return;
    if (!_wsManager.isConnected) {
      return;
    }
    final globalUtil = GlobalUtil();
    final currentUserId = globalUtil.userName;
    if (currentUserId == null || currentUserId.isEmpty) {
      return;
    }

    final incomingMessages = globalUtil
        .getChatRecords(_conversationKey)
        .where((message) => !message.isMe && message.msgId > 0)
        .toList();
    if (incomingMessages.isEmpty) return;

    // 隐私消息不写入数据库，不能依赖普通群聊的批量已读水位。用户在
    // 会话列表收到消息后再进入群聊时，必须逐条通知服务端启动已读销毁计时。
    final privacyMessages = privacyMessagesAwaitingReadAck(
      incomingMessages,
      _sentReadAckMessageIds,
    );
    for (final message in privacyMessages) {
      _sentReadAckMessageIds.add(message.msgId);
      _sendReadAck(message.msgId, message.senderId ?? '');
    }

    final normalMessageIds = incomingMessages
        .where((message) => !message.isPrivacy)
        .map((message) => message.msgId);
    if (normalMessageIds.isEmpty) return;
    final readThroughMsgId = normalMessageIds.reduce(
      (current, next) => next > current ? next : current,
    );
    if (readThroughMsgId <= _lastReadThrough) return;
    final queued = _wsManager.send({
      'type': 'groupChatRead',
      'reader': currentUserId,
      'groupId': widget.groupId,
      'sessionId': widget.groupId,
      'readThroughMsgId': readThroughMsgId,
    });
    if (queued) _lastReadThrough = readThroughMsgId;
  }

  // 获取群信息
  Future<void> _fetchGroupInfo() async {
    try {
      final globalUtil = GlobalUtil();
      String? userName = globalUtil.userName;
      if (userName == null) {
        return;
      }

      // 调用API获取用户的所有群信息
      List<GroupInfoModel> groups = await getGroups(userName);

      // 找到当前群
      for (var group in groups) {
        if (group.groupId == widget.groupId) {
          // 检查群名称是否有变化
          if (group.groupName != _currentGroupName) {
            setState(() {
              _currentGroupName = group.groupName;
            });
          }
          break;
        }
      }
    } catch (e) {
      debugPrint('获取群信息失败: $e');
    }
  }

  // 加载更多聊天记录
  Future<void> _loadMoreChatRecords() async {
    await _loadGroupChatRecords(older: true);
  }

  Future<void> _pickImage({ImageSource source = ImageSource.gallery}) async {
    if (_isUploadingImage || _isUploadingVideo || _isUploadingFile) return;
    final owner = GlobalUtil().userName;
    try {
      final image = await ImagePicker().pickImage(
        source: source,
        imageQuality: 82,
        maxWidth: 1600,
        maxHeight: 1600,
      );
      if (!mounted || image == null || GlobalUtil().userName != owner) return;
      if (_isCurrentUserMuted) return;
      final receiver = widget.groupId;
      setState(() => _isUploadingImage = true);
      await ChatImageSend.send(
        path: image.path,
        peer: receiver.toString(),
        group: true,
        recipientCount: _recipientCount,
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
              uploadFailure(error, error is FormatException ? error.message : '图片发送失败，请检查网络或图片大小后重试'),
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
    if (_isUploadingVideo || _isUploadingImage) return;
    Message? pendingMessage;
    int? pendingMessageId;
    String? privacyCoverPath;
    try {
      final video = await ImagePicker().pickVideo(source: source);
      if (video == null) return;
      await validateVideoFile(video.path, privacy: _privacy.enabled);
      final global = GlobalUtil();
      final msgId = DateTime.now().millisecondsSinceEpoch;
      pendingMessageId = msgId;
      final videoName =
          '${global.userName}_${widget.groupId}_$msgId.${videoExtension(video.path)}';
      pendingMessage = Message(
        msgId: msgId,
        content: videoName,
        isMe: true,
        groupReadTimes: _privacy.enabled ? null : {},
        groupRecipientCount: _recipientCount,
        time: _getTime(),
        isRead: false,
        conversationId: widget.groupId.toString(),
        messageType: MessageType.video,
        status: MessageStatus.sending,
        senderId: global.userName,
        isPrivacy: _privacy.enabled,
        privacyReadDelaySeconds: _privacy.settings.readDestroySeconds,
        privacyUnreadDelaySeconds: _privacy.settings.unreadDestroySeconds,
      );
      global.addMessage(_conversationKey, pendingMessage);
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
      final cachedVideoPath = pendingMessage.isPrivacy
          ? video.path
          : await cacheUploadedVideo(
              video.path,
              videoUrl,
              suggestedFileName: videoName,
            );
      if (cachedVideoPath == null) throw Exception('无法将视频保存到本地缓存');
      final coverPath = await VideoThumbnailCache.resolve(cachedVideoPath);
      if (coverPath == null) throw Exception('无法生成视频封面');
      if (pendingMessage.isPrivacy) privacyCoverPath = coverPath;
      if (mounted) {
        setState(() => _localVideoPaths[msgId] = cachedVideoPath);
      }
      final cancelToken = CancelToken();
      _videoUploadCancelToken = cancelToken;
      await HttpUtil().uploadImageFile(
        videoCoverName(videoName),
        coverPath,
        queryParameters: pendingMessage.isPrivacy ? {'privacy': '1'} : null,
        cancelToken: cancelToken,
      );
      final videoSpeedMeter = TransferSpeedMeter();
      _videoMessageSpeed[msgId] = videoSpeedMeter;
      await HttpUtil().uploadVideoFile(
        videoName,
        cachedVideoPath,
        userName: pendingMessage.senderId,
        privacy: pendingMessage.isPrivacy,
        cancelToken: cancelToken,
        onSendProgress: (sent, total) {
          if (mounted && total > 0) {
            videoSpeedMeter.sample(sent);
            final progress = (sent / total).clamp(0.0, 1.0);
            setState(() {
              _videoUploadProgress = progress;
              _videoMessageProgress[msgId] = progress;
            });
          }
        },
      );
      if (mounted) {
        setState(() {
          _videoMessageProgress[msgId] = 1;
          _videoMessageSpeed.remove(msgId);
        });
      }
      final queued = _sendWebSocketMessage(
        msgId: msgId,
        content: videoName,
        receiver: widget.groupId,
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
            _videoMessageSpeed.remove(pendingMessageId);
            _failedVideoMessageIds.add(pendingMessageId!);
          });
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(uploadFailure(error, '视频发送失败：$error')),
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
      if (mounted)
        setState(() {
          _isUploadingVideo = false;
          _videoUploadProgress = 0;
        });
    }
  }

  Future<void> _pickFile() async {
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
      final sizeBytes = await validateChatFile(path, privacy: _privacy.enabled);
      final global = GlobalUtil();
      final owner = global.userName ?? '';
      if (owner.isEmpty) throw Exception('无法获取当前用户信息');
      final msgId = DateTime.now().millisecondsSinceEpoch;
      pendingMessageId = msgId;
      final storedName = chatFileStoredName(
        ownerId: owner,
        targetId: widget.groupId.toString(),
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
        groupReadTimes: _privacy.enabled ? null : {},
        groupRecipientCount: _recipientCount,
        time: _getTime(),
        isRead: false,
        conversationId: widget.groupId.toString(),
        messageType: MessageType.file,
        status: MessageStatus.sending,
        senderId: owner,
        isPrivacy: _privacy.enabled,
        privacyReadDelaySeconds: _privacy.settings.readDestroySeconds,
        privacyUnreadDelaySeconds: _privacy.settings.unreadDestroySeconds,
      );
      global.addMessage(_conversationKey, pendingMessage);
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
      final fileSpeedMeter = TransferSpeedMeter();
      _fileMessageSpeed[msgId] = fileSpeedMeter;
      await HttpUtil().uploadChatFile(
        storedName,
        path,
        userName: owner,
        privacy: pendingMessage.isPrivacy,
        cancelToken: cancelToken,
        onSendProgress: (sent, total) {
          if (!mounted || total <= 0) return;
          fileSpeedMeter.sample(sent);
          final progress = (sent / total).clamp(0.0, 1.0);
          setState(() {
            _fileUploadProgress = progress;
            _fileMessageProgress[msgId] = progress;
          });
        },
      );
      if (mounted) {
        setState(() {
          _fileMessageProgress[msgId] = 1;
          _fileMessageSpeed.remove(msgId);
        });
      }
      final queued = _sendWebSocketMessage(
        msgId: msgId,
        content: payload.encode(),
        receiver: widget.groupId,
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
            _fileMessageSpeed.remove(pendingMessageId);
            _failedFileMessageIds.add(pendingMessageId!);
          });
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(uploadFailure(error, '文件发送失败：$error')),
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

  // 处理WebSocket消息
  void _handleWebSocketMessage(dynamic message) {
    dynamic parsedMessage;
    try {
      parsedMessage = message is String ? json.decode(message) : message;
    } on FormatException {
      debugPrint('群聊事件格式错误');
      return;
    }
    if (parsedMessage is Map<String, dynamic>) {
      final messageType = parsedMessage['type'];
      switch (messageType) {
        case 'groupChat':
          debugPrint('处理群聊消息...');
          _handleChatMessage(parsedMessage);
          break;
        case 'groupChatCallback':
          debugPrint('处理群聊回调...');
          _handleChatCallback(parsedMessage);
          break;
        case 'groupChatReadCallback':
          _handleGroupReadCallback(parsedMessage);
          break;
        case 'groupChatHistoryDeleted':
          // 服务端删除事件由根层统一处理，确保位于群聊、群设置
          // 或其它群相关页面时都能弹出确认并安全返回主页。
          break;
        case 'groupMemberMuteUpdated':
          if (_parseInt(parsedMessage['groupId']) == widget.groupId) {
            unawaited(_checkGroupMembership());
          }
          break;
        case 'privacyMessageRead':
          // 隐私消息只走销毁流程，不保存群已读名单。
          break;
        case 'privacyMessageDestroy':
          final msgId = _parseInt(parsedMessage['msgId']);
          if (msgId > 0) GlobalUtil().destroyPrivacyMessage(msgId);
          if (mounted) setState(() {});
          break;
        case 'videoCallInvite':
          _handleVideoCallInvite(parsedMessage);
          break;
        case 'videoCallAccept':
          _handleVideoCallAccept(parsedMessage);
          break;
        case 'videoCallReject':
          _handleVideoCallReject(parsedMessage);
          break;
        case 'videoCallHangup':
          _handleVideoCallHangup(parsedMessage);
          break;
        default:
          debugPrint('未知消息类型: $messageType');
      }
    } else {
      debugPrint(
        '消息格式不正确，不是Map<String, dynamic>类型: ${parsedMessage.runtimeType}',
      );
    }
  }

  Future<void> _handleGroupHistoryDeleted(
    Map<String, dynamic> messageData,
  ) async {
    if (_parseInt(messageData['groupId']) != widget.groupId ||
        _isHandlingHistoryDeletion) {
      return;
    }
    _isHandlingHistoryDeletion = true;
    await GlobalUtil().deleteChatRecords(_conversationKey);
    _sentReadAckMessageIds.clear();
    if (!mounted) return;

    final notification =
        messageData['message']?.toString() ?? '群主或管理员已删除当前群聊的全部聊天记录';
    await showAppDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AppDialog(
        title: const Text('群聊通知'),
        content: Text(notification),
        actions: [
          AppModalAction(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    Navigator.of(context).pushNamedAndRemoveUntil('/mainWidget', (_) => false);
  }

  // 处理聊天消息
  void _handleChatMessage(Map<String, dynamic> messageData) {
    final globalUtil = GlobalUtil();

    String sender = messageData['sendUserId']?.toString() ?? '';
    String content = messageData['msgContent']?.toString() ?? '';
    int msgId = _parseInt(messageData['msgId']);
    final clientMsgId = _parseInt(messageData['clientMsgId']);
    int msgType = _parseInt(messageData['msgType'], fallback: 1);
    int receiveId = _parseInt(messageData['receiveId']);

    // 处理时间戳，支持多种格式
    var rawSendTime = messageData['sendTime'];
    int timestamp = 0;
    if (rawSendTime is int) {
      timestamp = rawSendTime;
    } else if (rawSendTime is String) {
      timestamp = int.tryParse(rawSendTime) ?? 0;
    }
    final normalizedTimestamp = timestamp <= 0
        ? DateTime.now().millisecondsSinceEpoch
        : timestamp < 1000000000000
        ? timestamp * 1000
        : timestamp;
    String sendTime = _formatTimestamp(normalizedTimestamp);

    // 检查消息是否属于当前群聊
    if (receiveId != widget.groupId) {
      return;
    }

    if (sender.isNotEmpty && content.isNotEmpty) {
      // 检查消息是否已存在
      List<Message> existingMessages = globalUtil.getChatRecords(
        _conversationKey,
      );
      bool messageExists = existingMessages.any((msg) => msg.msgId == msgId);

      if (!messageExists) {
        // 创建新消息
        final extensions = MessageExtensions.fromExtendInfo(
          messageData['extendInfo'],
        );
        Message newMessage = Message(
          msgId: msgId,
          content: content,
          isMe: sender == globalUtil.userName,
          time: sendTime,
          isRead: false,
          conversationId: widget.groupId.toString(),
          messageType: switch (msgType) {
            2 => MessageType.image,
            3 => MessageType.audio,
            4 => MessageType.video,
            5 => MessageType.file,
            6 => MessageType.system,
            _ => MessageType.text,
          },
          status: MessageStatus.sent,
          senderId: sender,
          timestamp: normalizedTimestamp,
          quote: extensions.quote,
          mentions: extensions.mentions,
          groupSystemEvent: extensions.groupSystemEvent,
          isPrivacy: messageData['privacyMode'] == true,
          privacyReadDelaySeconds: _parseInt(
            messageData['privacyReadDelaySeconds'],
            fallback: 10,
          ),
          privacyUnreadDelaySeconds: _parseInt(
            messageData['privacyUnreadDelaySeconds'],
            fallback: 180,
          ),
        );

        // 添加消息到全局聊天记录
        globalUtil.addMessage(_conversationKey, newMessage);

        if (mounted) setState(() {});

        // 发送已读确认（只发送给发送者，不发送给自己发的消息）
        if (sender != globalUtil.userName && _isConversationActuallyVisible) {
          _sentReadAckMessageIds.add(msgId);
          _sendReadAck(msgId, sender, clientMsgId: clientMsgId);
          final effectSticker = ChatEffectSticker.parse(newMessage.content);
          if (effectSticker != null) {
            _effectController.play(effectSticker);
          } else if (newMessage.content.trim().startsWith('[特效表情:')) {
            unawaited(
              EffectPackManager.instance
                  .ensureLookupIfUnknown(newMessage.content)
                  .then((_) {
                    if (!mounted) return;
                    final resolved = ChatEffectSticker.parse(newMessage.content);
                    if (resolved != null) {
                      setState(() {});
                      if (_isConversationActuallyVisible) {
                        _effectController.play(resolved);
                      }
                    }
                  }),
            );
          }
        }
      }
    }
  }

  void _handleGroupReadCallback(Map<String, dynamic> messageData) {
    if (_parseInt(messageData['groupId']) != widget.groupId) return;
    if (_parseInt(messageData['code']) != 100) {
      if (messageData['reader'] == GlobalUtil().userName) _lastReadThrough = 0;
      return;
    }
    final reader = messageData['reader']?.toString() ?? '';
    final readThroughMsgId = _parseInt(messageData['readThroughMsgId']);
    if (reader.isEmpty || readThroughMsgId <= 0) return;

    final currentUserId = GlobalUtil().userName;
    if (reader == currentUserId) {
      GlobalUtil().clearUnreadMessages(_conversationKey);
    }
    if (mounted) setState(() {});
  }

  // 处理聊天确认回调
  void _handleChatCallback(Map<String, dynamic> messageData) {
    final globalUtil = GlobalUtil();
    int msgId = _parseInt(messageData['msgId']);
    String sessionId = messageData['sessionId']?.toString() ?? '';
    if (sessionId != widget.groupId.toString()) {
      return;
    }
    if (messageData['status'] == 'read') {
      if (mounted) setState(() {});
      return;
    }
    final clientMsgId = _parseInt(messageData['clientMsgId']);
    if (clientMsgId > 0) {
      globalUtil.reconcileOutgoingMessageId(clientMsgId, msgId);
      final localVideoPath = _localVideoPaths.remove(clientMsgId);
      if (localVideoPath != null) _localVideoPaths[msgId] = localVideoPath;
      final progress = _videoMessageProgress.remove(clientMsgId);
      if (progress != null) _videoMessageProgress[msgId] = progress;
      if (_failedVideoMessageIds.remove(clientMsgId)) {
        _failedVideoMessageIds.add(msgId);
      }
      globalUtil.updateOutgoingMessageStatus(
        msgId,
        _parseInt(messageData['code']) == 100
            ? MessageStatus.sent
            : MessageStatus.failed,
      );
      if (_parseInt(messageData['code']) == 100) {
        _videoMessageProgress.remove(msgId);
      } else {
        _videoMessageProgress.remove(msgId);
        if (_localVideoPaths.containsKey(msgId)) {
          _failedVideoMessageIds.add(msgId);
        }
      }
    }
    String status = messageData['status']?.toString() ?? '';
    // 更新消息状态
    List<Message> groupMessages = globalUtil.getChatRecords(_conversationKey);
    for (var message in groupMessages) {
      if (message.msgId == msgId) {
        if (status == 'success' && message.isMe) {
          message.status = MessageStatus.sent;
          _videoMessageProgress.remove(msgId);
        } else if (status == 'failed' && message.isMe) {
          message.status = MessageStatus.failed;
          _videoMessageProgress.remove(msgId);
          if (message.messageType == MessageType.video) {
            _failedVideoMessageIds.add(msgId);
          }
        }
        break;
      }
    }

    // 更新UI
    if (mounted) {
      setState(() {});
    }
  }

  // 处理视频通话邀请
  void _handleVideoCallInvite(Map<String, dynamic> messageData) {
    // 视频通话邀请处理逻辑
  }

  // 处理视频通话接受
  void _handleVideoCallAccept(Map<String, dynamic> messageData) {
    // 视频通话接受处理逻辑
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

  // 处理视频通话挂断
  void _handleVideoCallHangup(Map<String, dynamic> messageData) {
    // 视频通话挂断处理逻辑
  }

  // 发送已读确认
  void _sendReadAck(int msgId, String receiveId, {int clientMsgId = 0}) {
    final isPrivacy = GlobalUtil()
        .getChatRecords(_conversationKey)
        .any((message) => message.msgId == msgId && message.isPrivacy);
    if (_wsManager.isConnected) {
      final queued = _wsManager.send({
        'type': 'groupChatCallback',
        'msgId': msgId,
        'receiveId': receiveId,
        'sender': GlobalUtil().userName,
        'groupId': widget.groupId,
        'sessionId': widget.groupId,
        'status': 'read',
        if (clientMsgId > 0) 'clientMsgId': clientMsgId,
        if (isPrivacy) 'privacyMode': true,
      });
      if (!queued) {
        _sentReadAckMessageIds.remove(msgId);
      } else if (isPrivacy) {
        GlobalUtil().startLocalPrivacyRead(_conversationKey, msgId);
      }
    }
  }

  // 确保WebSocket已连接
  void _ensureWebSocketConnected() {
    _messageSubscription?.cancel();
    _messageSubscription = _wsManager.addMessageListener(
      _handleWebSocketMessage,
    );
    _statusSubscription?.cancel();
    _statusSubscription = _wsManager.addStatusListener((status) {
      debugPrint('WebSocket状态: $status');
      if (status == WebSocketStatus.connected) {
        _lastReadThrough = 0;
        _scheduleReadAcksForLoadedMessages();
        if (_isConversationActuallyVisible) {
          unawaited(_loadGroupChatRecords());
        }
      }
    });

    // 确保WebSocket连接已建立
    if (!_wsManager.isConnected) {
      _wsManager.connect(
        GlobalUtil().getChatWebSocketURL(GlobalUtil().userName ?? ''),
      );
    } else {
      debugPrint('WebSocket已连接，只更新监听器');
      // initState 阶段不能读取 ModalRoute；首帧完成后再判断页面是否真正可见。
      _scheduleReadAcksForLoadedMessages();
    }
  }

  void _scheduleReadAcksForLoadedMessages() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_routeDependenciesReady) return;
      _sendReadAcksForLoadedMessages();
    });
  }

  // 反向列表天然停在最新消息。只有用户主动发送时才改变阅读位置。
  void _scrollToBottom() {
    ChatScrollUtil.showLatest(_scrollController);
  }

  // 检查用户是否在群成员列表中
  Future<void> _checkGroupMembership() async {
    try {
      final globalUtil = GlobalUtil();
      final currentUserId = globalUtil.userName?.trim() ?? '';
      // Session restoration may still be in progress. Missing identity is not
      // evidence that the user has left the group.
      if (currentUserId.isEmpty) return;

      // 导入getGroupMemberAPI.dart中的getGroupMembers函数
      List<GroupMemberModel> members = await getGroupMembers(widget.groupId);

      final membership = await resolveGroupMembership(
        userId: currentUserId,
        groupId: widget.groupId,
        members: members,
      );

      // 服务端异常曾被错误转换为空数组。空数组不能覆盖已经加载成功的成员
      // 缓存与人数，否则标题会短暂或永久显示为 0 人。
      final activeMembers = members.where((m) => m.isQuit == 0).toList();
      if (activeMembers.isNotEmpty) {
        globalUtil.addGroupMembers(widget.groupId, activeMembers);
        final recipientCount = activeMembers.length > 1
            ? activeMembers.length - 1
            : 0;
        if (recipientCount > 0) {
          for (final msg in globalUtil.getChatRecords(_conversationKey)) {
            if (msg.isMe && !msg.isPrivacy && msg.groupRecipientCount <= 0) {
              msg.groupRecipientCount = recipientCount;
            }
          }
        }
        if (mounted) {
          setState(() => _currentMemberCount = activeMembers.length);
        }
      }

      final currentUserMuted = membership.currentMember?.isMuted ?? false;

      if (mounted && _isCurrentUserMuted != currentUserMuted) {
        setState(() {
          _isCurrentUserMuted = currentUserMuted;
          if (currentUserMuted) {
            _isMoreActionsVisible = false;
            _isEmojiPanelVisible = false;
            _pendingQuote = null;
            _textFieldFocusNode.unfocus();
          }
        });
      }

      if (membership.removalConfirmed) {
        debugPrint('未找到当前用户在群成员列表中');
        // 停止所有定时器，防止重复触发
        _groupInfoTimer.cancel();
        _groupMembersTimer.cancel();
        // 用户不在群成员列表中，说明已被移除出群聊
        if (mounted) {
          // 返回主界面，通过系统通知查看移群原因
          Navigator.of(context).pushNamedAndRemoveUntil(
            '/mainWidget',
            (route) => false, // 清除所有路由，使mainWidget成为根页面
          );
        }
      }
    } catch (e) {
      debugPrint('检查群成员列表失败: $e');
    }
  }

  @override
  void dispose() {
    GlobalUtil().privacyUnlocked.removeListener(_onUnlocked);
    _routeDependenciesReady = false;
    WidgetsBinding.instance.removeObserver(this);
    appRouteObserver.unsubscribe(this);
    GlobalUtil().privacyMessagesRevision.removeListener(
      _refreshPrivacyMessages,
    );
    _historySubscription?.cancel();
    GroupRouteRegistry.leave(widget.groupId);
    _videoUploadCancelToken?.cancel('群聊页面已关闭');
    _audioUploadCancelToken?.cancel('群聊页面已关闭');
    _fileUploadCancelToken?.cancel('群聊页面已关闭');
    _effectController.dispose();
    _textFieldFocusNode.removeListener(_handleComposerFocusChanged);
    _textController.dispose();
    _textFieldFocusNode.dispose();
    _scrollController.dispose();

    // 取消定时器
    _groupInfoTimer.cancel();
    _groupMembersTimer.cancel();

    // 移除本页面自己的消息订阅，不影响其他页面。
    _messageSubscription?.cancel();
    _statusSubscription?.cancel();
    debugPrint('群聊页面销毁，已移除WebSocket监听器');

    // 离开聊天页面时，更新全局聊天状态
    _deactivateCurrentConversation();

    super.dispose();
  }

  final TextEditingController _textController = TextEditingController();
  bool _isComposing = false;

  Future<void> _showMediaTypePicker(ImageSource source) async {
    if ((_isMoreActionsVisible || _isEmojiPanelVisible) && mounted) {
      setState(() {
        _isMoreActionsVisible = false;
        _isEmojiPanelVisible = false;
      });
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
    setState(() {
      _isEmojiPanelVisible = false;
      _isMoreActionsVisible = !_isMoreActionsVisible;
    });
  }

  void _toggleEmojiPanel() {
    if (_isEmojiPanelVisible) {
      setState(() => _isEmojiPanelVisible = false);
      _textFieldFocusNode.requestFocus();
    } else {
      dismissChatKeyboard(context, _textFieldFocusNode);
      setState(() {
        _isMoreActionsVisible = false;
        _isEmojiPanelVisible = true;
      });
    }
  }

  void _insertEmoji(String emoji) {
    final text = _textController.text;
    final selection = _textController.selection;
    final start = selection.isValid ? selection.start : text.length;
    final end = selection.isValid ? selection.end : text.length;
    final updated = text.replaceRange(start, end, emoji);
    _textController.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: start + emoji.length),
    );
    _handleComposerChanged(updated);
  }

  void _deleteLastEmojiOrChar() {
    final text = _textController.text;
    if (text.isEmpty) return;
    final selection = _textController.selection;
    if (selection.isValid && !selection.isCollapsed) {
      final updated = text.replaceRange(selection.start, selection.end, '');
      _textController.value = TextEditingValue(
        text: updated,
        selection: TextSelection.collapsed(offset: selection.start),
      );
      _handleComposerChanged(updated);
      return;
    }
    final cursor = selection.isValid ? selection.baseOffset : text.length;
    if (cursor <= 0) return;
    final before = text.substring(0, cursor);
    final after = text.substring(cursor);
    final shortened = before.characters.skipLast(1).toString();
    final updated = '$shortened$after';
    _textController.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: shortened.length),
    );
    _handleComposerChanged(updated);
  }

  void _sendEffectSticker(ChatEffectSticker sticker) {
    if (_isCurrentUserMuted) return;
    if (_isEmojiPanelVisible) {
      setState(() => _isEmojiPanelVisible = false);
    }
    _handleSubmitted(sticker.wireToken);
    _effectController.play(sticker, force: true);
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

  Future<void> _handleMoreAction(ChatMoreActionType action) async {
    if (_isMoreActionsVisible && mounted) {
      setState(() => _isMoreActionsVisible = false);
    }
    switch (action) {
      case ChatMoreActionType.points:
        if (_privacy.enabled || _isCurrentUserMuted) return;
        final msg = await composePoints(
          context,
          target: widget.groupId.toString(),
          name: _currentGroupName,
          avatar: GroupDataCache()
              .loadGroups(GlobalUtil().userName ?? '')
              .where((g) => g.groupId == widget.groupId)
              .firstOrNull
              ?.groupAvatar ?? '',
          group: true,
        );
        if (!mounted ||
            msg == null ||
            msg['sendUserId'] != GlobalUtil().userName)
          return;
        _handleChatMessage(msg);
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

  String _quoteSenderLabel(Message message) {
    if (message.isMe) return '我';
    final senderId = message.senderId ?? '';
    for (final member in GlobalUtil().getGroupMembers(widget.groupId)) {
      if (member.userId == senderId) {
        return member.groupNickName.isEmpty
            ? member.userId
            : member.groupNickName;
      }
    }
    return senderId.isEmpty ? '群成员' : senderId;
  }

  void _quoteMessage(Message message) {
    setState(() {
      _pendingQuote = MessageQuote(
        messageId: message.msgId,
        senderId: message.senderId ?? '',
        senderLabel: _quoteSenderLabel(message),
        preview: messageQuotePreview(message),
        messageType: message.messageType,
      );
      _isMoreActionsVisible = false;
    });
    _textFieldFocusNode.requestFocus();
  }

  void _mentionMember(String userId, String label) {
    final normalizedUserId = userId.trim();
    if (normalizedUserId.isEmpty || normalizedUserId == GlobalUtil().userName) {
      return;
    }
    final normalizedLabel = label.trim().isEmpty
        ? normalizedUserId
        : label.trim();
    final token = '@$normalizedLabel ';
    final value = _textController.value;
    final selection = value.selection.isValid
        ? value.selection
        : TextSelection.collapsed(offset: value.text.length);
    final start = selection.start.clamp(0, value.text.length);
    final end = selection.end.clamp(0, value.text.length);
    final updatedText = value.text.replaceRange(start, end, token);
    _textController.value = TextEditingValue(
      text: updatedText,
      selection: TextSelection.collapsed(offset: start + token.length),
    );
    _pendingMentions[normalizedUserId] = MessageMention(
      userId: normalizedUserId,
      label: normalizedLabel,
    );
    setState(() {
      _isComposing = updatedText.trim().isNotEmpty;
      _isMoreActionsVisible = false;
    });
    _textFieldFocusNode.requestFocus();
  }

  void _handleComposerChanged(String text) {
    _pendingMentions.removeWhere(
      (_, mention) => !text.contains('@${mention.label}'),
    );
    setState(() => _isComposing = text.trim().isNotEmpty);
  }

  void _deleteLocalMessage(Message message) {
    ChatImageSend.of(message)?.cancel();
    GlobalUtil().deleteMessage(_conversationKey, message.msgId);
    setState(() {
      if (_pendingQuote?.messageId == message.msgId) _pendingQuote = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final backTooltip = MaterialLocalizations.of(context).backButtonTooltip;
    return CircleChat(
      key: ValueKey(widget.groupId),
      group: widget.groupId,
      announce: (text) {
        if (!mounted || _privacy.enabled || _isCurrentUserMuted || !_wsManager.isConnected) return;
        _handleSubmitted(text, activity: true);
      },
      child: Scaffold(
      backgroundColor: palette.pageBg,
      body: ChatEffectStage(
        controller: _effectController,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            // 点击空白区域隐藏键盘
            dismissChatKeyboard(context, _textFieldFocusNode);
            if (_isMoreActionsVisible || _isEmojiPanelVisible) {
              setState(() {
                _isMoreActionsVisible = false;
                _isEmojiPanelVisible = false;
              });
            }
          },
          child: ChatBackground(
            group: widget.groupId,
          child: Column(
            children: [
              Container(
                decoration: BoxDecoration(
                  color: palette.pageBg.withValues(
                    alpha: palette.isDark ? 0.62 : 0.56,
                  ),
                  border: Border(
                    bottom: BorderSide(
                      color: palette.glassCardBorder.withValues(
                        alpha: palette.isDark ? 0.55 : 0.72,
                      ),
                      width: 0.8,
                    ),
                  ),
                ),
                child: SafeArea(
                  bottom: false,
                  child: SizedBox(
                    height: 56,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Align(
                            alignment: Alignment.centerLeft,
                            child: _buildGlassCircleAction(
                              palette: palette,
                              tooltip: backTooltip,
                              icon: Icons.arrow_back_ios_new_rounded,
                              iconSize: 16,
                              onTap: () => Navigator.pop(context),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 94),
                            child: Center(
                              child: _buildGroupHeaderTitle(
                                palette: palette,
                                skin: ShopSkin.of(context),
                              ),
                            ),
                          ),
                          Align(
                            alignment: Alignment.centerRight,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _buildGlassCircleAction(
                                  key: const ValueKey(
                                    'group_video_call_button',
                                  ),
                                  palette: palette,
                                  tooltip: '群视频通话',
                                  icon: Icons.videocam_outlined,
                                  themedIcon: ShopThemedIconKind.videoCall,
                                  iconSize: 21,
                                  onTap: () async {
                                    final started = await CallCoordinator
                                        .instance
                                        .startGroupCall(
                                          groupId: widget.groupId,
                                          groupName: _currentGroupName,
                                        );
                                    if (!started && context.mounted) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            '当前无法发起群视频，请检查网络或结束现有通话',
                                          ),
                                        ),
                                      );
                                    }
                                  },
                                ),
                                const SizedBox(width: 8),
                                _buildGlassCircleAction(
                                  key: const ValueKey('group_settings_button'),
                                  palette: palette,
                                  tooltip: '群聊设置',
                                  icon: Icons.more_horiz_rounded,
                                  themedIcon: ShopThemedIconKind.groupMenu,
                                  iconSize: 21,
                                  onTap: () async {
                                    final deleted = await Navigator.pushNamed(
                                      context,
                                      '/groupChatSettings',
                                      arguments: {
                                        'groupId': widget.groupId.toString(),
                                        'groupName': _currentGroupName,
                                      },
                                    );
                                    if (!mounted) return;
                                    unawaited(_checkGroupMembership());
                                    if (deleted == true) {
                                      await _handleGroupHistoryDeleted({
                                        'groupId': widget.groupId,
                                        'message': '群聊记录已删除',
                                      });
                                    }
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (widget.groupId >= 10000000)
                FlashArchiveBar(widget.groupId),
              const CircleNoticeBanner(),
              Expanded(
                child: TopAlignedReversedList(
                  padding: const EdgeInsets.fromLTRB(4, 12, 4, 14),
                  controller: _scrollController,
                  onLoadOlder: _loadMoreChatRecords,
                  // 使用当前聊天群的全局消息列表，如果不存在则使用空列表
                  itemCount: GlobalUtil()
                      .getChatRecords(_conversationKey)
                      .length,
                  itemBuilder: (context, index) {
                    // 获取当前聊天群的全局消息列表
                    final globalUtil = GlobalUtil();
                    final groupMessages = globalUtil.getChatRecords(
                      _conversationKey,
                    );
                    final sourceIndex = groupMessages.length - 1 - index;
                    final message = groupMessages[sourceIndex];
                    final previous = sourceIndex > 0
                        ? groupMessages[sourceIndex - 1]
                        : null;
                    final members = globalUtil
                        .getGroupMembers(widget.groupId)
                        .where((m) => m.isQuit == 0)
                        .toList();
                    final effectiveMemberCount = members.isNotEmpty
                        ? members.length
                        : (_currentMemberCount ?? 0);
                    final unreadCount = message.groupUnreadCount(
                      effectiveMemberCount,
                    );
                    return Column(
                      children: [
                        if (shouldShowChatTimeSeparator(
                          current: message,
                          previous: previous,
                        ))
                          ChatTimeSeparator(label: message.time),
                        if (message.groupSystemEvent != null)
                          GroupSystemMessageTile(
                            message: message,
                            onTap: () {
                              final event = message.groupSystemEvent!;
                              unawaited(
                                openUserProfile(
                                  context,
                                  userName: event.userId,
                                  fallbackNickname: event.nickname,
                                ),
                              );
                            },
                          )
                        else
                          CircleReaction(
                            message,
                            key: ValueKey('group-msg-enter-${message.msgId}'),
                            child: JadeMessageEntrance(
                              animate: message.timestamp >= _openedAtMs,
                              isMe: message.isMe,
                              child: GroupMessageBubble(
                                message: message,
                                currentUserAvatar:
                                    globalUtil.userInfoModel.avatar,
                                onReadStatusTap: () {
                                  _showReadStatusList(message);
                                },
                                unreadCount: unreadCount,
                                groupMembers: members,
                                localVideoPath: _localVideoPaths[message.msgId],
                                videoUploadProgress:
                                    _videoMessageProgress[message.msgId],
                                videoUploadSpeed: _videoMessageSpeed[message.msgId]
                                    ?.bytesPerSecond,
                                videoUploadFailed: _failedVideoMessageIds
                                    .contains(message.msgId),
                                fileUploadProgress:
                                    _fileMessageProgress[message.msgId],
                                fileUploadSpeed: _fileMessageSpeed[message.msgId]
                                    ?.bytesPerSecond,
                                fileUploadFailed: _failedFileMessageIds.contains(
                                  message.msgId,
                                ),
                                onDelete: () => _deleteLocalMessage(message),
                                onQuote: () => _quoteMessage(message),
                                onMention: _mentionMember,
                                onReplayEffect: (sticker) =>
                                    _effectController.play(sticker, force: true),
                              ),
                          ),
                          ),
                      ],
                    );
                  },
                ),
              ),
              if (_isCurrentUserMuted)
                _buildMutedComposer()
              else
                ChatComposerPanel(
                  composer: _buildTextComposer(),
                  moreActionsVisible:
                      _isMoreActionsVisible || _isEmojiPanelVisible,
                  moreActions: _isEmojiPanelVisible
                      ? ChatEmojiPanel(
                          onEmojiSelected: _insertEmoji,
                          onBackspace: _deleteLastEmojiOrChar,
                          onEffectSelected: _sendEffectSticker,
                        )
                      : Builder(
                          builder: (sheetContext) => ChatMoreActionsSheet(
                            pointsLabel: _privacy.enabled ? null : '星贝福袋',
                            onCircle: () {
                              if (_isMoreActionsVisible) {
                                setState(() => _isMoreActionsVisible = false);
                              }
                              unawaited(CircleChat.openOf(sheetContext));
                            },
                            onSelected: (action) {
                              unawaited(_handleMoreAction(action));
                            },
                          ),
                        ),
                ),
            ],
          ),
        ),
        ),
      ),
    ));
  }

  Widget _buildGroupHeaderTitle({
    required JadeGlassPalette palette,
    required ShopSkin skin,
  }) {
    final spec = skin.spec;
    final dark = palette.isDark;
    final motif = spec.ambientMotif;
    final accent = spec.accent(dark);
    final accentEnd = dark ? spec.accentEndDark : spec.accentEndLight;

    final double letterSpacing = switch (motif) {
      ShopAmbientMotif.quantumOrbit => 0.7,
      ShopAmbientMotif.silverAurora => 0.55,
      ShopAmbientMotif.cosmicStars => 0.45,
      ShopAmbientMotif.sakuraPetals || ShopAmbientMotif.youthfulPrism => 0.35,
      _ => 0.2,
    };
    final FontWeight titleWeight = switch (motif) {
      ShopAmbientMotif.quantumOrbit ||
      ShopAmbientMotif.cosmicStars => FontWeight.w700,
      ShopAmbientMotif.sakuraPetals ||
      ShopAmbientMotif.summerForest => FontWeight.w600,
      _ => FontWeight.w700,
    };

    // High-contrast theme-adapted gradient stops for the group name.
    final List<Color>? titleGradient = skin.suite == 0
        ? null
        : dark
        ? [
            Color.lerp(Colors.white, spec.highlight, 0.38)!,
            Color.lerp(accent, Colors.white, 0.22)!,
            Color.lerp(accentEnd, Colors.white, 0.16)!,
          ]
        : [
            Color.lerp(palette.textPrimary, spec.deep, 0.46)!,
            Color.lerp(accent, palette.textPrimary, 0.34)!,
            Color.lerp(accentEnd, palette.textPrimary, 0.30)!,
          ];

    final List<Shadow>? titleShadows = switch (motif) {
      ShopAmbientMotif.quantumOrbit || ShopAmbientMotif.cosmicStars => [
        Shadow(
          color: accent.withValues(alpha: dark ? 0.48 : 0.20),
          blurRadius: 8,
        ),
      ],
      ShopAmbientMotif.youthfulPrism || ShopAmbientMotif.sakuraPetals => [
        Shadow(
          color: spec.highlight.withValues(alpha: dark ? 0.38 : 0.28),
          blurRadius: 6,
          offset: const Offset(0, 1),
        ),
      ],
      ShopAmbientMotif.silverAurora => [
        Shadow(
          color: spec.highlight.withValues(alpha: dark ? 0.34 : 0.22),
          blurRadius: 5,
        ),
      ],
      _ => null,
    };

    final baseStyle = TextStyle(
      color: titleGradient != null ? Colors.white : palette.textPrimary,
      fontSize: 16.5,
      fontWeight: titleWeight,
      letterSpacing: letterSpacing,
      height: 1.2,
      shadows: titleShadows,
    );

    Widget titleWidget = Text(
      _currentGroupName,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: baseStyle,
    );

    if (titleGradient != null) {
      titleWidget = ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (bounds) => LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: titleGradient,
        ).createShader(bounds),
        child: titleWidget,
      );
    }

    final countRadius = motif == ShopAmbientMotif.quantumOrbit
        ? 6.0
        : motif == ShopAmbientMotif.silverAurora
        ? 8.0
        : 999.0;

    return Row(
      key: const ValueKey('group_chat_header_title'),
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(child: titleWidget),
        if (_currentMemberCount != null) ...[
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(countRadius),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  accent.withValues(alpha: dark ? 0.24 : 0.14),
                  accentEnd.withValues(alpha: dark ? 0.16 : 0.08),
                ],
              ),
              border: Border.all(
                color: accent.withValues(alpha: dark ? 0.42 : 0.26),
                width: 0.9,
              ),
            ),
            child: Text(
              '(${_currentMemberCount!})',
              style: TextStyle(
                color: dark
                    ? Color.lerp(accent, Colors.white, 0.28)
                    : Color.lerp(accent, palette.textPrimary, 0.22),
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                height: 1.15,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildGlassCircleAction({
    Key? key,
    required JadeGlassPalette palette,
    required String tooltip,
    required IconData icon,
    ShopThemedIconKind? themedIcon,
    required double iconSize,
    required VoidCallback onTap,
  }) {
    final skin = ShopSkin.of(context);
    final hasSuite = skin.suite > 0;
    final accent = skin.spec.accent(palette.isDark);
    return Semantics(
      button: true,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: palette.glassCardBg,
            shape: BoxShape.circle,
            border: Border.all(
              color: hasSuite
                  ? accent.withValues(alpha: palette.isDark ? 0.52 : 0.34)
                  : palette.glassCardBorder,
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: hasSuite
                    ? accent.withValues(alpha: palette.isDark ? 0.24 : 0.14)
                    : palette.glassShadow,
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            shape: const CircleBorder(),
            child: InkWell(
              key: key,
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: Center(
                child: themedIcon != null
                    ? ShopThemedIcon(
                        kind: themedIcon,
                        fallback: icon,
                        size: iconSize,
                        color: hasSuite ? accent : palette.textPrimary,
                      )
                    : Icon(icon, size: iconSize, color: palette.textPrimary),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTextComposer() {
    final palette = JadeGlassPalette.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 6, 10, 6),
      padding: const EdgeInsets.fromLTRB(6, 5, 6, 5),
      decoration: BoxDecoration(
        color: palette.glassCardBg,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: palette.glassCardBorder, width: 1),
        boxShadow: [
          BoxShadow(
            color: palette.glassShadow,
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_pendingQuote != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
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
              onChanged: _handleComposerChanged,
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
            onEmoji: _toggleEmojiPanel,
            emojiPanelVisible: _isEmojiPanelVisible,
            onMedia: () => _showMediaTypePicker(ImageSource.gallery),
            onMore: _toggleMoreActions,
            onSend: () => _handleSubmitted(_textController.text),
          ),
        ],
      ),
    );
  }

  Widget _buildMutedComposer() {
    final palette = JadeGlassPalette.of(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
        child: JadeGlassCard(
          radius: 24,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.notifications_off_outlined,
                size: 19,
                color: palette.textSecondary,
              ),
              const SizedBox(width: 8),
              Text(
                '您已被群主/管理员禁言',
                style: TextStyle(color: palette.textSecondary, fontSize: 14.5),
              ),
            ],
          ),
        ),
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
    final global = GlobalUtil();
    final sender = global.userName ?? '';
    if (sender.isEmpty || _isUploadingAudio) return;
    final msgId = DateTime.now().millisecondsSinceEpoch;
    final audioName = '${sender}_${widget.groupId}_$msgId.m4a';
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
          global.getAudioURL(sender, audioName),
        );
      }
      final message = Message(
        msgId: msgId,
        content: payload,
        isMe: true,
        groupReadTimes: _privacy.enabled ? null : {},
        groupRecipientCount: _recipientCount,
        time: _getTime(),
        isRead: false,
        conversationId: widget.groupId.toString(),
        messageType: MessageType.audio,
        status: MessageStatus.sending,
        senderId: sender,
        isPrivacy: _privacy.enabled,
        privacyReadDelaySeconds: _privacy.settings.readDestroySeconds,
        privacyUnreadDelaySeconds: _privacy.settings.unreadDestroySeconds,
      );
      global.addMessage(_conversationKey, message);
      final queued = _sendWebSocketMessage(
        msgId: msgId,
        content: payload,
        receiver: widget.groupId,
        conversationId: message.conversationId,
        messageType: MessageType.audio,
      );
      if (!queued) message.status = MessageStatus.failed;
      if (mounted) {
        setState(() {});
        _scrollToBottom();
      }
    } catch (error) {
      if (error is! DioException || !CancelToken.isCancel(error)) {
        _showVoiceError(uploadFailure(error, '语音发送失败，请稍后重试'));
      }
    } finally {
      _audioUploadCancelToken = null;
      final file = File(recording.path);
      if (await file.exists()) await file.delete();
      if (mounted) setState(() => _isUploadingAudio = false);
    }
  }

  void _handleSubmitted(String text, {bool activity = false}) {
    final quote = activity ? null : _pendingQuote;
    final mentions = activity ? <MessageMention>[] : _pendingMentions.values
        .where((mention) => text.contains('@${mention.label}'))
        .toList(growable: false);
    if (!activity) _textController.clear();

    // 获取当前时间和消息ID
    String time = _getTime();
    int msgId = DateTime.now().millisecondsSinceEpoch;
    String conversationId = widget.groupId.toString();

    final globalUtil = GlobalUtil();

    if (!activity) setState(() {
      _isComposing = false;
      _pendingQuote = null;
    });

    // 创建消息对象，状态为发送中
    Message newMessage = Message(
      msgId: msgId,
      content: text,
      isMe: true,
      groupReadTimes: _privacy.enabled ? null : {},
      groupRecipientCount: _recipientCount,
      time: time,
      isRead: false,
      conversationId: conversationId,
      messageType: MessageType.text,
      status: MessageStatus.sending,
      senderId: globalUtil.userName,
      quote: quote,
      mentions: mentions,
      isPrivacy: _privacy.enabled,
      privacyReadDelaySeconds: _privacy.settings.readDestroySeconds,
      privacyUnreadDelaySeconds: _privacy.settings.unreadDestroySeconds,
    );

    // 添加消息到全局聊天记录
    globalUtil.addMessage(_conversationKey, newMessage);

    // 更新UI并滚动到底部
    setState(() {});
    _scrollToBottom();

    // 使用WebSocket发送消息
    if (_wsManager.isConnected) {
      // 构建并发送WebSocket消息
      final queued = _sendWebSocketMessage(
        msgId: msgId,
        content: text,
        receiver: widget.groupId,
        conversationId: conversationId,
        messageType: MessageType.text,
        extendInfo: MessageExtensions(
          quote: quote,
          mentions: mentions,
        ).encode(),
      );

      if (!queued) newMessage.status = MessageStatus.failed;

      setState(() {});
    } else {
      debugPrint('WebSocket未连接,消息发送失败');
      newMessage.status = MessageStatus.failed;
      setState(() {});
    }
    if (!activity) _pendingMentions.clear();
  }

  // 发送WebSocket消息的通用方法
  bool _sendWebSocketMessage({
    required int msgId,
    required String content,
    required int receiver,
    required String conversationId,
    required MessageType messageType,
    String? extendInfo,
  }) {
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
      'type': 'groupChat',
      'msgType': msgType, // 1文本 2图片
      'msgId': msgId,
      'msgContent': content,
      'sendUserId': GlobalUtil().userName,
      'receiveId': receiver,
      'sendTime': GlobalUtil.getCurrentTimestamp(),
      'readTime': 0,
      'sessionId': conversationId,
      "receiveType": 2, // 2表示群聊
      'extendInfo': extendInfo ?? '{}',
      'msgStatus': 1, //1 发送成功  3 已读
      if (_privacy.enabled) ...{
        'privacyMode': true,
        'privacyReadDelaySeconds': _privacy.settings.readDestroySeconds,
        'privacyUnreadDelaySeconds': _privacy.settings.unreadDestroySeconds,
      },
    };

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

  // 显示已读状态列表
  void _showReadStatusList(Message message) {
    final readTimes = message.groupReadTimes;
    if (readTimes == null) return;
    final members = GlobalUtil()
        .getGroupMembers(widget.groupId)
        .where((m) => m.isQuit == 0)
        .toList();
    final effectiveMemberCount = members.isNotEmpty
        ? members.length
        : (_currentMemberCount ?? 0);
    final unreadCount = message.groupUnreadCount(effectiveMemberCount);
    unawaited(
      showGroupReadStatusSheet(
        context: context,
        readTimes: readTimes,
        unreadUserIds: message.groupUnreadUserIds,
        unreadCount: unreadCount,
        members: members,
        senderId: message.senderId,
        resolveUnreadCount: (activeCount) =>
            message.groupUnreadCount(activeCount),
        loadMembers: () async {
          final fresh = await getGroupMembers(widget.groupId);
          final active = fresh.where((m) => m.isQuit == 0).toList();
          if (active.isNotEmpty) {
            GlobalUtil().addGroupMembers(widget.groupId, active);
            if (mounted) {
              setState(() => _currentMemberCount = active.length);
            }
          }
          return active;
        },
      ),
    );
  }
}

class GroupSystemMessageTile extends StatelessWidget {
  const GroupSystemMessageTile({
    super.key,
    required this.message,
    required this.onTap,
  });

  final Message message;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final event = message.groupSystemEvent;
    final nickname = event?.nickname ?? '';
    final splitIndex = nickname.isEmpty
        ? -1
        : message.content.indexOf(nickname);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 7),
      child: Center(
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            child: Text.rich(
              splitIndex < 0
                  ? TextSpan(text: message.content)
                  : TextSpan(
                      children: [
                        TextSpan(
                          text: message.content.substring(0, splitIndex),
                        ),
                        TextSpan(
                          text: nickname,
                          style: TextStyle(
                            color: JadeGlassPalette.of(context).accentIcon,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        TextSpan(
                          text: message.content.substring(
                            splitIndex + nickname.length,
                          ),
                        ),
                      ],
                    ),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: context.appTextSecondary,
                fontSize: 12.5,
                height: 1.25,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class GroupMessageBubble extends StatelessWidget {
  final Message message;
  final String? currentUserAvatar;
  final VoidCallback onReadStatusTap;
  final int unreadCount;
  final List<GroupMemberModel> groupMembers;
  final String? localVideoPath;
  final double? videoUploadProgress;
  final double? videoUploadSpeed;
  final bool videoUploadFailed;
  final double? fileUploadProgress;
  final double? fileUploadSpeed;
  final bool fileUploadFailed;
  final VoidCallback onDelete;
  final VoidCallback onQuote;
  final void Function(String userId, String label) onMention;
  final ValueChanged<ChatEffectSticker>? onReplayEffect;
  final globalUtil = GlobalUtil();
  final dio = Dio();
  // 静态缓存自己的头像 URL，用于避免重复加载
  static String? _selfAvatarCache;
  // 缓存自己的头像文件名，用于判断是否需要更新头像
  static String? _selfAvatarNameCache;
  // 静态缓存发送者的头像 URL，使用Map存储，键为发送者ID
  static Map<String, String?> _senderAvatarCache = {};
  // 静态缓存发送者的头像文件名，使用Map存储，键为发送者ID
  static Map<String, String?> _senderAvatarNameCache = {};

  GroupMessageBubble({
    required this.message,
    required this.currentUserAvatar,
    required this.onReadStatusTap,
    required this.unreadCount,
    required this.groupMembers,
    this.localVideoPath,
    this.videoUploadProgress,
    this.videoUploadSpeed,
    this.videoUploadFailed = false,
    this.fileUploadProgress,
    this.fileUploadSpeed,
    this.fileUploadFailed = false,
    required this.onDelete,
    required this.onQuote,
    required this.onMention,
    this.onReplayEffect,
  });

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
      if (!message.isPrivacy &&
          message.status != MessageStatus.sending &&
          message.status != MessageStatus.failed &&
          !fileUploadFailed &&
          const {MessageType.image, MessageType.video, MessageType.file}.contains(message.messageType))
        const MessageActionItem(
          type: MessageActionType.drive,
          label: '存入云盘',
          icon: Icons.cloud_upload_outlined,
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
      case MessageActionType.drive:
        if (message.isPrivacy) return;
        if (message.messageType == MessageType.file) {
          final payload = ChatFilePayload.parse(message.content);
          final owner = payload.ownerId.isNotEmpty ? payload.ownerId : message.senderId ?? globalUtil.userName ?? '';
          await saveChatToDrive(context, globalUtil.getFileURL(owner, payload.storedName), payload.originalName);
        } else {
          final source = message.messageType == MessageType.image ? _resolveImageUrl() : _resolveVideoUrl();
          await saveChatToDrive(context, source, Uri.tryParse(source)?.queryParameters[message.messageType == MessageType.image ? 'imageName' : 'videoName'] ?? message.content);
        }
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
        final source = globalUtil.getVideoURL(
          videoOwnerFromName(
            message.content,
            fallbackOwner: message.senderId ?? globalUtil.userName ?? '',
          ),
          message.content,
        );
        await saver.saveVideo(
          source: source,
          fileName: message.content,
          localPath: localVideoPath,
        );
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('已保存到系统相册'),
            duration: Duration(seconds: 2),
          ),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('保存失败，请检查相册权限'),
            duration: Duration(seconds: 2),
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
    // String receiver = message.isMe
    //     ? '' // 群聊消息不需要指定接收者
    //     : globalUtil.userName ?? '';
    globalUtil.deleteMessage(message.conversationId, message.msgId);
  }

  // 保存图片到相册
  void _saveImageToGallery(BuildContext context) {
    // 保存图片到相册的逻辑
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('图片保存功能开发中'), duration: Duration(seconds: 2)),
    );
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
      // String receiver = message.isMe
      //     ? '' // 群聊消息不需要指定接收者
      //     : globalUtil.userName ?? '';
      globalUtil.deleteMessage(message.conversationId, message.msgId);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 7, horizontal: 8),
      child: Column(
        crossAxisAlignment: message.isMe
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          // 消息发送者昵称与群等级徽章
          if (!message.isMe) ...[
            Padding(
              padding: const EdgeInsets.only(left: 48, bottom: 4, right: 16),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!message.isPrivacy)
                    CircleMemberLevelBadge(
                      account: message.senderId,
                      margin: const EdgeInsets.only(right: 5),
                    ),
                  Flexible(
                    child: Text(
                      _getSenderName(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: context.appTextSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ] else if (!message.isPrivacy) ...[
            Padding(
              padding: const EdgeInsets.only(right: 48, bottom: 4, left: 16),
              child: CircleMemberLevelBadge(account: globalUtil.userName),
            ),
          ],
          // 消息内容
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisAlignment: message.isMe
                ? MainAxisAlignment.end
                : MainAxisAlignment.start,
            children: [
              // 对方头像
              if (!message.isMe) ...[
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _openSenderProfile(context),
                  onLongPress: () =>
                      onMention(message.senderId ?? '', _getSenderName()),
                  child: Container(
                    margin: EdgeInsets.only(right: 8.0),
                    padding: const EdgeInsets.all(2),
                    child: DressedAvatar(style: PeerLooks.slot(context, message.senderId, 3, mine: false), child: UserAvatar(
                      imageUrl: _getSenderAvatar() ?? '',
                      radius: 20,
                    )),
                  ),
                ),
              ],
              // 消息气泡
              Column(
                crossAxisAlignment: message.isMe
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!message.isMe &&
                      message.mentions.any(
                        (mention) => mention.userId == globalUtil.userName,
                      ))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '有人@我',
                        style: TextStyle(
                          color: JadeGlassPalette.of(context).accentIcon,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onLongPressStart:
                        message.messageType == MessageType.audio ||
                            message.messageType == MessageType.text
                        ? null
                        : (_) => _showMessageActions(context),
                    child: switch (message.messageType) {
                      MessageType.text => _buildTextBubble(context),
                      MessageType.video => AppVideoPreview(
                        source: localVideoPath ?? _resolveVideoUrl(),
                        isLocal: localVideoPath != null,
                        coverSource: localVideoPath == null
                            ? _resolveVideoCoverUrl()
                            : null,
                        cacheBeforePlay: !message.isPrivacy,
                        allowSave: !message.isPrivacy,
                        uploadProgress: videoUploadProgress,
                        uploadSpeedBytesPerSecond: videoUploadSpeed,
                        uploadFailed: videoUploadFailed,
                      ),
                      MessageType.audio => AppVoiceMessage(
                        source: privacyAwareMediaUrl(
                          globalUtil.getAudioURL(
                            VoiceMessagePayload.parse(
                                  message.content,
                                ).ownerId ??
                                message.senderId ??
                                globalUtil.userName ??
                                '',
                            VoiceMessagePayload.parse(
                              message.content,
                            ).audioName,
                          ),
                          privacy: message.isPrivacy,
                        ),
                        payload: VoiceMessagePayload.parse(message.content),
                        isMe: message.isMe,
                        cacheEnabled: !message.isPrivacy,
                        bubbleStyle: message.isPrivacy
                            ? 0
                            : PeerLooks.slot(
                                context,
                                message.senderId,
                                2,
                                mine: message.isMe,
                              ),
                        onDelete: onDelete,
                        onQuote: onQuote,
                      ),
                      MessageType.file => ChatFileMessage(
                        privateMessageId: message.isPrivacy
                            ? message.msgId
                            : null,
                        fallbackOwner:
                            message.senderId ?? globalUtil.userName ?? '',
                        payload: ChatFilePayload.parse(message.content),
                        uploadProgress: fileUploadProgress,
                        uploadSpeedBytesPerSecond: fileUploadSpeed,
                        uploadFailed: fileUploadFailed,
                      ),
                      _ => _buildImageBubble(context),
                    },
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
                ],
              ),
              // 自己的头像
              if (message.isMe) ...[
                Container(
                  margin: EdgeInsets.only(left: 8.0),
                  child: DressedAvatar(style: PeerLooks.slot(context, message.senderId, 3, mine: true), child: UserAvatar(
                    imageUrl: _getSelfAvatar() ?? '',
                    radius: 20,
                  )),
                ),
              ],
            ],
          ),
          if (message.isMe)
            Padding(
              padding: const EdgeInsets.only(top: 4, right: 50),
              child: _buildMessageStatus(context),
            ),
          // 未读消息提示
          if (message.isMe &&
              !message.isPrivacy &&
              (message.messageType != MessageType.image ||
                  (message.status != MessageStatus.sending &&
                      message.status != MessageStatus.failed)) &&
              message.groupReadTimes != null) ...[
            GestureDetector(
              onTap: onReadStatusTap,
              child: Padding(
                padding: const EdgeInsets.only(top: 4, right: 50),
                child: Text(
                  '${message.groupReadTimes!.length}人已读 · $unreadCount人未读',
                  style: TextStyle(
                    fontSize: 10.5,
                    color: JadeGlassPalette.of(context).accentIcon,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ],
          if (message.isMe && message.isPrivacy)
            Padding(
              padding: const EdgeInsets.only(top: 4, right: 50),
              child: Text(
                '仅投递给当前在线成员',
                style: TextStyle(
                  fontSize: 10.5,
                  color: context.appTextSecondary,
                ),
              ),
            ),
        ],
      ),
    );
  }

  // 构建文本气泡
  Widget _buildTextBubble(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final activity = circleInvite(context, message);
    if (activity != null) return activity;
    final pointsCard = PointMessageCard.parse(message, group: true);
    if (pointsCard != null) return pointsCard;
    if (isDriveCard(message.content)) return DriveCard(message.content);
    if (isPlanCard(message.content)) return PlanCard(message.content);
    final invite = GameInvite.parse(message.content);
    if (invite != null) {
      return GameInviteCard(invite, privateInvite: message.isPrivacy);
    }
    final effectSticker = ChatEffectSticker.parse(message.content);
    if (effectSticker != null) {
      return ChatEffectStickerBubble(
        sticker: effectSticker,
        isMe: message.isMe,
        onReplay: () => onReplayEffect?.call(effectSticker),
      );
    }
    final custom = message.isPrivacy ? 0 :
        PeerLooks.slot(context, message.senderId, 2, mine: message.isMe);
    final skin = ShopSkin.of(context);
    final incomingBg = skin.suite != 0
        ? palette.glassCardBg
        : palette.isDark
        ? const Color(0xDC182520)
        : const Color(0xEBFFFFFF);
    final defaultSentColors = skin.suite != 0
        ? [skin.spec.accentLight, skin.spec.accentEndLight]
        : const [Color(0xFF07C160), Color(0xFF10B981)];
    final bubbleColor = message.isMe
        ? (message.isPrivacy
              ? const Color(0xFF067A40)
              : defaultSentColors.last)
        : (message.isPrivacy
              ? Color.alphaBlend(
                  Colors.black.withValues(alpha: 0.12),
                  incomingBg,
                )
              : incomingBg);
    final bubbleGradient = message.isMe
        ? LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: message.isPrivacy
                ? const [Color(0xFF066B39), Color(0xFF0B825B)]
                : defaultSentColors,
          )
        : null;
    final bubbleBorder = message.isMe
        ? null
        : Border.all(color: palette.glassCardBorder, width: 1);
    final bubbleShadow = message.isMe
        ? [
            BoxShadow(
              color: defaultSentColors.first.withValues(alpha: 0.22),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ]
        : [
            BoxShadow(
              color: palette.glassShadow,
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ];
    final textColor = message.isMe ? Colors.white : palette.textPrimary;
    final borderRadius = BorderRadius.only(
      topLeft: const Radius.circular(18),
      topRight: const Radius.circular(18),
      bottomLeft: Radius.circular(message.isMe ? 18 : 5),
      bottomRight: Radius.circular(message.isMe ? 5 : 18),
    );
    if (message.quote != null) {
      return QuotedTextMessageBubble(
        quote: message.quote!,
        text: message.content,
        bubbleColor: bubbleColor,
        gradient: custom == 0 ? bubbleGradient : LinearGradient(colors: StyledBubble.gradients[custom]),
        border: bubbleBorder,
        boxShadow: bubbleShadow,
        textColor: custom == 0 ? textColor : StyledBubble.ink(custom),
        borderRadius: borderRadius,
        maxWidth: MediaQuery.of(context).size.width * 0.6,
      );
    }
    if (custom != 0) {
      return StyledBubble(style: custom, mine: message.isMe,
        maxWidth: MediaQuery.sizeOf(context).width * .6,
        child: AppSelectableText(message.content, onDelete: onDelete, onQuote: onQuote,
          style: TextStyle(color: StyledBubble.ink(custom), fontSize: 15.5, height: 1.38)));
    }
    return Container(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.of(context).size.width * 0.6,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10.5),
      decoration: BoxDecoration(
        color: bubbleGradient == null ? bubbleColor : null,
        gradient: bubbleGradient,
        borderRadius: borderRadius,
        border: bubbleBorder,
        boxShadow: bubbleShadow,
      ),
      child: AppSelectableText(
        message.content,
        onDelete: onDelete,
        onQuote: onQuote,
        style: TextStyle(color: textColor, fontSize: 15.5, height: 1.38),
      ),
    );
  }

  // 构建图片气泡
  Widget _buildImageBubble(BuildContext context) {
    return ChatPhotoMessage(
      message: message,
      remoteUrl: _resolveImageUrl,
      maxWidth: MediaQuery.sizeOf(context).width * 0.6,
      borderRadius: BorderRadius.only(
        topLeft: const Radius.circular(18),
        topRight: const Radius.circular(18),
        bottomLeft: Radius.circular(message.isMe ? 18 : 5),
        bottomRight: Radius.circular(message.isMe ? 5 : 18),
      ),
    );
  }

  String _resolveImageUrl() {
    return privacyAwareMediaUrl(
      AppMediaUrl.resolveMessageImage(
        content: message.content,
        senderId: message.senderId,
        currentUserId: globalUtil.userName ?? '',
        isMine: message.isMe,
        buildServerUrl: globalUtil.getImageURL,
      ),
      privacy: message.isPrivacy,
    );
  }

  String _videoOwner() => videoOwnerFromName(
    message.content,
    fallbackOwner: message.senderId ?? globalUtil.userName ?? '',
  );

  String _resolveVideoUrl() => privacyAwareMediaUrl(
    globalUtil.getVideoURL(_videoOwner(), message.content),
    privacy: message.isPrivacy,
  );

  String _resolveVideoCoverUrl() => privacyAwareMediaUrl(
    globalUtil.getImageURL(_videoOwner(), videoCoverName(message.content)),
    privacy: message.isPrivacy,
  );

  // 构建消息状态
  Widget _buildMessageStatus(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    if (message.messageType == MessageType.image &&
        message.status == MessageStatus.sending) {
      return Text(
        '发送中',
        style: TextStyle(fontSize: 10, color: palette.textSecondary),
      );
    }
    switch (message.status) {
      case MessageStatus.sent:
        return Text(
          '已发送',
          style: TextStyle(fontSize: 10, color: palette.textSecondary),
        );
      case MessageStatus.failed:
        return Text(
          '发送失败',
          style: TextStyle(fontSize: 10, color: palette.dangerFg),
        );
      default:
        return const SizedBox();
    }
  }

  // 获取发送者名称
  String _getSenderName() {
    if (message.isMe) {
      return globalUtil.userName ?? '我';
    } else {
      // 从消息中获取发送者ID
      String? senderId = message.senderId;
      if (senderId == null) {
        return '群成员';
      }

      // 从群成员列表中查找发送者的群昵称
      for (var member in groupMembers) {
        if (member.userId == senderId) {
          return member.groupNickName.trim().isEmpty
              ? member.userId
              : member.groupNickName.trim();
        }
      }

      // 未找到发送者，返回默认值
      return senderId;
    }
  }

  GroupMemberModel? _getSenderMember() {
    final senderId = message.senderId;
    if (senderId == null || senderId.isEmpty) {
      return null;
    }
    for (final member in groupMembers) {
      if (member.userId == senderId) {
        return member;
      }
    }
    return null;
  }

  void _openSenderProfile(BuildContext context) {
    final senderId = message.senderId;
    if (senderId == null || senderId.isEmpty) {
      return;
    }
    final member = _getSenderMember();
    openUserProfile(
      context,
      userName: senderId,
      fallbackNickname: member?.groupNickName,
      fallbackAvatarName: member?.avatar,
    );
  }

  // 获取发送者头像
  String? _getSenderAvatar() {
    // 从消息中获取发送者ID
    String? senderId = message.senderId;
    if (senderId == null) {
      return null;
    }

    // 从群成员列表中查找发送者的头像文件名
    String? senderAvatarName;
    for (var member in groupMembers) {
      if (member.userId == senderId) {
        senderAvatarName = member.avatar;
        break;
      }
    }

    if (senderAvatarName == null) {
      return null;
    }

    // 检查发送者的头像文件名是否发生变化
    if (_senderAvatarNameCache[senderId] != senderAvatarName) {
      // 头像文件名发生变化，重新获取头像URL
      _senderAvatarNameCache[senderId] = senderAvatarName;
      _senderAvatarCache[senderId] = globalUtil.getImageURL(
        senderId,
        senderAvatarName,
      );
    } else if (_senderAvatarCache[senderId] == null) {
      // 缓存中没有头像URL，获取头像URL
      _senderAvatarCache[senderId] = globalUtil.getImageURL(
        senderId,
        senderAvatarName,
      );
    }

    return _senderAvatarCache[senderId];
  }

  // 获取自己的头像URL，使用缓存机制
  String? _getSelfAvatar() {
    if (globalUtil.userName == null) {
      return null;
    }

    // 获取当前用户的头像文件名
    String avatarName = globalUtil.userInfoModel.avatar ?? 'head.jpg';

    // 检查头像文件名是否发生变化
    if (_selfAvatarNameCache != avatarName) {
      // 头像文件名发生变化，重新获取头像URL
      _selfAvatarNameCache = avatarName;
      _selfAvatarCache = globalUtil.getImageURL(
        globalUtil.userName!,
        avatarName,
      );
    } else if (_selfAvatarCache == null) {
      // 缓存中没有头像URL，获取头像URL
      _selfAvatarCache = globalUtil.getImageURL(
        globalUtil.userName!,
        avatarName,
      );
    }

    return _selfAvatarCache;
  }
}

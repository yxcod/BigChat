import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/getFriendRequestsAPI.dart';
import '../../app/theme/app_colors.dart';
import '../../model/friendRequestModel.dart';
import '../../model/messageModel.dart';
import '../../shared/widgets/jade_glass_scaffold.dart';
import '../../shared/widgets/user_avatar.dart';
import '../../utils/WebSocketManager.dart';
import '../../utils/gloabl.dart';

typedef ExpiredFriendRequestDelete =
    Future<bool> Function(FriendRequestModel request);

class FriendAddManagerPage extends StatefulWidget {
  final List<FriendRequestModel>? initialRequests;
  final List<RecentFriendModel>? initialRecentFriends;
  final bool autoLoad;
  final ExpiredFriendRequestDelete? deleteExpiredRequest;

  const FriendAddManagerPage({
    super.key,
    this.initialRequests,
    this.initialRecentFriends,
    this.autoLoad = true,
    this.deleteExpiredRequest,
  });

  @override
  _FriendAddManagerPageState createState() => _FriendAddManagerPageState();
}

class _FriendAddManagerPageState extends State<FriendAddManagerPage> {
  List<FriendRequestModel> _pendingRequests = [];
  List<RecentFriendModel> _recentFriends = [];
  WebSocketMessageSubscription? _friendRequestSubscription;
  bool _isLoading = false;
  Timer? _refreshTime;

  @override
  void initState() {
    super.initState();
    _recentFriends = List<RecentFriendModel>.from(
      widget.initialRecentFriends ?? const [],
    );
    if (widget.initialRequests != null && widget.initialRequests!.isNotEmpty) {
      _pendingRequests = List<FriendRequestModel>.from(widget.initialRequests!);
    }
    _refreshTime = Timer.periodic(const Duration(minutes: 1), (_) {
      if (_recentFriends.isNotEmpty || _pendingRequests.isNotEmpty) {
        setState(() {});
      }
    });
    if (widget.autoLoad) {
      _friendRequestSubscription = WebSocketManager().addMessageListener(
        _handleRealtimeEvent,
      );
      _reload();
    }
  }

  @override
  void dispose() {
    _refreshTime?.cancel();
    _friendRequestSubscription?.cancel();
    super.dispose();
  }

  void _handleRealtimeEvent(dynamic event) {
    if (event is Map<String, dynamic> &&
        event['type'] == 'friendRequestUpdated') {
      _reload();
    }
  }

  Future<void> _reload() async {
    if (_isLoading) return;
    final currentUserName = GlobalUtil().userName?.trim() ?? '';
    if (currentUserName.isEmpty) return;
    _isLoading = true;
    try {
      final results = await Future.wait<dynamic>([
        getFriendRequestsApi(currentUserName),
        getRecentFriendsApi(currentUserName),
      ]);
      if (!mounted) return;
      setState(() {
        _pendingRequests = results[0] as List<FriendRequestModel>;
        _recentFriends = results[1] as List<RecentFriendModel>;
      });
    } catch (error) {
      debugPrint('刷新好友申请失败: $error');
    } finally {
      _isLoading = false;
    }
  }

  Widget _buildCounterpartAvatar({
    required String userName,
    required String avatarName,
    required int avatarVersion,
    required double radius,
    required JadeGlassPalette palette,
  }) {
    final normalizedUserName = userName.trim();
    final normalizedAvatar = avatarName.trim();
    var url = '';
    if (normalizedUserName.isNotEmpty &&
        !UserAvatar.isDefault(normalizedAvatar)) {
      try {
        url = GlobalUtil().getImageURL(
          normalizedUserName,
          normalizedAvatar,
          version: avatarVersion,
        );
      } catch (_) {
        // The session may have expired while loading a request.
      }
    }
    return Container(
      padding: const EdgeInsets.all(1.5),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: palette.glassCardBorder, width: 1),
      ),
      child: UserAvatar(imageUrl: url, radius: radius),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return JadeGlassPageScaffold(
      title: '新的朋友',
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: EdgeInsets.fromLTRB(
          12,
          8,
          12,
          MediaQuery.paddingOf(context).bottom + 28,
        ),
        children: [
          _buildVerificationSection(palette),
          const SizedBox(height: 22),
          _buildRecentFriendsSection(palette),
        ],
      ),
    );
  }

  Widget _buildVerificationSection(JadeGlassPalette palette) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 2, 8, 9),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '待处理',
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                TextSpan(
                  text: '  ${_pendingRequests.length}',
                  style: TextStyle(
                    color: palette.accentIcon,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
        JadeGlassCard(
          key: const ValueKey('friend_request_card'),
          radius: 20,
          child: _pendingRequests.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 26,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: palette.emeraldTileBg,
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.person_add_alt_1_outlined,
                          size: 22,
                          color: palette.accentIcon,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '暂无待处理的好友申请',
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 13.5,
                        ),
                      ),
                    ],
                  ),
                )
              : Column(
                  children: List.generate(_pendingRequests.length, (index) {
                    final request = _pendingRequests[index];
                    return Column(
                      children: [
                        request.status == RequestStatus.expired
                            ? Dismissible(
                                key: ValueKey(
                                  'expired_friend_request_${request.requestId ?? index}',
                                ),
                                direction: DismissDirection.startToEnd,
                                confirmDismiss: (_) =>
                                    _deleteExpiredRequest(request),
                                onDismissed: (_) {
                                  setState(() {
                                    _pendingRequests.removeWhere(
                                      (item) => identical(item, request),
                                    );
                                  });
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('已删除过期申请'),
                                      duration: Duration(seconds: 2),
                                    ),
                                  );
                                },
                                background: Container(
                                  color: palette.dangerFg,
                                  alignment: Alignment.centerLeft,
                                  padding: const EdgeInsets.only(left: 22),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.delete_outline_rounded,
                                        color: Colors.white,
                                      ),
                                      SizedBox(width: 6),
                                      Text(
                                        '删除',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                child: _buildRequestItem(request, palette),
                              )
                            : _buildRequestItem(request, palette),
                        if (index < _pendingRequests.length - 1)
                          Divider(
                            height: 1,
                            indent: 78,
                            endIndent: 16,
                            color: palette.divider,
                          ),
                      ],
                    );
                  }),
                ),
        ),
      ],
    );
  }

  Widget _buildRecentFriendsSection(JadeGlassPalette palette) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final recent = _recentFriends.where((item) => item.isRecentAt(now)).toList()
      ..sort((a, b) => b.addTime!.compareTo(a.addTime!));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 2, 8, 9),
          child: Text(
            '最近消息',
            style: TextStyle(
              color: palette.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        JadeGlassCard(
          key: const ValueKey('recent_friends_card'),
          radius: 20,
          child: recent.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 26,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: palette.tealTileBg,
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.history_rounded,
                          size: 22,
                          color: palette.tealIcon,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '最近三天没有好友申请消息',
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 13.5,
                        ),
                      ),
                    ],
                  ),
                )
              : Column(
                  children: List.generate(recent.length, (index) {
                    return Column(
                      children: [
                        _buildFriendItem(recent[index], palette),
                        if (index < recent.length - 1)
                          Divider(
                            height: 1,
                            indent: 76,
                            endIndent: 16,
                            color: palette.divider,
                          ),
                      ],
                    );
                  }),
                ),
        ),
      ],
    );
  }

  Widget _buildRequestItem(
    FriendRequestModel request,
    JadeGlassPalette palette,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 15, 14, 15),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildCounterpartAvatar(
            userName: request.userName ?? '',
            avatarName: request.avatar ?? '',
            avatarVersion: request.avatarVersion,
            radius: 25,
            palette: palette,
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  request.nickName ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  request.verificationMessage?.trim().isNotEmpty == true
                      ? '${request.isIncoming ? '' : '我：'}${request.verificationMessage!}'
                      : request.isIncoming
                      ? '申请添加你为好友'
                      : '已发送好友申请',
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 13,
                    height: 1.35,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                Text(
                  _formatTime(request.requestTime ?? DateTime.now()),
                  style: TextStyle(
                    color: palette.textSecondary.withValues(alpha: 0.78),
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          _buildRequestAction(request, palette),
        ],
      ),
    );
  }

  Widget _buildRequestAction(
    FriendRequestModel request,
    JadeGlassPalette palette,
  ) {
    if (!request.canRespond) {
      final (label, fg, bg) = switch (request.status) {
        RequestStatus.rejected => (
          '已拒绝',
          palette.isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309),
          palette.isDark ? const Color(0x28F59E0B) : const Color(0xFFFEF3C7),
        ),
        RequestStatus.expired => (
          '已过期',
          palette.textSecondary,
          palette.slateTileBg,
        ),
        RequestStatus.accepted => (
          '已添加',
          palette.accentIcon,
          palette.emeraldTileBg,
        ),
        _ => (
          '待验证',
          palette.slateIcon,
          palette.slateTileBg,
        ),
      };
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: fg,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }
    return SizedBox(
      width: 68,
      child: Column(
        children: [
          SizedBox(
            width: 68,
            height: 34,
            child: ElevatedButton(
              onPressed: () => _handleAccept(request),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: Colors.white,
                elevation: 0,
                padding: EdgeInsets.zero,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                '同意',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: 68,
            height: 34,
            child: OutlinedButton(
              onPressed: () => _handleReject(request),
              style: OutlinedButton.styleFrom(
                foregroundColor: palette.textSecondary,
                backgroundColor: palette.slateTileBg.withValues(alpha: 0.45),
                padding: EdgeInsets.zero,
                side: BorderSide(color: palette.divider),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                '拒绝',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFriendItem(
    RecentFriendModel friend,
    JadeGlassPalette palette,
  ) {
    final eventTime = DateTime.fromMillisecondsSinceEpoch(friend.addTime!);
    final isAccepted = friend.status == RequestStatus.accepted;
    final statusText = isAccepted ? '已添加' : '已拒绝';
    final statusFg = isAccepted
        ? palette.accentIcon
        : (palette.isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309));
    final statusBg = isAccepted
        ? palette.emeraldTileBg
        : (palette.isDark ? const Color(0x28F59E0B) : const Color(0xFFFEF3C7));
    final description = switch ((friend.status, friend.direction)) {
      (RequestStatus.rejected, FriendRequestDirection.outgoing) =>
        '对方拒绝了你的好友申请',
      (RequestStatus.rejected, FriendRequestDirection.incoming) =>
        '你已拒绝对方的好友申请',
      (RequestStatus.accepted, FriendRequestDirection.outgoing) =>
        '对方已同意你的好友申请',
      _ => '你已同意对方的好友申请',
    };

    return Material(
      color: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 82),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              _buildCounterpartAvatar(
                userName: friend.userName ?? '',
                avatarName: friend.avatar ?? '',
                avatarVersion: friend.avatarVersion,
                radius: 24,
                palette: palette,
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      friend.nickName ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 12.5,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                children: [
                  SizedBox(
                    width: 60,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: statusBg,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6.5),
                        child: Text(
                          statusText,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: statusFg,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _formatTime(eventTime),
                    maxLines: 1,
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _handleAccept(FriendRequestModel request) async {
    final requestId = request.requestId;
    final userName = GlobalUtil().userName?.trim() ?? '';
    if (requestId == null || userName.isEmpty || !request.canRespond) return;
    try {
      final response = await handleFriendRequestApi(requestId, 1, userName);
      if (response['code'] != 100) throw Exception('申请已失效');
      if (GlobalUtil().userName != userName) return;
      _cacheAcceptedFriendMessages(response, request, userName);
      await _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('已同意 ${request.nickName} 的好友申请'),
          backgroundColor: AppColors.primary,
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (error) {
      await _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('处理失败：$error')));
    }
  }

  void _cacheAcceptedFriendMessages(
    Map<String, dynamic> response,
    FriendRequestModel request,
    String currentUserName,
  ) {
    final counterpart = (request.userName ?? request.fromUserId ?? '').trim();
    if (counterpart.isEmpty) return;

    final accepted = response['request'];
    if (accepted is Map) GlobalUtil().beginFriendship(counterpart, accepted);

    void cacheMessage(dynamic rawMessage, {required bool fallbackIsMe}) {
      if (rawMessage is! Map) return;
      final data = Map<String, dynamic>.from(rawMessage);
      final msgId = int.tryParse(data['msgId']?.toString() ?? '');
      final timestamp =
          int.tryParse(data['sendTime']?.toString() ?? '') ??
          DateTime.now().millisecondsSinceEpoch;
      if (msgId == null || msgId <= 0) return;
      final senderId = data['sendUserId']?.toString().trim();
      GlobalUtil().addMessage(
        counterpart,
        Message(
          msgId: msgId,
          content: data['msgContent']?.toString() ?? '',
          isMe: senderId?.isNotEmpty == true
              ? senderId == currentUserName
              : fallbackIsMe,
          time: GlobalUtil.formatChatTimestamp(timestamp),
          isRead: fallbackIsMe,
          conversationId:
              data['sessionId']?.toString() ??
              GlobalUtil.generateSessionId(currentUserName, counterpart),
          status: fallbackIsMe ? MessageStatus.sent : MessageStatus.read,
          senderId: senderId?.isNotEmpty == true
              ? senderId
              : (fallbackIsMe ? currentUserName : counterpart),
          timestamp: timestamp,
          isFriendVerification: isFriendVerificationExtendInfo(
            data['extendInfo'],
          ),
        ),
      );
    }

    cacheMessage(response['verificationMessage'], fallbackIsMe: false);
    cacheMessage(response['greeting'], fallbackIsMe: true);
  }

  Future<bool> _deleteExpiredRequest(FriendRequestModel request) async {
    if (request.status != RequestStatus.expired) return false;
    final customDelete = widget.deleteExpiredRequest;
    if (customDelete != null) return customDelete(request);
    final requestId = request.requestId;
    final userName = GlobalUtil().userName?.trim() ?? '';
    if (requestId == null || userName.isEmpty) return false;
    try {
      final response = await handleFriendRequestApi(requestId, 5, userName);
      if (response['code'] == 100) return true;
      throw Exception('申请状态已发生变化');
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('删除失败：$error'),
            duration: const Duration(seconds: 2),
          ),
        );
      }
      return false;
    }
  }

  Future<void> _handleReject(FriendRequestModel request) async {
    final requestId = request.requestId;
    final userName = GlobalUtil().userName?.trim() ?? '';
    if (requestId == null || userName.isEmpty || !request.canRespond) return;
    try {
      final response = await handleFriendRequestApi(requestId, 2, userName);
      if (response['code'] != 100) throw Exception('申请已失效');
      await _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('已拒绝 ${request.nickName} 的好友申请'),
          backgroundColor: Colors.orange,
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (error) {
      await _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('处理失败：$error')));
    }
  }

  String _formatTime(DateTime time) {
    final now = DateTime.now();
    final difference = now.difference(time);

    if (difference.inMinutes < 1) {
      return '刚刚';
    } else if (difference.inMinutes < 60) {
      return '${difference.inMinutes}分钟前';
    } else if (difference.inHours < 24) {
      return '${difference.inHours}小时前';
    } else if (difference.inDays < 7) {
      return '${difference.inDays}天前';
    } else {
      return '${time.year}-${time.month.toString().padLeft(2, '0')}-${time.day.toString().padLeft(2, '0')}';
    }
  }
}

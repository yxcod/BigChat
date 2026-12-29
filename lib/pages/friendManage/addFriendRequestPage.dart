import 'package:flutter/material.dart';

import '../../api/getFriendRequestsAPI.dart';
import '../../shared/widgets/jade_glass_scaffold.dart';
import '../../shared/widgets/user_avatar.dart';
import '../../utils/gloabl.dart';

class AddFriendRequestPage extends StatefulWidget {
  final Map<String, dynamic> targetUser;

  const AddFriendRequestPage({super.key, required this.targetUser});

  @override
  _AddFriendRequestPageState createState() => _AddFriendRequestPageState();
}

class _AddFriendRequestPageState extends State<AddFriendRequestPage> {
  final TextEditingController _requestController = TextEditingController();
  final FocusNode _requestFocusNode = FocusNode();
  Animation<double>? _routeAnimation;
  bool _initialFocusScheduled = false;
  bool _isSending = false;

  @override
  void initState() {
    super.initState();
    _requestController.text = '你好，我想加你为好友';
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialFocusScheduled) return;
    _initialFocusScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scheduleFocusAfterTransition();
    });
  }

  void _scheduleFocusAfterTransition() {
    final route = ModalRoute.of(context);
    if (route == null) {
      _requestFocusNode.requestFocus();
      return;
    }
    if (route.offstage) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scheduleFocusAfterTransition();
      });
      return;
    }
    final animation = route.animation;
    if (animation == null || animation.status == AnimationStatus.completed) {
      _requestFocusNode.requestFocus();
      return;
    }
    _routeAnimation = animation;
    animation.addStatusListener(_handleRouteAnimationStatus);
  }

  void _handleRouteAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _routeAnimation?.removeStatusListener(_handleRouteAnimationStatus);
      _routeAnimation = null;
      if (mounted) _requestFocusNode.requestFocus();
    }
  }

  @override
  void dispose() {
    _routeAnimation?.removeStatusListener(_handleRouteAnimationStatus);
    _requestController.dispose();
    _requestFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return JadeGlassPageScaffold(
      title: '添加好友',
      body: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: EdgeInsets.fromLTRB(
          12,
          8,
          12,
          MediaQuery.paddingOf(context).bottom + 28,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildTargetUserInfo(palette),
            const SizedBox(height: 18),
            _buildRequestMessageSection(palette),
            const SizedBox(height: 22),
            _buildSendButton(),
          ],
        ),
      ),
    );
  }

  Widget _buildTargetUserInfo(JadeGlassPalette palette) {
    final avatarUrl = widget.targetUser['avatar']?.toString() ?? '';
    final region = widget.targetUser['region']?.toString().trim() ?? '';
    return JadeGlassCard(
      radius: 20,
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: const Color(0xFF10B981).withValues(alpha: 0.35),
                width: 1.5,
              ),
            ),
            child: UserAvatar(imageUrl: avatarUrl, radius: 28),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.targetUser['nickname']?.toString().isNotEmpty == true
                      ? widget.targetUser['nickname'].toString()
                      : '未知用户',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '手机号：${widget.targetUser['phone'] ?? 'unknown'}',
                  style: TextStyle(
                    fontSize: 13,
                    color: palette.textSecondary,
                  ),
                ),
                if (region.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    '地区：$region',
                    style: TextStyle(
                      fontSize: 13,
                      color: palette.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRequestMessageSection(JadeGlassPalette palette) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 2, 8, 9),
          child: Text(
            '验证消息',
            style: TextStyle(
              color: palette.textSecondary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        JadeGlassCard(
          radius: 20,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 124,
                child: TextField(
                  controller: _requestController,
                  focusNode: _requestFocusNode,
                  maxLines: null,
                  maxLength: 200,
                  expands: true,
                  textAlignVertical: TextAlignVertical.top,
                  onChanged: (_) => setState(() {}),
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 15.5,
                    height: 1.5,
                  ),
                  decoration: InputDecoration(
                    hintText: '请输入验证消息，让对方知道你是谁...',
                    hintStyle: TextStyle(color: palette.textSecondary),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                    counterText: '',
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: palette.softChipBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${_requestController.text.length}/200',
                    style: TextStyle(
                      fontSize: 12,
                      color: palette.textSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSendButton() {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0xFF07C160), Color(0xFF10B981)],
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Color(0x3307C160),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: FilledButton(
        onPressed: _isSending ? null : _sendFriendRequest,
        style: FilledButton.styleFrom(
          minimumSize: const Size(double.infinity, 52),
          backgroundColor: Colors.transparent,
          disabledBackgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
        child: _isSending
            ? const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  ),
                  SizedBox(width: 8),
                  Text('发送中...'),
                ],
              )
            : const Text(
                '发送添加好友请求',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.4,
                ),
              ),
      ),
    );
  }

  Future<void> _sendFriendRequest() async {
    final message = _requestController.text.trim();

    if (message.isEmpty) {
      _showSnackBar('请输入验证消息', Colors.orange);
      return;
    }

    if (message.length < 2) {
      _showSnackBar('验证消息太短，请输入更多信息', Colors.orange);
      return;
    }

    setState(() => _isSending = true);

    final currentUserName = GlobalUtil().userName;
    final targetUserName = widget.targetUser['phone'];

    if (currentUserName == null || currentUserName.isEmpty) {
      setState(() => _isSending = false);
      _showSnackBar('当前用户信息缺失', Colors.red);
      return;
    }

    if (targetUserName == null || targetUserName.isEmpty) {
      setState(() => _isSending = false);
      _showSnackBar('目标用户信息缺失', Colors.red);
      return;
    }

    try {
      await sendFriendRequestApi(currentUserName, targetUserName, message);
      if (!mounted) return;
      setState(() => _isSending = false);
      _showSnackBar('好友请求已发送', const Color(0xFF10B981));
      Navigator.pop(context);
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSending = false);
      final failureMessage = error
          .toString()
          .replaceFirst(RegExp(r'^Exception:\s*'), '')
          .trim();
      _showSnackBar(
        failureMessage.isEmpty ? '发送好友请求失败' : failureMessage,
        Colors.red,
      );
      debugPrint('发送好友请求失败: $error');
    }
  }

  void _showSnackBar(String message, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: color,
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }
}

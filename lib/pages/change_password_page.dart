import 'package:flutter/material.dart';

import '../api/getInfoAPI.dart';
import '../core/notifications/push_notification_service.dart';
import '../shared/widgets/jade_glass_scaffold.dart';
import '../utils/WebSocketManager.dart';
import '../utils/gloabl.dart';
import '../utils/storageUtil.dart';

/// Allows the password request to be replaced in widget tests.
typedef PasswordChanger =
    Future<int> Function(
      String userName,
      String oldPassword,
      String newPassword,
    );

class ChangePasswordPage extends StatefulWidget {
  const ChangePasswordPage({
    super.key,
    this.passwordChanger,
    this.logoutHandler,
  });

  final PasswordChanger? passwordChanger;
  final Future<void> Function()? logoutHandler;

  @override
  State<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends State<ChangePasswordPage> {
  final _currentPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _currentPasswordFocusNode = FocusNode();

  bool _isSubmitting = false;

  @override
  void dispose() {
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    _currentPasswordFocusNode.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;

    final currentPassword = _currentPasswordController.text;
    final newPassword = _newPasswordController.text;
    final confirmPassword = _confirmPasswordController.text;

    if (currentPassword.isEmpty) {
      _showMessage('请输入当前密码');
      return;
    }
    if (newPassword.isEmpty) {
      _showMessage('请输入新密码');
      return;
    }
    if (newPassword.length < 6) {
      _showMessage('新密码长度不能少于6位');
      return;
    }
    if (newPassword != confirmPassword) {
      _showMessage('两次输入的密码不一致');
      return;
    }

    final userName = GlobalUtil().userName ?? '';
    if (userName.isEmpty) {
      _showMessage('无法获取当前用户信息');
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final changer = widget.passwordChanger ?? changePasswordApi;
      final code = await changer(userName, currentPassword, newPassword);
      if (!mounted) return;

      if (code != 100) {
        _showMessage('密码修改失败，请检查当前密码是否正确');
        return;
      }

      _showMessage('密码修改成功，即将退出登录');
      await Future<void>.delayed(const Duration(seconds: 1));
      if (!mounted) return;
      await _logout();
    } catch (error) {
      debugPrint('修改密码失败：$error');
      if (mounted) _showMessage('密码修改失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _logout() async {
    if (widget.logoutHandler != null) {
      await widget.logoutHandler!();
      return;
    }

    WebSocketManager().disconnect();
    await PushNotificationService.instance.unregisterCurrentUser();
    final globalUtil = GlobalUtil();
    await globalUtil.flushChatRecordsToLocal();
    globalUtil.resetSessionState();
    await StorageUtil.logout();
    if (!mounted) return;
    Navigator.pushNamedAndRemoveUntil(context, '/login', (_) => false);
  }

  Widget _passwordField({
    required Key key,
    required TextEditingController controller,
    required String hintText,
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required JadeGlassPalette palette,
    FocusNode? focusNode,
    TextInputAction textInputAction = TextInputAction.next,
    VoidCallback? onSubmitted,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Row(
        children: [
          JadeGlassIconBox(
            icon: icon,
            background: iconBg,
            color: iconColor,
            size: 36,
            iconSize: 18,
            radius: 11,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              key: key,
              controller: controller,
              focusNode: focusNode,
              autofocus: focusNode != null,
              obscureText: true,
              enableSuggestions: false,
              autocorrect: false,
              textInputAction: textInputAction,
              onSubmitted: (_) => onSubmitted?.call(),
              decoration: InputDecoration(
                hintText: hintText,
                hintStyle: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 15.5,
                ),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
              style: TextStyle(color: palette.textPrimary, fontSize: 16),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return JadeGlassPageScaffold(
      title: '修改密码',
      leading: TextButton(
        onPressed: _isSubmitting ? null : () => Navigator.pop(context),
        style: TextButton.styleFrom(
          foregroundColor: palette.textPrimary,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          minimumSize: const Size(48, 36),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: Text(
          '取消',
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: 15.5,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
      trailing: SizedBox(
        height: 34,
        child: FilledButton(
          key: const Key('change_password_complete_button'),
          onPressed: _isSubmitting ? null : _submit,
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF10B981),
            foregroundColor: Colors.white,
            minimumSize: const Size(58, 34),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(17),
            ),
          ),
          child: _isSubmitting
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text(
                  '完成',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
        ),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          12,
          10,
          12,
          MediaQuery.paddingOf(context).bottom + 24,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 2, 8, 8),
              child: Text(
                '账号安全',
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            JadeGlassCard(
              radius: 20,
              child: Column(
                children: [
                  _passwordField(
                    key: const Key('current_password_field'),
                    controller: _currentPasswordController,
                    focusNode: _currentPasswordFocusNode,
                    hintText: '请输入当前密码',
                    icon: Icons.lock_outline_rounded,
                    iconBg: palette.emeraldTileBg,
                    iconColor: palette.accentIcon,
                    palette: palette,
                  ),
                  Divider(
                    height: 1,
                    indent: 62,
                    endIndent: 16,
                    color: palette.divider,
                  ),
                  _passwordField(
                    key: const Key('new_password_field'),
                    controller: _newPasswordController,
                    hintText: '请输入新密码（不少于6位）',
                    icon: Icons.vpn_key_outlined,
                    iconBg: palette.tealTileBg,
                    iconColor: palette.tealIcon,
                    palette: palette,
                  ),
                  Divider(
                    height: 1,
                    indent: 62,
                    endIndent: 16,
                    color: palette.divider,
                  ),
                  _passwordField(
                    key: const Key('confirm_password_field'),
                    controller: _confirmPasswordController,
                    hintText: '请再次输入新密码',
                    icon: Icons.verified_user_outlined,
                    iconBg: palette.jadeTileBg,
                    iconColor: palette.jadeIcon,
                    palette: palette,
                    textInputAction: TextInputAction.done,
                    onSubmitted: _submit,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
              child: Text(
                '密码修改成功后，需要使用新密码重新登录。',
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 12.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api/getInfoAPI.dart';
import '../../app/theme/app_colors.dart';
import '../../shared/widgets/jade_glass_effects.dart';
import '../../shared/widgets/jade_glass_scaffold.dart';

typedef PasswordResetter =
    Future<int> Function(
      String userName,
      String newPassword,
      String securityCode,
    );

class ForgotPasswordPage extends StatefulWidget {
  const ForgotPasswordPage({
    super.key,
    this.passwordResetter,
    this.requestCode,
  });

  final PasswordResetter? passwordResetter;
  final Future<int> Function(String account)? requestCode;

  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  final _formKey = GlobalKey<FormState>();
  final _accountController = TextEditingController();
  final _securityCodeController = TextEditingController();
  final _newPasswordController = TextEditingController();

  bool _passwordVisible = false;
  bool _submitting = false;

  bool _requesting = false;
  bool _requested = false;

  Future<void> _getCode() async {
    if (_requesting || _submitting) return;
    final account = _accountController.text.trim();
    if (account.isEmpty) {
      _showMessage('请先输入账号');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _requesting = true);
    try {
      final status = await (widget.requestCode ?? requestRecoveryCodeApi)(
        account,
      );
      if (!mounted || account != _accountController.text.trim()) return;
      setState(() => _requested = status == 100);
      if (status != 100) _showMessage(_errorMessage(status));
    } catch (_) {
      if (mounted) _showMessage('申请失败，请检查网络连接');
    } finally {
      if (mounted) setState(() => _requesting = false);
    }
  }

  String _errorMessage(int status) => switch (status) {
    102 => '账号不存在或不可用，请检查后重试',
    103 => '安全码错误，请核对后重试',
    104 => '安全码已过期或未申请，请重新获取',
    105 => '安全码错误次数过多，请在本次申请满15分钟后重新获取',
    106 => '请求过于频繁，请稍后再试',
    _ => '操作失败，请重新获取安全码后重试',
  };

  @override
  void dispose() {
    _accountController.dispose();
    _securityCodeController.dispose();
    _newPasswordController.dispose();
    super.dispose();
  }

  String? _validateAccount(String? value) {
    if ((value ?? '').trim().isEmpty) return '请输入账号';
    return null;
  }

  String? _validateSecurityCode(String? value) {
    final input = (value ?? '').trim();
    if (input.isEmpty) return '请输入安全码';
    if (input.length != 4) return '请输入4位安全码';
    return null;
  }

  String? _validateNewPassword(String? value) {
    if (value == null || value.isEmpty) return '请输入新的密码';
    if (value.length < 6) return '新密码长度不能少于6位';
    return null;
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (_requesting ||
        _submitting ||
        !(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    setState(() => _submitting = true);
    try {
      final resetter = widget.passwordResetter ?? resetPasswordApi;
      final code = await resetter(
        _accountController.text.trim(),
        _newPasswordController.text,
        _securityCodeController.text,
      );
      if (!mounted) return;

      if (code == 100) {
        Navigator.pop(context, true);
      } else {
        if (code == 104 || code == 105 || code == 101) {
          setState(() => _requested = false);
          _securityCodeController.clear();
        }
        _showMessage(_errorMessage(code));
      }
    } catch (_) {
      if (mounted) _showMessage('密码修改失败，请检查网络连接');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
      );
  }

  void _close() {
    if (Navigator.of(context).canPop()) {
      Navigator.pop(context, false);
    } else {
      Navigator.pushReplacementNamed(context, '/login');
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final overlayStyle = palette.isDark
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: palette.pageBg,
      ),
      child: Scaffold(
        backgroundColor: palette.pageBg,
        body: Stack(
          children: [
            Positioned.fill(child: JadeAmbientBackdrop(palette: palette)),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(22, 10, 22, 24),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: (constraints.maxHeight - 34).clamp(0, 9999),
                    ),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: palette.glassCardBg,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: palette.glassCardBorder,
                                  width: 1,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: palette.glassShadow,
                                    blurRadius: 12,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: IconButton(
                                key: const Key('forgot_password_back_button'),
                                onPressed: _submitting ? null : _close,
                                padding: EdgeInsets.zero,
                                iconSize: 24,
                                color: palette.textPrimary,
                                icon: const Icon(Icons.chevron_left_rounded),
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),
                          const _RecoveryBrandMark(),
                          const SizedBox(height: 20),
                          Text(
                            '找回密码',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontSize: 29,
                              height: 1.15,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.4,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '验证身份后设置新的登录密码',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: palette.textSecondary,
                              fontSize: 14.5,
                            ),
                          ),
                          const SizedBox(height: 30),
                          _buildFormCard(palette),
                          const SizedBox(height: 12),
                          Text(
                            _requested
                                ? '申请已提交，请联系管理员获取安全码。自首次申请起 15 分钟内有效，重复申请不会延长有效期。'
                                : '请先申请，再联系管理员获取 4 位安全码。安全码有效期为 15 分钟。',
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.5,
                              color: _requested
                                  ? palette.accentIcon
                                  : palette.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 26),
                          SizedBox(
                            height: 52,
                            child: ElevatedButton(
                              key: const Key('forgot_password_submit_button'),
                              onPressed: _submitting || _requesting
                                  ? null
                                  : _submit,
                              style: ElevatedButton.styleFrom(
                                elevation: 0,
                                backgroundColor: AppColors.primary,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(18),
                                ),
                              ),
                              child: _submitting
                                  ? const SizedBox.square(
                                      dimension: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.4,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Text(
                                      '确认修改',
                                      style: TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                '想起密码了？',
                                style: TextStyle(
                                  color: palette.textSecondary,
                                  fontSize: 14,
                                ),
                              ),
                              TextButton(
                                key: const Key('forgot_password_login_link'),
                                onPressed: _submitting ? null : _close,
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(0, 40),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                ),
                                child: Text(
                                  '返回登录',
                                  style: TextStyle(
                                    color: palette.accentIcon,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFormCard(JadeGlassPalette palette) {
    return Container(
      key: const Key('forgot_password_form_card'),
      decoration: BoxDecoration(
        color: palette.glassCardBg,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: palette.glassCardBorder, width: 1),
        boxShadow: [
          BoxShadow(
            color: palette.glassShadow,
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          _RecoveryField(
            key: const Key('forgot_password_account_field'),
            controller: _accountController,
            label: '账号',
            hint: '请输入账号',
            icon: Icons.person_outline_rounded,
            validator: _validateAccount,
            onChanged: (_) {
              _securityCodeController.clear();
              if (_requested) setState(() => _requested = false);
            },
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.username],
          ),
          _RecoveryDivider(color: palette.divider),
          _RecoveryField(
            key: const Key('forgot_password_security_code_field'),
            controller: _securityCodeController,
            label: '安全码',
            hint: '4位数字',
            suffix: TextButton(
              key: const Key('request_recovery_code'),
              style: TextButton.styleFrom(
                foregroundColor: palette.accentIcon,
              ),
              onPressed: _requesting || _submitting ? null : _getCode,
              child: Text(
                _requesting
                    ? '申请中…'
                    : _requested
                    ? '重新获取'
                    : '获取安全码',
              ),
            ),
            icon: Icons.verified_user_outlined,
            validator: _validateSecurityCode,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.next,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(4),
            ],
          ),
          _RecoveryDivider(color: palette.divider),
          _RecoveryField(
            key: const Key('forgot_password_new_password_field'),
            controller: _newPasswordController,
            label: '新的密码',
            hint: '至少 6 位字符',
            icon: Icons.lock_outline_rounded,
            validator: _validateNewPassword,
            obscureText: !_passwordVisible,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.newPassword],
            onFieldSubmitted: (_) => _submit(),
            suffix: IconButton(
              onPressed: () =>
                  setState(() => _passwordVisible = !_passwordVisible),
              color: palette.textSecondary,
              icon: Icon(
                _passwordVisible
                    ? Icons.visibility_rounded
                    : Icons.visibility_off_rounded,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RecoveryBrandMark extends StatelessWidget {
  const _RecoveryBrandMark();

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return Center(
      child: Container(
        width: 78,
        height: 78,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF07C160), Color(0xFF10B981)],
          ),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: palette.glassCardBorder, width: 1.5),
          boxShadow: const [
            BoxShadow(
              color: Color(0x3307C160),
              blurRadius: 22,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: const Icon(
          Icons.lock_reset_rounded,
          color: Colors.white,
          size: 42,
        ),
      ),
    );
  }
}

class _RecoveryField extends StatelessWidget {
  const _RecoveryField({
    super.key,
    required this.controller,
    required this.label,
    required this.hint,
    required this.icon,
    required this.validator,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.inputFormatters,
    this.obscureText = false,
    this.suffix,
    this.onFieldSubmitted,
    this.onChanged,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final IconData icon;
  final FormFieldValidator<String> validator;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final List<TextInputFormatter>? inputFormatters;
  final bool obscureText;
  final Widget? suffix;
  final ValueChanged<String>? onFieldSubmitted;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      autofillHints: autofillHints,
      inputFormatters: inputFormatters,
      obscureText: obscureText,
      validator: validator,
      onFieldSubmitted: onFieldSubmitted,
      onChanged: onChanged,
      style: TextStyle(color: palette.textPrimary, fontSize: 16),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        floatingLabelBehavior: FloatingLabelBehavior.always,
        labelStyle: TextStyle(
          color: palette.textPrimary,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
        hintStyle: TextStyle(color: palette.textSecondary, fontSize: 14),
        prefixIcon: Icon(icon, color: palette.accentIcon, size: 22),
        suffixIcon: suffix,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        errorBorder: InputBorder.none,
        focusedErrorBorder: InputBorder.none,
        contentPadding: const EdgeInsets.fromLTRB(0, 20, 14, 13),
      ),
    );
  }
}

class _RecoveryDivider extends StatelessWidget {
  const _RecoveryDivider({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 1,
      thickness: 1,
      indent: 56,
      endIndent: 16,
      color: color,
    );
  }
}

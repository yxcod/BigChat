import '../../features/account/application/safety_mode.dart';
import 'dart:async';
import '../../features/drive/drive.dart' show receiveVault;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme/app_effects_controller.dart';
import '../../shared/widgets/jade_glass_effects.dart';
import '../../shared/widgets/jade_glass_scaffold.dart';
import '../../shared/widgets/user_agreement_dialog.dart';
import '../../utils/WebSocketManager.dart';
import '../../utils/gloabl.dart';
import '../../features/privacy/application/privacy_settings_service.dart';
import '../../features/groups/application/group_notification_settings_service.dart';
import '../../utils/http.dart';
import '../../utils/storageUtil.dart';
import '../../core/notifications/push_notification_service.dart';
import 'forgot_password_page.dart';

typedef LoginHandler =
    Future<dynamic> Function(String userName, String password);

void main() {
  runApp(const MaterialApp(home: BigchatLoginPage()));
}

class BigchatLoginPage extends StatefulWidget {
  const BigchatLoginPage({super.key, this.loginHandler});

  final LoginHandler? loginHandler;

  @override
  State<BigchatLoginPage> createState() => _BigchatLoginPageState();
}

class _BigchatLoginPageState extends State<BigchatLoginPage> {
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isPasswordVisible = false;
  bool _isLoading = false;
  bool _agreementAccepted = false;
  bool _showConsentError = false;

  @override
  void dispose() {
    _phoneController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<dynamic> _requestLogin(String userName, String password) async {
    try {
      final response = await HttpUtil().post(
        '/api/user/login',
        data: {'userName': userName, 'password': password},
      );
      return response.data;
    } on DioException catch (error) {
      debugPrint('登录请求失败：${error.error}');
      throw Exception(error.error);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
      );
  }

  void _initializeWebSocket() {
    final userName = GlobalUtil().userName;
    if (userName == null) {
      debugPrint('ERROR: 无法建立WebSocket连接，用户名为空');
      return;
    }
    WebSocketManager().connect(GlobalUtil().getChatWebSocketURL(userName));
  }

  Future<void> _login({bool pair=false}) async {
    FocusScope.of(context).unfocus();
    if (_isLoading) return;

    final phone = _phoneController.text.trim();
    final password = _passwordController.text;
    if (phone.isEmpty || password.isEmpty) {
      _showMessage('请输入账号和密码');
      return;
    }
    if (!_agreementAccepted) {
      setState(() => _showConsentError = true);
      return;
    }

    setState(() => _isLoading = true);
    try {
      if(pair && !await receiveVault(context,phone,password))return;
      if(!mounted)return;
      final handler = widget.loginHandler ?? _requestLogin;
      final loginData = await handler(phone, password);
      if (!mounted) return;

      final token = loginData is Map ? loginData['token'] as String? : null;
      final code = loginData is Map ? loginData['code'] as int? : null;
      debugPrint('状态码：$code');

      if (loginData is Map && (loginData['safety'] is Map || code == 107)) {
        await SafetyMode.apply(
          code == 107 ? loginData : loginData['safety'] as Map,
        );
        if (!mounted) return;
      }
      if (code == 107) {
        _showMessage('安全模式已开启，暂时无法登录');
        return;
      }
      if (code == 100) {
        if (token == null || token.trim().isEmpty) {
          throw Exception('服务器未返回有效登录令牌');
        }
        GlobalUtil().userName = phone;
        GlobalUtil().isLoading = true;
        GlobalUtil().token = token;
        await StorageUtil.saveAuthenticatedSession(
          userName: phone,
          token: token,
        );
        await PrivacySettingsService.instance.load(ownerId: phone);
        await GroupNotificationSettingsService.instance.load(ownerId: phone);
        await AppEffectsController.instance.load(ownerId: phone);
        if (!mounted) return;
        _initializeWebSocket();
        unawaited(PushNotificationService.instance.initialize());
        Navigator.pushNamedAndRemoveUntil(
          context,
          '/mainWidget',
          (route) => false,
        );
      } else if (code == 101) {
        _showMessage('密码错误');
      } else if (code == 102) {
        _showMessage('用户不存在');
      } else {
        _showMessage('登录失败，请稍后重试');
      }
    } catch (error) {
      debugPrint('登录异常：$error');
      if (mounted) _showMessage('登录失败，请检查网络连接');
    } finally {
      if (mounted) setState(() => _isLoading = false);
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
                  padding: const EdgeInsets.fromLTRB(22, 36, 22, 24),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: (constraints.maxHeight - 60).clamp(0, 9999),
                    ),
                    child: AutofillGroup(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: palette.glassCardBg,
                                borderRadius: BorderRadius.circular(27),
                                border: Border.all(
                                  color: palette.glassCardBorder,
                                  width: 1.5,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: palette.glassShadow,
                                    blurRadius: 22,
                                    offset: const Offset(0, 8),
                                  ),
                                ],
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(23),
                                child: Image.asset(
                                  'assets/images/app_icon.png',
                                  key: const Key('login_app_icon'),
                                  width: 82,
                                  height: 82,
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),
                          Text(
                            '全信',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontSize: 31,
                              height: 1.15,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.8,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '全信，让你的信息更安全',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: palette.textSecondary,
                              fontSize: 13.5,
                              letterSpacing: 0.3,
                            ),
                          ),
                          const SizedBox(height: 30),
                          _buildLoginCard(palette),
                          const SizedBox(height: 22),
                          JadePrimaryButton(
                            key: const Key('login_submit_button'),
                            height: 52,
                            borderRadius: 18,
                            loading: _isLoading,
                            onPressed: _isLoading ? null : _login,
                            child: const Text(
                              '登录',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              TextButton(
                                key: const Key('login_forgot_password_button'),
                                style: TextButton.styleFrom(
                                  foregroundColor: palette.accentIcon,
                                ),
                                onPressed: () async {
                                  final changed = await Navigator.of(context)
                                      .push<bool>(
                                        MaterialPageRoute(
                                          builder: (_) =>
                                              const ForgotPasswordPage(),
                                        ),
                                      );
                                  if (!context.mounted || changed != true) {
                                    return;
                                  }
                                  _showMessage('密码修改成功，请使用新密码登录');
                                },
                                child: const Text('忘记密码'),
                              ),
                              TextButton(
                                key: const Key('login_register_button'),
                                style: TextButton.styleFrom(
                                  foregroundColor: palette.accentIcon,
                                ),
                                onPressed: () => Navigator.pushNamed(
                                  context,
                                  '/registerPage',
                                ),
                                child: const Text('注册账号'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          _buildAgreement(),
                          const SizedBox(height: 20),
                          _buildSafeTransferEntry(palette),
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

  Widget _buildLoginCard(JadeGlassPalette palette) {
    return Container(
      key: const Key('login_form_card'),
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
          _LoginField(
            key: const Key('login_account_field'),
            controller: _phoneController,
            label: '账号',
            hint: '请输入账号',
            icon: Icons.person_outline_rounded,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.username],
          ),
          Divider(
            height: 1,
            thickness: 1,
            indent: 56,
            endIndent: 16,
            color: palette.divider,
          ),
          _LoginField(
            key: const Key('login_password_field'),
            controller: _passwordController,
            label: '密码',
            hint: '请输入密码',
            icon: Icons.lock_outline_rounded,
            obscureText: !_isPasswordVisible,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.password],
            onFieldSubmitted: (_) => _login(),
            suffix: IconButton(
              onPressed: () =>
                  setState(() => _isPasswordVisible = !_isPasswordVisible),
              color: palette.textSecondary,
              icon: Icon(
                _isPasswordVisible
                    ? Icons.visibility_rounded
                    : Icons.visibility_off_rounded,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSafeTransferEntry(JadeGlassPalette palette) {
    return Container(
      decoration: BoxDecoration(
        color: palette.glassCardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.softChipBorder, width: 1),
        boxShadow: [
          BoxShadow(
            color: palette.glassShadow,
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: _isLoading ? null : () => _login(pair: true),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                JadeGlassIconBox(
                  icon: Icons.qr_code_scanner_rounded,
                  background: palette.softChipBg,
                  color: palette.accentIcon,
                  size: 36,
                  iconSize: 19,
                  radius: 11,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '从旧设备安全换机',
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '扫码迁移隐私保险箱与加密凭证',
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: palette.accentIcon,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAgreement() => AgreementConsent(
    prefix: 'login',
    accepted: _agreementAccepted,
    showError: _showConsentError,
    onChanged: (value) => setState(() {
      _agreementAccepted = value;
      _showConsentError = false;
    }),
  );
}

class _LoginField extends StatelessWidget {
  const _LoginField({
    super.key,
    required this.controller,
    required this.label,
    required this.hint,
    required this.icon,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.obscureText = false,
    this.suffix,
    this.onFieldSubmitted,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final IconData icon;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final bool obscureText;
  final Widget? suffix;
  final ValueChanged<String>? onFieldSubmitted;

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      autofillHints: autofillHints,
      obscureText: obscureText,
      onSubmitted: onFieldSubmitted,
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
        contentPadding: const EdgeInsets.fromLTRB(0, 20, 14, 13),
      ),
    );
  }
}

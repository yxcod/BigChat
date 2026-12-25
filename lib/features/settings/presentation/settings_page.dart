import 'package:flutter/material.dart';
import '../../../shared/widgets/app_modal.dart';
import '../../../core/notifications/push_notification_service.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme_context.dart';
import '../../../app/theme/app_theme_controller.dart';
import '../../../utils/WebSocketManager.dart';
import '../../../utils/gloabl.dart';
import '../../../utils/storageUtil.dart';
import '../../location/data/app_location_service.dart';
import '../data/app_settings_repository.dart';
import '../domain/app_settings.dart';
import 'notification_settings_page.dart';
import 'theme_settings_page.dart';
import '../../privacy/application/privacy_settings_service.dart';
import '../../privacy/presentation/privacy_settings_page.dart';
import '../../blacklist/presentation/blacklist_page.dart';

typedef ChatBackgroundPicker = Future<String?> Function();
typedef LocationPreferenceHandler = Future<void> Function(bool enabled);

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    this.repository,
    this.pickChatBackground,
    this.themeController,
    this.logoutHandler,
    this.locationPreferenceHandler,
  });

  final AppSettingsRepository? repository;
  final ChatBackgroundPicker? pickChatBackground;
  final AppThemeController? themeController;
  final Future<void> Function()? logoutHandler;
  final LocationPreferenceHandler? locationPreferenceHandler;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final AppSettingsRepository _repository;
  late final AppThemeController _themeController;
  AppSettings _settings = const AppSettings();
  bool _loading = true;
  bool _savingBackground = false;

  @override
  void initState() {
    super.initState();
    _repository =
        widget.repository ??
        AppSettingsRepository(ownerId: GlobalUtil().userName ?? '');
    _themeController = widget.themeController ?? AppThemeController.instance;
    _themeController.addListener(_handleThemeChanged);
    _load();
  }

  @override
  void dispose() {
    _themeController.removeListener(_handleThemeChanged);
    super.dispose();
  }

  void _handleThemeChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    final settings = await _repository.load();
    if (!mounted) return;
    setState(() {
      _settings = settings;
      _loading = false;
    });
  }

  Future<void> _setPrivacyMode(bool value) async {
    if (value && widget.repository == null) {
      final ok = await showAppDialog<bool>(
        context: context,
        builder: (context) => AppDialog(
          title: const Text('开启隐私模式？'),
          content: const _PrivacyExplanation(),
          actions: [
            AppModalAction(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消'),
            ),
            AppModalAction(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('开启'),
            ),
          ],
        ),
      );
      if (!mounted || ok != true) return;
    }
    setState(() => _settings = _settings.copyWith(privacyMode: value));
    if (widget.repository == null) {
      await PrivacySettingsService.instance.setEnabled(value);
    } else {
      await _repository.setPrivacyMode(value);
    }
  }

  Future<void> _setLocationEnabled(bool value) async {
    setState(() => _settings = _settings.copyWith(locationEnabled: value));
    await _repository.setLocationEnabled(value);
    try {
      if (widget.locationPreferenceHandler != null) {
        await widget.locationPreferenceHandler!(value);
      } else {
        await AppLocationService().reconcileServerPreference();
      }
    } catch (_) {
      // The app-level five-minute reconciliation and foreground resume hook
      // retry this operation when the network becomes available again.
    }
  }

  Future<void> _selectChatBackground() async {
    if (_savingBackground) return;
    setState(() => _savingBackground = true);
    try {
      final sourcePath = widget.pickChatBackground != null
          ? await widget.pickChatBackground!()
          : (await ImagePicker().pickImage(
              source: ImageSource.gallery,
              imageQuality: 90,
              maxWidth: 2048,
              maxHeight: 2048,
            ))?.path;
      if (sourcePath == null || sourcePath.isEmpty) return;

      final savedPath = await _repository.importChatBackground(sourcePath);
      if (!mounted) return;
      setState(
        () => _settings = _settings.copyWith(chatBackgroundPath: savedPath),
      );
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('聊天背景已更新'),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('选择聊天背景失败：$error'),
          duration: const Duration(seconds: 2),
        ),
      );
    } finally {
      if (mounted) setState(() => _savingBackground = false);
    }
  }

  Future<void> _confirmLogout() async {
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (context) => AppDialog(
        title: const Text('退出登录'),
        content: const Text('退出后将返回登录页面，本地账号登录状态会被清除。'),
        actions: [
          AppModalAction(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          AppModalAction(
            destructive: true,
            key: const Key('confirm_logout_button'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('退出登录'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    if (widget.logoutHandler != null) {
      await widget.logoutHandler!();
    } else {
      await PushNotificationService.instance.unregisterCurrentUser();
      WebSocketManager().disconnect();
      final global = GlobalUtil();
      await global.flushChatRecordsToLocal();
      global.resetSessionState();
      await StorageUtil.logout();
    }
    if (!mounted) return;
    Navigator.pushNamedAndRemoveUntil(context, '/login', (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.appPageBackground,
      appBar: AppBar(title: const Text('设置')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              children: [
                const SizedBox(height: 12),
                Material(
                  color: context.appSurface,
                  child: Column(
                    children: [
                      _SettingsSwitchTile(
                        key: const Key('privacy_mode_switch'),
                        title: '隐私模式',
                        value: _settings.privacyMode,
                        onChanged: _setPrivacyMode,
                      ),
                      Divider(height: 1, indent: 16, color: context.appDivider),
                      ListTile(
                        key: const Key('privacy_settings_entry'),
                        title: const Text('隐私参数设置'),
                        subtitle: const Text('消息销毁时间与计算器解锁'),
                        trailing: Icon(
                          Icons.chevron_right,
                          color: context.appTextSecondary,
                        ),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const PrivacySettingsPage(),
                          ),
                        ),
                      ),
                      Divider(height: 1, indent: 16, color: context.appDivider),
                      _SettingsSwitchTile(
                        key: const Key('location_enabled_switch'),
                        title: '位置信息',
                        value: _settings.locationEnabled,
                        onChanged: _setLocationEnabled,
                      ),
                      Divider(height: 1, indent: 16, color: context.appDivider),
                      ListTile(
                        key: const Key('theme_settings_entry'),
                        title: const Text('主题设置'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _themeController.isDark ? '深色' : '浅色',
                              style: TextStyle(color: context.appTextSecondary),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              Icons.chevron_right,
                              color: context.appTextSecondary,
                            ),
                          ],
                        ),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                ThemeSettingsPage(controller: _themeController),
                          ),
                        ),
                      ),
                      Divider(height: 1, indent: 16, color: context.appDivider),
                      ListTile(
                        key: const Key('chat_background_settings_entry'),
                        title: const Text('聊天背景设置'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_savingBackground)
                              const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            else
                              Text(
                                _settings.chatBackgroundPath.isEmpty
                                    ? '默认'
                                    : '已设置',
                                style: TextStyle(
                                  color: context.appTextSecondary,
                                ),
                              ),
                            const SizedBox(width: 4),
                            Icon(
                              Icons.chevron_right,
                              color: context.appTextSecondary,
                            ),
                          ],
                        ),
                        onTap: _savingBackground ? null : _selectChatBackground,
                      ),
                      Divider(height: 1, indent: 16, color: context.appDivider),
                      ListTile(
                        key: const Key('notification_settings_entry'),
                        title: const Text('通知'),
                        trailing: Icon(
                          Icons.chevron_right,
                          color: context.appTextSecondary,
                        ),
                        onTap: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => NotificationSettingsPage(
                                repository: _repository,
                              ),
                            ),
                          );
                          await _load();
                        },
                      ),
                      Divider(height: 1, indent: 16, color: context.appDivider),
                      ListTile(
                        key: const Key('blacklist_settings_entry'),
                        title: const Text('黑名单管理'),
                        subtitle: const Text('管理已限制联系的用户'),
                        trailing: Icon(
                          Icons.chevron_right,
                          color: context.appTextSecondary,
                        ),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const BlacklistPage(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Material(
                  color: context.appSurface,
                  child: ListTile(
                    key: const Key('logout_button'),
                    title: const Center(
                      child: Text(
                        '退出登录',
                        style: TextStyle(
                          color: AppColors.danger,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    onTap: _confirmLogout,
                  ),
                ),
                const SizedBox(height: 28),
              ],
            ),
    );
  }
}

class _SettingsSwitchTile extends StatelessWidget {
  const _SettingsSwitchTile({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      title: Text(title),
      value: value,
      activeThumbColor: Colors.white,
      activeTrackColor: AppColors.primary,
      onChanged: onChanged,
    );
  }
}

class _PrivacyExplanation extends StatelessWidget {
  const _PrivacyExplanation();

  @override
  Widget build(BuildContext context) {
    final dark = context.isDarkMode;
    final caption = TextStyle(
      color: dark ? const Color(0xffb8c2c6) : const Color(0xff626b70),
      fontSize: 13,
      height: 1.6,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('再次打开全信时会先显示计算器。\n输入当前时间（24 小时制）解锁。'),
        const SizedBox(height: 16),
        Semantics(
          label: '例如，手机时间为上午九点零五分，输入零九零五。',
          excludeSemantics: true,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: dark ? const Color(0xff203c32) : const Color(0xffeff9f3),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.2,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Column(
                        children: [
                          Text('手机时间', style: caption),
                          const SizedBox(height: 6),
                          SizedBox(
                            height: 32,
                            child: Center(
                              child: Text(
                                '09:05',
                                style: TextStyle(
                                  fontSize: 22,
                                  height: 1.1,
                                  fontWeight: FontWeight.w600,
                                  color: context.appTextPrimary,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
                        child: Icon(
                          Icons.east_rounded,
                          size: 22,
                          color: dark
                              ? const Color(0xff59dfa0)
                              : const Color(0xff07844d),
                        ),
                      ),
                      Column(
                        children: [
                          Text('输入示例', style: caption),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              for (final digit in '0905'.split(''))
                                Container(
                                  width: 24,
                                  height: 32,
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 2,
                                  ),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: context.appSurface,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    digit,
                                    style: TextStyle(
                                      fontSize: 19,
                                      height: 1.1,
                                      fontWeight: FontWeight.w600,
                                      color: dark
                                          ? const Color(0xff59dfa0)
                                          : const Color(0xff07844d),
                                    ),
                                  ),
                                ),
                            ],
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
        const SizedBox(height: 13),
        Text('输错时按 C 清空。\n时间容易猜到，请配合手机锁屏使用。', style: caption),
      ],
    );
  }
}

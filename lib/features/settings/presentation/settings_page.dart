import '../../drive/drive.dart' show DriveLockSettingsPage;
import 'package:flutter_base/features/star_shop/shop.dart';
import 'package:flutter_base/features/star_shop/shop_page.dart';
import 'package:flutter_base/features/star_shop/themed_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../shared/widgets/app_modal.dart';
import '../../../core/config/app_config.dart';
import '../../../core/network/direct_routes.dart';
import '../../../shared/widgets/jade_glass_scaffold.dart';
import '../../../core/notifications/push_notification_service.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/theme/app_effects_controller.dart';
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
    this.effectsController,
    this.logoutHandler,
    this.locationPreferenceHandler,
  });

  final AppSettingsRepository? repository;
  final ChatBackgroundPicker? pickChatBackground;
  final AppThemeController? themeController;
  final AppEffectsController? effectsController;
  final Future<void> Function()? logoutHandler;
  final LocationPreferenceHandler? locationPreferenceHandler;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final AppSettingsRepository _repository;
  late final AppThemeController _themeController;
  late final AppEffectsController _effectsController;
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
    _effectsController =
        widget.effectsController ?? AppEffectsController.instance;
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
    _effectsController.setLocalEnabled(settings.dynamicEffectsEnabled);
    setState(() {
      _settings = settings;
      _loading = false;
    });
  }

  Future<void> _setDynamicEffectsEnabled(bool value) async {
    HapticFeedback.selectionClick();
    setState(() => _settings = _settings.copyWith(dynamicEffectsEnabled: value));
    await _effectsController.setEnabled(value, repository: _repository);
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

  Future<void> _handleChatBackgroundTap() async {
    if (_savingBackground) return;
    if (_settings.chatBackgroundPath.isEmpty) {
      await _selectChatBackground();
      return;
    }
    final action = await showAppSheet<String>(
      context: context,
      builder: (sheetContext) => AppSheet(
        title: const Text('聊天背景设置'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const Key('chat_background_pick_option'),
              leading: Icon(
                Icons.photo_library_outlined,
                color: JadeGlassPalette.of(sheetContext).accentIcon,
              ),
              title: const Text('从相册重新选择'),
              onTap: () => Navigator.pop(sheetContext, 'pick'),
            ),
            ListTile(
              key: const Key('chat_background_reset_option'),
              leading: Icon(
                Icons.restart_alt_rounded,
                color: JadeGlassPalette.of(sheetContext).accentIcon,
              ),
              title: const Text('恢复默认背景'),
              subtitle: const Text('使用内置「玉璃青雾 · 流光丝绸」壁纸'),
              onTap: () => Navigator.pop(sheetContext, 'reset'),
            ),
          ],
        ),
        actions: [
          AppModalAction(
            onPressed: () => Navigator.pop(sheetContext),
            child: const Text('取消'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (action == 'pick') {
      await _selectChatBackground();
    } else if (action == 'reset') {
      await _resetChatBackground();
    }
  }

  Future<void> _resetChatBackground() async {
    if (_savingBackground) return;
    setState(() => _savingBackground = true);
    try {
      await _repository.clearChatBackground();
      if (!mounted) return;
      setState(() => _settings = _settings.copyWith(chatBackgroundPath: ''));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('已恢复默认聊天背景'),
          duration: Duration(seconds: 2),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('恢复默认背景失败：$error'),
          duration: const Duration(seconds: 2),
        ),
      );
    } finally {
      if (mounted) setState(() => _savingBackground = false);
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
          duration: Duration(seconds: 2),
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
    final palette = JadeGlassPalette.of(context);
    final compact = MediaQuery.sizeOf(context).height < 660;
    final iconBoxSize = compact ? 34.0 : 42.0;
    final iconSize = compact ? 18.0 : 22.0;
    final iconRadius = compact ? 11.0 : 13.0;
    final titleSize = compact ? 14.5 : 16.0;
    final subtitleSize = compact ? 11.5 : 12.5;
    final rowPadding = compact
        ? const EdgeInsets.symmetric(horizontal: 14, vertical: 0)
        : const EdgeInsets.symmetric(horizontal: 16, vertical: 9);
    final dividerIndent = compact ? 60.0 : 72.0;
    final sectionGap = compact ? 8.0 : 18.0;
    final sectionLabelPad = compact
        ? const EdgeInsets.fromLTRB(6, 1, 6, 4)
        : const EdgeInsets.fromLTRB(8, 4, 8, 9);
    final density = compact
        ? const VisualDensity(vertical: -2)
        : VisualDensity.standard;

    return JadeGlassPageScaffold(
      title: '设置',
      body: _loading
          ? Center(
              child: CircularProgressIndicator(color: palette.accentIcon),
            )
          : SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                12,
                compact ? 4 : 8,
                12,
                MediaQuery.paddingOf(context).bottom + 24,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: sectionLabelPad,
                    child: Text(
                      '外观与通知',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: compact ? 12 : 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  JadeGlassCard(
                    radius: 20,
                    child: Material(
                      color: Colors.transparent,
                      child: Column(
                        children: [
                          ListenableBuilder(
                            listenable: Listenable.merge([
                              Wardrobe.applied,
                              ShopCatalog.version,
                            ]),
                            builder: (context, _) {
                              final look = Wardrobe.applied.value;
                              final unified = look.every((s) => s == look.first);
                              final outfitLabel = unified
                                  ? ShopCatalog.nameOf(look.first)
                                  : '自定义';
                              return ListTile(
                                key: const Key('star_outfit_entry'),
                                dense: compact,
                                visualDensity: density,
                                horizontalTitleGap: compact ? 12 : 14,
                                contentPadding: rowPadding,
                                leading: JadeGlassIconBox(
                                  icon: Icons.checkroom_rounded,
                                  themedIcon: ShopThemedIconKind.outfit,
                                  background: palette.emeraldTileBg,
                                  color: palette.accentIcon,
                                  size: iconBoxSize,
                                  iconSize: iconSize,
                                  radius: iconRadius,
                                ),
                                title: Text(
                                  '我的装扮',
                                  style: TextStyle(
                                    color: palette.textPrimary,
                                    fontSize: titleSize,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                subtitle: compact
                                    ? null
                                    : Padding(
                                        padding: const EdgeInsets.only(top: 2),
                                        child: Text(
                                          '主题套装、气泡、头像框与特效',
                                          style: TextStyle(
                                            color: palette.textSecondary,
                                            fontSize: subtitleSize,
                                          ),
                                        ),
                                      ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: compact ? 8 : 10,
                                        vertical: compact ? 2.5 : 3.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: palette.emeraldTileBg,
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: Text(
                                        outfitLabel,
                                        style: TextStyle(
                                          color: palette.accentIcon,
                                          fontSize: compact ? 11.5 : 12.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                    Icon(
                                      Icons.chevron_right_rounded,
                                      color: palette.textSecondary,
                                      size: compact ? 20 : 22,
                                    ),
                                  ],
                                ),
                                onTap: () async {
                                  await openStarShop(context, settings: true);
                                  if (mounted) await _load();
                                },
                              );
                            },
                          ),
                          Divider(
                            height: 1,
                            indent: dividerIndent,
                            endIndent: 16,
                            color: palette.divider,
                          ),
                          ListTile(
                            key: const Key('theme_settings_entry'),
                            dense: compact,
                            visualDensity: density,
                            horizontalTitleGap: compact ? 12 : 14,
                            contentPadding: rowPadding,
                            leading: JadeGlassIconBox(
                              icon: Icons.palette_outlined,
                              background: palette.emeraldTileBg,
                              color: palette.accentIcon,
                              size: iconBoxSize,
                              iconSize: iconSize,
                              radius: iconRadius,
                            ),
                            title: Text(
                              '主题设置',
                              style: TextStyle(
                                color: palette.textPrimary,
                                fontSize: titleSize,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: compact ? 8 : 10,
                                    vertical: compact ? 2.5 : 3.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: palette.emeraldTileBg,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Text(
                                    _themeController.isDark ? '深色' : '浅色',
                                    style: TextStyle(
                                      color: palette.accentIcon,
                                      fontSize: compact ? 11.5 : 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  color: palette.textSecondary,
                                  size: compact ? 20 : 22,
                                ),
                              ],
                            ),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => ThemeSettingsPage(
                                  controller: _themeController,
                                ),
                              ),
                            ),
                          ),
                          Divider(
                            height: 1,
                            indent: dividerIndent,
                            endIndent: 16,
                            color: palette.divider,
                          ),
                          ListTile(
                            key: const Key('chat_background_settings_entry'),
                            dense: compact,
                            visualDensity: density,
                            horizontalTitleGap: compact ? 12 : 14,
                            contentPadding: rowPadding,
                            leading: JadeGlassIconBox(
                              icon: Icons.wallpaper_rounded,
                              background: palette.tealTileBg,
                              color: palette.tealIcon,
                              size: iconBoxSize,
                              iconSize: iconSize,
                              radius: iconRadius,
                            ),
                            title: Text(
                              '聊天背景设置',
                              style: TextStyle(
                                color: palette.textPrimary,
                                fontSize: titleSize,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (_savingBackground)
                                  SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: palette.accentIcon,
                                    ),
                                  )
                                else
                                  Text(
                                    _settings.chatBackgroundPath.isEmpty
                                        ? '默认'
                                        : '已设置',
                                    style: TextStyle(
                                      color: palette.textSecondary,
                                      fontSize: compact ? 12.5 : 13.5,
                                    ),
                                  ),
                                const SizedBox(width: 5),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  color: palette.textSecondary,
                                  size: compact ? 20 : 22,
                                ),
                              ],
                            ),
                            onTap: _savingBackground
                                ? null
                                : _handleChatBackgroundTap,
                          ),
                          Divider(
                            height: 1,
                            indent: dividerIndent,
                            endIndent: 16,
                            color: palette.divider,
                          ),
                          _SettingsSwitchTile(
                            key: const Key('dynamic_effects_switch'),
                            title: '动态特效',
                            subtitle: compact ? null : '关闭后将停用背景流光与互动粒子特效',
                            icon: Icons.auto_awesome_rounded,
                            iconBg: palette.emeraldTileBg,
                            iconColor: palette.accentIcon,
                            textPrimary: palette.textPrimary,
                            textSecondary: palette.textSecondary,
                            isDark: palette.isDark,
                            compact: compact,
                            iconBoxSize: iconBoxSize,
                            iconSize: iconSize,
                            iconRadius: iconRadius,
                            titleSize: titleSize,
                            subtitleSize: subtitleSize,
                            value: _settings.dynamicEffectsEnabled,
                            onChanged: _setDynamicEffectsEnabled,
                          ),
                          Divider(
                            height: 1,
                            indent: dividerIndent,
                            endIndent: 16,
                            color: palette.divider,
                          ),
                          ListTile(
                            key: const Key('notification_settings_entry'),
                            dense: compact,
                            visualDensity: density,
                            horizontalTitleGap: compact ? 12 : 14,
                            contentPadding: rowPadding,
                            leading: JadeGlassIconBox(
                              icon: Icons.notifications_none_rounded,
                              background: palette.jadeTileBg,
                              color: palette.jadeIcon,
                              size: iconBoxSize,
                              iconSize: iconSize,
                              radius: iconRadius,
                            ),
                            title: Text(
                              '通知',
                              style: TextStyle(
                                color: palette.textPrimary,
                                fontSize: titleSize,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            trailing: Icon(
                              Icons.chevron_right_rounded,
                              color: palette.textSecondary,
                              size: compact ? 20 : 22,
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
                          if (AppConfig.autoRoute)
                            ListenableBuilder(
                              listenable: AppConfig.routes,
                              builder: (context, _) {
                                final routes = AppConfig.routes;
                                final direct = DirectRoute.values
                                    .where(routes.uses)
                                    .map((route) => route.label)
                                    .toList();
                                final detail = routes.checking
                                    ? '正在检测网络…'
                                    : direct.isEmpty
                                    ? '通用线路 · Cloudflare'
                                    : direct.length == DirectRoute.values.length
                                    ? '全部直连'
                                    : '${direct.join('、')}直连，其余走通用线路';
                                return ListTile(
                                  key: const Key('network_route'),
                                  dense: compact,
                                  contentPadding: rowPadding,
                                  leading: JadeGlassIconBox(
                                    icon: Icons.alt_route_rounded,
                                    background: palette.jadeTileBg,
                                    color: palette.jadeIcon,
                                    size: iconBoxSize,
                                    iconSize: iconSize,
                                    radius: iconRadius,
                                  ),
                                  title: Text('网络线路', style: TextStyle(
                                    color: palette.textPrimary, fontSize: titleSize,
                                    fontWeight: FontWeight.w600,
                                  )),
                                  subtitle: Text(detail, style: TextStyle(
                                    color: palette.textSecondary, fontSize: subtitleSize,
                                  )),
                                  trailing: Text(routes.checking ? '检测中' : '重新检测',
                                      style: TextStyle(color: palette.accentIcon)),
                                  onTap: routes.checking
                                      ? null
                                      : () => routes.refresh(manual: true),
                                );
                              },
                            ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(height: sectionGap),
                  Padding(
                    padding: sectionLabelPad,
                    child: Text(
                      '隐私与安全',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: compact ? 12 : 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  JadeGlassCard(
                    radius: 20,
                    child: Material(
                      color: Colors.transparent,
                      child: Column(
                        children: [
                          _SettingsSwitchTile(
                            key: const Key('privacy_mode_switch'),
                            title: '隐私模式',
                            icon: Icons.shield_outlined,
                            iconBg: palette.emeraldTileBg,
                            iconColor: palette.accentIcon,
                            textPrimary: palette.textPrimary,
                            isDark: palette.isDark,
                            compact: compact,
                            iconBoxSize: iconBoxSize,
                            iconSize: iconSize,
                            iconRadius: iconRadius,
                            titleSize: titleSize,
                            value: _settings.privacyMode,
                            onChanged: _setPrivacyMode,
                          ),
                          Divider(
                            height: 1,
                            indent: dividerIndent,
                            endIndent: 16,
                            color: palette.divider,
                          ),
                          ListTile(
                            key: const Key('privacy_settings_entry'),
                            dense: compact,
                            visualDensity: density,
                            horizontalTitleGap: compact ? 12 : 14,
                            contentPadding: rowPadding,
                            leading: JadeGlassIconBox(
                              icon: Icons.tune_rounded,
                              background: palette.tealTileBg,
                              color: palette.tealIcon,
                              size: iconBoxSize,
                              iconSize: iconSize,
                              radius: iconRadius,
                            ),
                            title: Text(
                              '隐私参数设置',
                              style: TextStyle(
                                color: palette.textPrimary,
                                fontSize: titleSize,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Padding(
                              padding: EdgeInsets.only(top: compact ? 0 : 2),
                              child: Text(
                                '消息销毁时间与计算器解锁',
                                style: TextStyle(
                                  color: palette.textSecondary,
                                  fontSize: subtitleSize,
                                ),
                              ),
                            ),
                            trailing: Icon(
                              Icons.chevron_right_rounded,
                              color: palette.textSecondary,
                              size: compact ? 20 : 22,
                            ),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const PrivacySettingsPage(),
                              ),
                            ),
                          ),
                          Divider(
                            height: 1,
                            indent: dividerIndent,
                            endIndent: 16,
                            color: palette.divider,
                          ),
                          ListTile(
                            key: const Key('drive_lock_settings'),
                            dense: compact,
                            visualDensity: density,
                            horizontalTitleGap: compact ? 12 : 14,
                            contentPadding: rowPadding,
                            leading: JadeGlassIconBox(
                              icon: Icons.pattern_rounded,
                              background: palette.tealTileBg,
                              color: palette.tealIcon,
                              size: iconBoxSize,
                              iconSize: iconSize,
                              radius: iconRadius,
                            ),
                            title: Text(
                              '私人云盘手势密码',
                              style: TextStyle(
                                color: palette.textPrimary,
                                fontSize: titleSize,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Padding(
                              padding: EdgeInsets.only(top: compact ? 0 : 2),
                              child: Text(
                                '开启、重置或关闭手势密码',
                                style: TextStyle(
                                  color: palette.textSecondary,
                                  fontSize: subtitleSize,
                                ),
                              ),
                            ),
                            trailing: Icon(
                              Icons.chevron_right_rounded,
                              color: palette.textSecondary,
                              size: compact ? 20 : 22,
                            ),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const DriveLockSettingsPage(),
                              ),
                            ),
                          ),
                          Divider(
                            height: 1,
                            indent: dividerIndent,
                            endIndent: 16,
                            color: palette.divider,
                          ),
                          _SettingsSwitchTile(
                            key: const Key('location_enabled_switch'),
                            title: '位置信息',
                            icon: Icons.location_on_outlined,
                            iconBg: palette.jadeTileBg,
                            iconColor: palette.jadeIcon,
                            textPrimary: palette.textPrimary,
                            isDark: palette.isDark,
                            compact: compact,
                            iconBoxSize: iconBoxSize,
                            iconSize: iconSize,
                            iconRadius: iconRadius,
                            titleSize: titleSize,
                            value: _settings.locationEnabled,
                            onChanged: _setLocationEnabled,
                          ),
                          Divider(
                            height: 1,
                            indent: dividerIndent,
                            endIndent: 16,
                            color: palette.divider,
                          ),
                          ListTile(
                            key: const Key('blacklist_settings_entry'),
                            dense: compact,
                            visualDensity: density,
                            horizontalTitleGap: compact ? 12 : 14,
                            contentPadding: rowPadding,
                            leading: JadeGlassIconBox(
                              icon: Icons.block_rounded,
                              background: palette.slateTileBg,
                              color: palette.slateIcon,
                              size: iconBoxSize,
                              iconSize: iconSize,
                              radius: iconRadius,
                            ),
                            title: Text(
                              '黑名单管理',
                              style: TextStyle(
                                color: palette.textPrimary,
                                fontSize: titleSize,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Padding(
                              padding: EdgeInsets.only(top: compact ? 0 : 2),
                              child: Text(
                                '管理已限制联系的用户',
                                style: TextStyle(
                                  color: palette.textSecondary,
                                  fontSize: subtitleSize,
                                ),
                              ),
                            ),
                            trailing: Icon(
                              Icons.chevron_right_rounded,
                              color: palette.textSecondary,
                              size: compact ? 20 : 22,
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
                  ),
                  SizedBox(height: compact ? 14 : 20),
                  JadeGlassCard(
                    radius: 18,
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        key: const Key('logout_button'),
                        onTap: _confirmLogout,
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            vertical: compact ? 13 : 17,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.logout_rounded,
                                color: palette.dangerFg,
                                size: compact ? 18 : 20,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '退出登录',
                                style: TextStyle(
                                  color: palette.dangerFg,
                                  fontSize: titleSize,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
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
}

class _SettingsSwitchTile extends StatelessWidget {
  const _SettingsSwitchTile({
    super.key,
    required this.title,
    this.subtitle,
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.textPrimary,
    this.textSecondary,
    required this.isDark,
    required this.compact,
    required this.iconBoxSize,
    required this.iconSize,
    required this.iconRadius,
    required this.titleSize,
    this.subtitleSize = 12.5,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final Color textPrimary;
  final Color? textSecondary;
  final bool isDark;
  final bool compact;
  final double iconBoxSize;
  final double iconSize;
  final double iconRadius;
  final double titleSize;
  final double subtitleSize;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      dense: compact,
      visualDensity: compact
          ? const VisualDensity(vertical: -2)
          : VisualDensity.standard,
      contentPadding: compact
          ? const EdgeInsets.symmetric(horizontal: 14, vertical: 0)
          : const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      secondary: JadeGlassIconBox(
        icon: icon,
        background: iconBg,
        color: iconColor,
        size: iconBoxSize,
        iconSize: iconSize,
        radius: iconRadius,
      ),
      title: Text(
        title,
        style: TextStyle(
          color: textPrimary,
          fontSize: titleSize,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: subtitle == null
          ? null
          : Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                subtitle!,
                style: TextStyle(
                  color: textSecondary,
                  fontSize: subtitleSize,
                ),
              ),
            ),
      value: value,
      activeThumbColor: Colors.white,
      activeTrackColor: JadeGlassPalette.of(context).accentIcon,
      inactiveThumbColor: Colors.white,
      inactiveTrackColor: isDark
          ? Colors.white.withValues(alpha: 0.16)
          : const Color(0xFFD6E3DD),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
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

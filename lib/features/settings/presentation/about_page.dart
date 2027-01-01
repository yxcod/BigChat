import '../../../core/config/app_config.dart';
import '../../../core/network/direct_routes.dart';
import '../../../shared/widgets/user_agreement_dialog.dart';
import '../../../shared/widgets/app_modal.dart';
import '../../../shared/widgets/jade_glass_scaffold.dart';
import '../../updates/android_updates.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../core/cache/image_download_service.dart';
import '../../account/presentation/account_deletion_page.dart';

class AboutPage extends StatefulWidget {
  const AboutPage({super.key});

  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {
  late final Future<PackageInfo> _package = PackageInfo.fromPlatform();
  static const String _appName = '全信';

  void _showImageStats() {
    final stats = ImageDiagnostics.active;
    showAppSheet<void>(
      useRootNavigator: true,
      context: context,
      builder: (dialog) => AppSheet(
        title: const Text('图片加载诊断'),
        content: stats != null
            ? SelectableText(stats.summary())
            : const AppGuide([
                (Icons.image_outlined, '浏览图片', '开启后，前往聊天或空间查看图片。'),
                (Icons.insights_rounded, '查看统计', '回到这里，长按应用名称查看加载次数、流量和耗时。'),
                (
                  Icons.phonelink_lock_outlined,
                  '仅保留在本机内存',
                  '只统计普通图片。关闭诊断或退出账号后，统计数据会清空。',
                ),
              ]),
        actions: [
          if (stats != null)
            AppModalAction(
              destructive: true,
              onPressed: () {
                ImageDiagnostics.active = null;
                Navigator.pop(dialog);
              },
              child: const Text('关闭并清空'),
            ),
          AppModalAction(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('返回'),
          ),
          AppModalAction(
            onPressed: () {
              ImageDiagnostics.active = ImageDiagnostics();
              Navigator.pop(dialog);
            },
            child: Text(stats == null ? '开始统计' : '重新统计'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return JadeGlassPageScaffold(
      title: '关于全信',
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          12,
          8,
          12,
          MediaQuery.paddingOf(context).bottom + 24,
        ),
        children: [
          JadeGlassCard(
            radius: 24,
            child: Stack(
              alignment: Alignment.topCenter,
              children: [
                Positioned(
                  top: -34,
                  child: IgnorePointer(
                    child: Container(
                      width: 190,
                      height: 190,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            palette.accentIcon.withValues(
                              alpha: palette.isDark ? 0.22 : 0.14,
                            ),
                            palette.accentIcon.withValues(alpha: 0),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 26,
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 78,
                        height: 78,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(22),
                          boxShadow: [
                            BoxShadow(
                              color: palette.accentIcon.withValues(
                                alpha: palette.isDark ? 0.36 : 0.24,
                              ),
                              blurRadius: 20,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(22),
                          child: Image.asset(
                            'assets/images/app_icon.png',
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      GestureDetector(
                        onLongPress: _showImageStats,
                        child: Text(
                          _appName,
                          style: TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w700,
                            color: palette.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      FutureBuilder<PackageInfo>(
                        future: _package,
                        builder: (context, snapshot) {
                          final info = snapshot.data;
                          if (info == null) {
                            return snapshot.hasError
                                ? Text(
                                    '无法读取版本信息',
                                    style: TextStyle(
                                      color: palette.textSecondary,
                                      fontSize: 12.5,
                                    ),
                                  )
                                : const SizedBox(height: 24);
                          }
                          final build = info.buildNumber.isEmpty
                              ? ''
                              : ' (${info.buildNumber})';
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: palette.emeraldTileBg,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: SelectableText(
                              '当前版本 ${info.version}$build',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: palette.accentIcon,
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (AppConfig.autoRoute) ...[
            JadeGlassCard(
              radius: 20,
              child: Material(
                color: Colors.transparent,
                child: ListenableBuilder(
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
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 2,
                      ),
                      leading: JadeGlassIconBox(
                        icon: Icons.alt_route_rounded,
                        background: palette.jadeTileBg,
                        color: palette.jadeIcon,
                      ),
                      title: Text(
                        '网络线路',
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        detail,
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 12.5,
                        ),
                      ),
                      trailing: Text(
                        routes.checking ? '检测中' : '重新检测',
                        style: TextStyle(color: palette.accentIcon),
                      ),
                      onTap: routes.checking
                          ? null
                          : () => routes.refresh(manual: true),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (AndroidUpdates.enabled) ...[
            JadeGlassCard(
              radius: 20,
              child: Material(
                color: Colors.transparent,
                child: Column(
                  children: [
                    ValueListenableBuilder(
                      valueListenable: AndroidUpdates.available,
                      builder: (_, release, _) => ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 2,
                        ),
                        leading: JadeGlassIconBox(
                          icon: Icons.system_update_alt_rounded,
                          background: palette.emeraldTileBg,
                          color: palette.accentIcon,
                        ),
                        title: Text(
                          '检查更新',
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (release == null)
                              Text(
                                '检查新版本',
                                style: TextStyle(
                                  color: palette.textSecondary,
                                  fontSize: 12.5,
                                ),
                              )
                            else ...[
                              const Badge(
                                backgroundColor: Color(0xFFEF4444),
                                smallSize: 8,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '发现 ${release.version}',
                                style: const TextStyle(
                                  color: Color(0xFFEF4444),
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                            const SizedBox(width: 4),
                            Icon(
                              Icons.chevron_right_rounded,
                              color: palette.textSecondary,
                              size: 20,
                            ),
                          ],
                        ),
                        onTap: () => AndroidUpdates.check(context),
                      ),
                    ),
                    Divider(
                      height: 1,
                      indent: 62,
                      endIndent: 14,
                      color: palette.divider,
                    ),
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 2,
                      ),
                      leading: JadeGlassIconBox(
                        icon: Icons.history_rounded,
                        background: palette.tealTileBg,
                        color: palette.tealIcon,
                      ),
                      title: Text(
                        '版本记录',
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        color: palette.textSecondary,
                        size: 20,
                      ),
                      onTap: () => AndroidUpdates.check(context, history: true),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          JadeGlassCard(
            radius: 20,
            child: Material(
              color: Colors.transparent,
              child: Column(
                children: [
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 2,
                    ),
                    leading: JadeGlassIconBox(
                      icon: Icons.description_outlined,
                      background: palette.slateTileBg,
                      color: palette.slateIcon,
                    ),
                    title: Text(
                      '用户协议',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    trailing: Icon(
                      Icons.chevron_right_rounded,
                      color: palette.textSecondary,
                      size: 20,
                    ),
                    onTap: () => showUserAgreementDialog(context),
                  ),
                  Divider(
                    height: 1,
                    indent: 62,
                    endIndent: 14,
                    color: palette.divider,
                  ),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 2,
                    ),
                    leading: JadeGlassIconBox(
                      icon: Icons.lock_outline_rounded,
                      background: palette.slateTileBg,
                      color: palette.slateIcon,
                    ),
                    title: Text(
                      '隐私政策',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    trailing: Icon(
                      Icons.chevron_right_rounded,
                      color: palette.textSecondary,
                      size: 20,
                    ),
                    onTap: () => showPrivacyPolicyDialog(context),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          JadeGlassCard(
            radius: 18,
            child: Material(
              color: Colors.transparent,
              child: ListTile(
                key: const Key('account_deletion_tile'),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 2,
                ),
                leading: JadeGlassIconBox(
                  icon: Icons.delete_outline_rounded,
                  background: palette.dangerTileBg,
                  color: palette.dangerFg,
                ),
                title: Text(
                  '账户注销',
                  style: TextStyle(
                    color: palette.dangerFg,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  '永久注销当前账户',
                  style: TextStyle(color: palette.textSecondary, fontSize: 12),
                ),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: palette.textSecondary,
                  size: 20,
                ),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const AccountDeletionPage(),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

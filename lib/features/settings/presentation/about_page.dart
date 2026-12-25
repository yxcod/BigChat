import '../../../shared/widgets/user_agreement_dialog.dart';
import '../../../shared/widgets/app_modal.dart';
import '../../updates/android_updates.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../app/theme/app_theme_context.dart';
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
    return Scaffold(
      backgroundColor: context.appPageBackground,
      appBar: AppBar(title: const Text('关于全信')),
      body: ListView(
        children: [
          const SizedBox(height: 48),
          Center(
            child: Column(
              children: [
                Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x33000000),
                        blurRadius: 16,
                        offset: Offset(0, 6),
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
                const SizedBox(height: 20),
                GestureDetector(
                  onLongPress: _showImageStats,
                  child: Text(
                    _appName,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w600,
                      color: context.appTextPrimary,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                FutureBuilder<PackageInfo>(
                  future: _package,
                  builder: (context, snapshot) {
                    final info = snapshot.data;
                    if (info == null) {
                      return snapshot.hasError
                          ? const Text('无法读取版本信息')
                          : const SizedBox(height: 20);
                    }
                    final build = info.buildNumber.isEmpty
                        ? ''
                        : ' (${info.buildNumber})';
                    return SelectableText(
                      '当前版本 ${info.version}$build',
                      style: TextStyle(
                        fontSize: 15,
                        color: context.appTextSecondary,
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 40),
          if (AndroidUpdates.enabled)
            Material(
              color: context.appSurface,
              child: Column(
                children: [
                  ValueListenableBuilder(
                    valueListenable: AndroidUpdates.available,
                    builder: (_, release, _) => ListTile(
                      title: const Text('检查更新'),
                      trailing: release == null
                          ? const Text('检查新版本')
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Badge(
                                  backgroundColor: Colors.red,
                                  smallSize: 8,
                                ),
                                const SizedBox(width: 8),
                                Text('发现 ${release.version}'),
                              ],
                            ),
                      onTap: () => AndroidUpdates.check(context),
                    ),
                  ),
                  ListTile(
                    title: const Text('版本记录'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => AndroidUpdates.check(context, history: true),
                  ),
                ],
              ),
            ),
          Material(
            color: context.appSurface,
            child: Column(
              children: [
                ListTile(
                  title: const Text('用户协议'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => showUserAgreementDialog(context),
                ),
                ListTile(
                  title: const Text('隐私政策'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => showPrivacyPolicyDialog(context),
                ),
              ],
            ),
          ),
          Material(
            color: context.appSurface,
            child: ListTile(
              key: const Key('account_deletion_tile'),
              title: const Text('账户注销'),
              subtitle: const Text('永久注销当前账户'),
              trailing: Icon(
                Icons.chevron_right,
                color: context.appTextSecondary,
              ),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AccountDeletionPage()),
              ),
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}

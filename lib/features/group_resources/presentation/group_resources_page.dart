import 'package:flutter/material.dart';

import '../../../shared/widgets/jade_glass_scaffold.dart';
import '../domain/group_resource.dart';
import 'group_resource_list_page.dart';

class GroupResourcesPage extends StatelessWidget {
  const GroupResourcesPage({
    super.key,
    required this.groupId,
    required this.groupName,
  });
  final int groupId;
  final String groupName;

  void _open(BuildContext context, GroupResourceType type) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GroupResourceListPage(
          groupId: groupId,
          groupName: groupName,
          type: type,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return JadeGlassPageScaffold(
      title: '群资源',
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          12,
          8,
          12,
          MediaQuery.paddingOf(context).bottom + 24,
        ),
        child: JadeGlassCard(
          radius: 22,
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                groupName,
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 17.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '群成员共享的文件、照片与视频',
                style: TextStyle(color: palette.textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: _ResourceEntry(
                      icon: Icons.folder_rounded,
                      iconBg: palette.isDark
                          ? const Color(0x33F59E0B)
                          : const Color(0xFFFFF4DE),
                      iconColor: palette.isDark
                          ? const Color(0xFFFBBF24)
                          : const Color(0xFFD97706),
                      label: '群文件',
                      subtitle: '查看与上传文档',
                      palette: palette,
                      onTap: () => _open(context, GroupResourceType.file),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _ResourceEntry(
                      icon: Icons.photo_library_rounded,
                      iconBg: palette.tealTileBg,
                      iconColor: palette.tealIcon,
                      label: '群相册',
                      subtitle: '浏览照片与视频',
                      palette: palette,
                      onTap: () => _open(context, GroupResourceType.album),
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
}

class _ResourceEntry extends StatelessWidget {
  const _ResourceEntry({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.label,
    required this.subtitle,
    required this.palette,
    required this.onTap,
  });

  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String label;
  final String subtitle;
  final JadeGlassPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: palette.softChipBg,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: palette.softChipBorder, width: 1),
          ),
          child: Column(
            children: [
              JadeGlassIconBox(
                icon: icon,
                background: iconBg,
                color: iconColor,
                size: 52,
                iconSize: 28,
                radius: 15,
              ),
              const SizedBox(height: 12),
              Text(
                label,
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: TextStyle(color: palette.textSecondary, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

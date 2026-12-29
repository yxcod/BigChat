import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/cache/app_image_cache.dart';
import '../../../shared/widgets/app_modal.dart';
import '../../../shared/widgets/jade_glass_scaffold.dart';
import '../../../utils/gloabl.dart';
import '../data/blacklist_repository.dart';

class BlacklistPage extends StatefulWidget {
  const BlacklistPage({super.key, this.repository});

  final BlacklistRepository? repository;

  @override
  State<BlacklistPage> createState() => _BlacklistPageState();
}

class _BlacklistPageState extends State<BlacklistPage> {
  late final BlacklistRepository _repository;
  List<BlockedUser> _items = const [];
  bool _loading = true;
  String? _busyUserName;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? BlacklistRepository();
    _load();
  }

  Future<void> _load() async {
    try {
      final items = await _repository.load();
      if (mounted) setState(() => _items = items);
    } catch (error) {
      if (mounted) _showMessage('黑名单加载失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _unblock(BlockedUser user) async {
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (context) => AppDialog(
        title: const Text('移出黑名单'),
        content: Text('确定将“${user.displayName}”移出黑名单吗？\n移出后不会自动恢复好友关系。'),
        actions: [
          AppModalAction(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          AppModalAction(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('移出'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busyUserName = user.userName);
    try {
      await _repository.unblock(user.userName);
      if (!mounted) return;
      setState(
        () => _items = _items
            .where((item) => item.userName != user.userName)
            .toList(growable: false),
      );
      _showMessage('已移出黑名单');
    } catch (error) {
      if (mounted) _showMessage('移出失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _busyUserName = null);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return JadeGlassPageScaffold(
      title: '黑名单管理',
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            )
          : _items.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: JadeGlassCard(
                  radius: 24,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 28,
                    vertical: 30,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 68,
                        height: 68,
                        decoration: BoxDecoration(
                          color: palette.emeraldTileBg,
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.shield_outlined,
                          size: 32,
                          color: palette.accentIcon,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        '黑名单为空',
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '被限制联系的用户将显示在这里',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          : ListView.separated(
              padding: EdgeInsets.fromLTRB(
                12,
                8,
                12,
                MediaQuery.paddingOf(context).bottom + 24,
              ),
              itemCount: _items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final user = _items[index];
                return _BlockedUserTile(
                  user: user,
                  palette: palette,
                  busy: _busyUserName == user.userName,
                  onUnblock: () => _unblock(user),
                );
              },
            ),
    );
  }
}

class _BlockedUserTile extends StatelessWidget {
  const _BlockedUserTile({
    required this.user,
    required this.palette,
    required this.busy,
    required this.onUnblock,
  });

  final BlockedUser user;
  final JadeGlassPalette palette;
  final bool busy;
  final VoidCallback onUnblock;

  @override
  Widget build(BuildContext context) {
    final global = GlobalUtil();
    final imageUrl = user.avatar.isEmpty
        ? ''
        : global.getImageURL(
            user.userName,
            user.avatar,
            version: user.avatarVersion,
          );
    return JadeGlassCard(
      radius: 18,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: palette.emeraldTileBg,
                shape: BoxShape.circle,
                border: Border.all(
                  color: palette.glassCardBorder,
                  width: 1.5,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              alignment: Alignment.center,
              child: imageUrl.isEmpty
                  ? Icon(
                      Icons.person_rounded,
                      color: palette.accentIcon,
                      size: 24,
                    )
                  : CachedNetworkImage(
                      imageUrl: imageUrl,
                      cacheKey: AppImageCache.cacheKey(imageUrl),
                      cacheManager: AppImageCache.manager,
                      width: 48,
                      height: 48,
                      fit: BoxFit.cover,
                      errorWidget: (_, _, _) => Icon(
                        Icons.person_rounded,
                        color: palette.accentIcon,
                        size: 24,
                      ),
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    user.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '账号：${user.userName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            if (busy)
              const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.primary,
                ),
              )
            else
              Material(
                color: palette.dangerTileBg,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: onUnblock,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 15,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: palette.dangerFg.withValues(alpha: 0.28),
                        width: 1,
                      ),
                    ),
                    child: Text(
                      '移出',
                      style: TextStyle(
                        color: palette.dangerFg,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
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

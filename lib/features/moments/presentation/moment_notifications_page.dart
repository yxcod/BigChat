import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../shared/widgets/jade_glass_scaffold.dart';
import '../../../shared/widgets/user_avatar.dart';
import '../../../utils/gloabl.dart';
import '../application/moment_notification_center.dart';
import '../domain/moment_interaction_notification.dart';

class MomentNotificationsPage extends StatefulWidget {
  const MomentNotificationsPage({super.key, this.notificationCenter});

  final MomentNotificationCenter? notificationCenter;

  @override
  State<MomentNotificationsPage> createState() =>
      _MomentNotificationsPageState();
}

class _MomentNotificationsPageState extends State<MomentNotificationsPage> {
  late final MomentNotificationCenter _center;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _center = widget.notificationCenter ?? MomentNotificationCenter.instance;
    _center.addListener(_handleChanged);
    _load();
  }

  @override
  void dispose() {
    _center.removeListener(_handleChanged);
    super.dispose();
  }

  void _handleChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    await _center.initialize();
    if (mounted) setState(() => _loading = false);
    await _center.markAllRead();
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final items = _center.items;
    return JadeGlassPageScaffold(
      title: '动态互动',
      body: RefreshIndicator(
        color: palette.accentIcon,
        onRefresh: _load,
        child: _loading && items.isEmpty
            ? Center(
                child: CircularProgressIndicator(color: palette.accentIcon),
              )
            : items.isEmpty
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 28),
                children: [
                  const SizedBox(height: 120),
                  JadeGlassCard(
                    radius: 24,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 28,
                      vertical: 30,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            color: palette.emeraldTileBg,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.notifications_none_rounded,
                            size: 32,
                            color: palette.accentIcon,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          '还没有动态互动',
                          style: TextStyle(
                            color: palette.textSecondary,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              )
            : ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                  12,
                  8,
                  12,
                  MediaQuery.paddingOf(context).bottom + 28,
                ),
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 9),
                itemBuilder: (context, index) => _NotificationTile(
                  notification: items[index],
                  palette: palette,
                  onTap: () => Navigator.pushNamed(context, '/myMoments'),
                ),
              ),
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({
    required this.notification,
    required this.palette,
    required this.onTap,
  });

  final MomentInteractionNotification notification;
  final JadeGlassPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isLike = notification.type == MomentInteractionType.like;
    return JadeGlassCard(
      radius: 18,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey('moment_notification_${notification.id}'),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(1.5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: palette.glassCardBorder,
                      width: 1,
                    ),
                  ),
                  child: _ActorAvatar(notification: notification),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        TextSpan(
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontSize: 15,
                          ),
                          children: [
                            TextSpan(
                              text: notification.displayActorName,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            TextSpan(
                              text: ' ${notification.actionText}',
                              style: TextStyle(color: palette.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      if (notification.type == MomentInteractionType.comment &&
                          notification.commentContent.trim().isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: palette.softChipBg,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: palette.softChipBorder,
                              width: 1,
                            ),
                          ),
                          child: Text(
                            notification.commentContent.trim(),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontSize: 13.5,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 7),
                      Text(
                        DateFormat('MM-dd HH:mm').format(notification.createdAt),
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                JadeGlassIconBox(
                  icon: isLike
                      ? Icons.favorite_rounded
                      : Icons.mode_comment_rounded,
                  background: isLike
                      ? palette.dangerTileBg
                      : palette.emeraldTileBg,
                  color: isLike
                      ? const Color(0xFFEF4444)
                      : palette.accentIcon,
                  size: 36,
                  iconSize: 18,
                  radius: 12,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ActorAvatar extends StatelessWidget {
  const _ActorAvatar({required this.notification});

  final MomentInteractionNotification notification;

  @override
  Widget build(BuildContext context) {
    return UserAvatar(imageUrl: _avatarUrl(), radius: 22);
  }

  String _avatarUrl() {
    final value = notification.actorAvatarUrl.trim();
    if (value.isEmpty) return '';
    if (value.startsWith('http://') || value.startsWith('https://')) {
      return value;
    }
    try {
      return GlobalUtil().getImageURL(notification.actorUserId, value);
    } catch (_) {
      return '';
    }
  }
}

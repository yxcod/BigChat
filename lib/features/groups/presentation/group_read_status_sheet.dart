import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/cache/app_image_cache.dart';
import '../../../model/groupMemberModel.dart';
import '../../../shared/widgets/app_modal.dart';
import '../../../shared/widgets/jade_glass_effects.dart';
import '../../../shared/widgets/jade_glass_scaffold.dart';
import '../../../shared/widgets/photo_preview.dart';
import '../../../utils/gloabl.dart';
import '../../star_shop/shop.dart';
import '../../star_shop/skin.dart';

class GroupReadReceiptEntry {
  const GroupReadReceiptEntry({
    required this.userId,
    required this.displayName,
    required this.readAtMs,
    this.avatarUrl,
  });

  final String userId;
  final String displayName;
  final int readAtMs;
  final String? avatarUrl;
}

class GroupUnreadMemberEntry {
  const GroupUnreadMemberEntry({
    required this.userId,
    required this.displayName,
    this.avatarUrl,
  });

  final String userId;
  final String displayName;
  final String? avatarUrl;
}

/// Opens the redesigned, suite-themed Group Message Read Status bottom sheet.
Future<void> showGroupReadStatusSheet({
  required BuildContext context,
  required Map<String, int> readTimes,
  required int unreadCount,
  required List<GroupMemberModel> members,
  List<String>? unreadUserIds,
  String? senderId,
  Future<List<GroupMemberModel>> Function()? loadMembers,
  int Function(int activeMemberCount)? resolveUnreadCount,
}) {
  final selfId = (senderId?.trim().isNotEmpty == true)
      ? senderId!.trim()
      : (GlobalUtil().userName ?? '');

  return showAppSheet<void>(
    context: context,
    builder: (sheetCtx) => GroupReadStatusSheet.fromData(
      readTimes: readTimes,
      unreadUserIds: unreadUserIds,
      unreadCount: unreadCount,
      members: members,
      selfId: selfId,
      loadMembers: loadMembers,
      resolveUnreadCount: resolveUnreadCount,
    ),
  );
}

int _normalizeMs(int timestamp) {
  if (timestamp <= 0) return 0;
  return timestamp < 1000000000000 ? timestamp * 1000 : timestamp;
}

String _formatReadTime(int timestamp) {
  if (timestamp <= 0) return '--:--:--';
  final dt = DateTime.fromMillisecondsSinceEpoch(_normalizeMs(timestamp));
  return '${dt.hour.toString().padLeft(2, '0')}:'
      '${dt.minute.toString().padLeft(2, '0')}:'
      '${dt.second.toString().padLeft(2, '0')}';
}

enum _ReadTab { read, unread }

class GroupReadStatusSheet extends StatefulWidget {
  const GroupReadStatusSheet({
    super.key,
    required this.readEntries,
    required this.unreadEntries,
    required this.unreadCount,
  }) : _readTimes = null,
       _unreadUserIds = null,
       _members = null,
       _selfId = '',
       _loadMembers = null,
       _resolveUnreadCount = null;

  const GroupReadStatusSheet.fromData({
    super.key,
    required Map<String, int> readTimes,
    required this.unreadCount,
    required List<GroupMemberModel> members,
    List<String>? unreadUserIds,
    String selfId = '',
    Future<List<GroupMemberModel>> Function()? loadMembers,
    int Function(int activeMemberCount)? resolveUnreadCount,
  }) : readEntries = const [],
       unreadEntries = const [],
       _readTimes = readTimes,
       _unreadUserIds = unreadUserIds,
       _members = members,
       _selfId = selfId,
       _loadMembers = loadMembers,
       _resolveUnreadCount = resolveUnreadCount;

  final List<GroupReadReceiptEntry> readEntries;
  final List<GroupUnreadMemberEntry> unreadEntries;
  final int unreadCount;

  final Map<String, int>? _readTimes;
  final List<String>? _unreadUserIds;
  final List<GroupMemberModel>? _members;
  final String _selfId;
  final Future<List<GroupMemberModel>> Function()? _loadMembers;
  final int Function(int activeMemberCount)? _resolveUnreadCount;

  @override
  State<GroupReadStatusSheet> createState() => _GroupReadStatusSheetState();
}

class _GroupReadStatusSheetState extends State<GroupReadStatusSheet> {
  _ReadTab _tab = _ReadTab.read;
  late List<GroupMemberModel> _members = List<GroupMemberModel>.from(
    widget._members ?? const [],
  );
  late int _unreadCount = widget.unreadCount;
  bool _loadingMembers = false;

  @override
  void initState() {
    super.initState();
    _maybeHydrateMembers();
  }

  void _maybeHydrateMembers() {
    final loader = widget._loadMembers;
    if (loader == null || widget._readTimes == null) return;
    final activeMembers = _members.where((m) => m.isQuit == 0).toList();
    final knownIds = {for (final m in activeMembers) m.userId};
    final missingMemberInfo =
        activeMembers.isEmpty ||
        widget._readTimes!.keys.any((id) => !knownIds.contains(id)) ||
        (widget._unreadUserIds?.any((id) => !knownIds.contains(id)) ?? false) ||
        (_readCount == 0 && _unreadCount == 0);
    if (!missingMemberInfo) return;
    _loadingMembers = true;
    loader().then((fresh) {
      if (!mounted) return;
      final active = fresh.where((m) => m.isQuit == 0).toList();
      setState(() {
        _loadingMembers = false;
        if (active.isNotEmpty) {
          _members = active;
          if (widget._resolveUnreadCount != null) {
            _unreadCount = widget._resolveUnreadCount!(active.length);
          }
        }
      });
    }).catchError((_) {
      if (mounted) setState(() => _loadingMembers = false);
    });
  }

  String? _resolveAvatar(String userId, GroupMemberModel? member) {
    if (member == null) return null;
    try {
      final file = member.avatar.trim().isEmpty
          ? 'head.jpg'
          : member.avatar.trim();
      return GlobalUtil().getImageURL(userId, file);
    } catch (_) {
      return null;
    }
  }

  String _resolveName(String userId, GroupMemberModel? member) {
    final nick = member?.groupNickName.trim() ?? '';
    return nick.isNotEmpty ? nick : userId;
  }

  List<GroupReadReceiptEntry> get _readEntries {
    final readTimes = widget._readTimes;
    if (readTimes == null) return widget.readEntries;
    final membersById = {for (final m in _members) m.userId: m};
    return readTimes.entries.map((entry) {
      final member = membersById[entry.key];
      return GroupReadReceiptEntry(
        userId: entry.key,
        displayName: _resolveName(entry.key, member),
        readAtMs: entry.value,
        avatarUrl: _resolveAvatar(entry.key, member),
      );
    }).toList()
      ..sort((a, b) {
        final cmp = _normalizeMs(a.readAtMs).compareTo(_normalizeMs(b.readAtMs));
        return cmp != 0 ? cmp : a.displayName.compareTo(b.displayName);
      });
  }

  List<GroupUnreadMemberEntry> get _unreadEntries {
    final readTimes = widget._readTimes;
    if (readTimes == null) return widget.unreadEntries;
    final membersById = {for (final m in _members) m.userId: m};
    final readSet = readTimes.keys.toSet();
    final selfId = widget._selfId;
    final seen = <String>{};
    final list = <GroupUnreadMemberEntry>[];

    // 1. Authoritative unread userIds returned by server's `unreaders`.
    for (final rawId in widget._unreadUserIds ?? const <String>[]) {
      final uid = rawId.trim();
      if (uid.isEmpty || uid == selfId || readSet.contains(uid)) continue;
      if (!seen.add(uid)) continue;
      final member = membersById[uid];
      list.add(
        GroupUnreadMemberEntry(
          userId: uid,
          displayName: _resolveName(uid, member),
          avatarUrl: _resolveAvatar(uid, member),
        ),
      );
    }

    // 2. Active group members who have not read yet (covers newly sent local
    // messages and refreshes when member list arrives).
    for (final m in _members) {
      if (m.isQuit != 0) continue;
      if (m.userId.isEmpty || m.userId == selfId || readSet.contains(m.userId)) {
        continue;
      }
      if (!seen.add(m.userId)) continue;
      list.add(
        GroupUnreadMemberEntry(
          userId: m.userId,
          displayName: _resolveName(m.userId, m),
          avatarUrl: _resolveAvatar(m.userId, m),
        ),
      );
    }
    return list;
  }

  int get _readCount =>
      widget._readTimes?.length ?? widget.readEntries.length;
  int get _effectiveUnreadCount =>
      math.max(_unreadCount, _unreadEntries.length);
  int get _totalRecipients => _readCount + _effectiveUnreadCount;
  double get _ratio =>
      _totalRecipients <= 0 ? 0.0 : (_readCount / _totalRecipients).clamp(0, 1);
  bool get _allRead =>
      !_loadingMembers && _totalRecipients > 0 && _effectiveUnreadCount == 0;

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final skin = ShopSkin.of(context);
    final spec = skin.spec;
    final suite = skin.suite;
    final readEntries = _readEntries;
    final unreadEntries = _unreadEntries;
    final unreadCount = _effectiveUnreadCount;

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 2, 18, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ReadStatusHeroCard(
            suite: suite,
            spec: spec,
            palette: palette,
            readCount: readEntries.length,
            unreadCount: unreadCount,
            totalRecipients: readEntries.length + unreadCount,
            ratio: _ratio,
            allRead: _allRead,
            loadingMembers: _loadingMembers,
            latestReadMs: readEntries.isEmpty
                ? 0
                : readEntries
                    .map((e) => _normalizeMs(e.readAtMs))
                    .reduce(math.max),
          ),
          const SizedBox(height: 12),
          _SegmentedReadTabs(
            current: _tab,
            readCount: readEntries.length,
            unreadCount: unreadCount,
            palette: palette,
            spec: spec,
            onChanged: (next) => setState(() => _tab = next),
          ),
          const SizedBox(height: 10),
          Flexible(
            child: SizedBox(
              height: (MediaQuery.sizeOf(context).height * 0.38).clamp(
                220.0,
                340.0,
              ),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeIn,
                layoutBuilder: (currentChild, previousChildren) => Stack(
                  alignment: Alignment.topCenter,
                  children: [
                    ...previousChildren,
                    if (currentChild != null) currentChild,
                  ],
                ),
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0, 0.025),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                ),
                child: _tab == _ReadTab.read
                    ? _buildReadList(readEntries, palette, spec)
                    : _buildUnreadList(
                        unreadEntries,
                        unreadCount,
                        palette,
                        spec,
                      ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _CloseSheetButton(
            palette: palette,
            spec: spec,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  Widget _buildReadList(
    List<GroupReadReceiptEntry> readEntries,
    JadeGlassPalette palette,
    ShopSuiteSpec spec,
  ) {
    if (readEntries.isEmpty) {
      return _EmptyStatusCard(
        key: const ValueKey('read_empty_state'),
        icon: Icons.mark_chat_unread_rounded,
        title: '暂时还没有人已读',
        subtitle: '消息已发出，群成员打开聊天后将实时记录阅读时间',
        palette: palette,
        spec: spec,
      );
    }
    final animate = jadeEffectsEnabled(context);
    return ListView.separated(
      key: const ValueKey('read_member_list'),
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      padding: const EdgeInsets.symmetric(vertical: 2),
      itemCount: readEntries.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final item = readEntries[index];
        final isFirstReader = index == 0 && item.readAtMs > 0;
        final card = _MemberReceiptTile(
          userId: item.userId,
          displayName: item.displayName,
          avatarUrl: item.avatarUrl,
          palette: palette,
          spec: spec,
          isRead: true,
          badgeLabel: isFirstReader ? '最先已读' : null,
          trailingText: _formatReadTime(item.readAtMs),
        );
        if (!animate || index > 7) return card;
        return _StaggerReveal(index: index, child: card);
      },
    );
  }

  Widget _buildUnreadList(
    List<GroupUnreadMemberEntry> unreadEntries,
    int unreadCount,
    JadeGlassPalette palette,
    ShopSuiteSpec spec,
  ) {
    if (_loadingMembers && unreadEntries.isEmpty) {
      return Center(
        key: const ValueKey('unread_loading_state'),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: palette.accentIcon,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '正在同步未读成员…',
                style: TextStyle(color: palette.textSecondary, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }
    if (unreadCount == 0 && unreadEntries.isEmpty) {
      if (_readCount == 0) {
        return _EmptyStatusCard(
          key: const ValueKey('unread_empty_no_recipients'),
          icon: Icons.group_outlined,
          title: '暂无其他未读成员',
          subtitle: '当前群内暂无待查收成员或成员列表尚未返回',
          palette: palette,
          spec: spec,
        );
      }
      return _EmptyStatusCard(
        key: const ValueKey('unread_empty_all_read'),
        icon: Icons.verified_rounded,
        title: '全员已读，无一遗漏',
        subtitle: '群内所有成员都已查收这条消息',
        palette: palette,
        spec: spec,
        celebratory: true,
      );
    }
    if (unreadEntries.isEmpty) {
      return _EmptyStatusCard(
        key: const ValueKey('unread_summary_only'),
        icon: Icons.hourglass_top_rounded,
        title: '还有 $unreadCount 人暂未阅读',
        subtitle: '成员详情同步中，稍后重新打开可查看具体名单',
        palette: palette,
        spec: spec,
      );
    }
    final animate = jadeEffectsEnabled(context);
    final extraUnknown = math.max(0, unreadCount - unreadEntries.length);
    return ListView.separated(
      key: const ValueKey('unread_member_list'),
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      padding: const EdgeInsets.symmetric(vertical: 2),
      itemCount: unreadEntries.length + (extraUnknown > 0 ? 1 : 0),
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        if (index >= unreadEntries.length) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(
              '另有 $extraUnknown 位成员信息同步中',
              textAlign: TextAlign.center,
              style: TextStyle(color: palette.textSecondary, fontSize: 12),
            ),
          );
        }
        final item = unreadEntries[index];
        final card = _MemberReceiptTile(
          userId: item.userId,
          displayName: item.displayName,
          avatarUrl: item.avatarUrl,
          palette: palette,
          spec: spec,
          isRead: false,
          trailingText: '未读',
        );
        if (!animate || index > 7) return card;
        return _StaggerReveal(index: index, child: card);
      },
    );
  }
}

/// Immersive suite-styled hero card with theme wallpaper, live ambient motif
/// particles, animated luminous read-progress ring, and suite charm badge.
class _ReadStatusHeroCard extends StatelessWidget {
  const _ReadStatusHeroCard({
    required this.suite,
    required this.spec,
    required this.palette,
    required this.readCount,
    required this.unreadCount,
    required this.totalRecipients,
    required this.ratio,
    required this.allRead,
    required this.loadingMembers,
    required this.latestReadMs,
  });

  final int suite;
  final ShopSuiteSpec spec;
  final JadeGlassPalette palette;
  final int readCount;
  final int unreadCount;
  final int totalRecipients;
  final double ratio;
  final bool allRead;
  final bool loadingMembers;
  final int latestReadMs;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(22);
    final percent = (ratio * 100).round();
    final animate = jadeEffectsEnabled(context);

    return Container(
      key: ValueKey('read_status_hero_suite_$suite'),
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: spec.balanceGradient,
        ),
        border: Border.all(
          color: spec.highlight.withValues(alpha: 0.48),
          width: 1.15,
        ),
        boxShadow: [
          BoxShadow(
            color: spec.balanceGradient.first.withValues(
              alpha: palette.isDark ? 0.50 : 0.28,
            ),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          if (suite != 0)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    image: DecorationImage(
                      image: wallImageProvider(suite),
                      fit: BoxFit.cover,
                      filterQuality: FilterQuality.high,
                      opacity: 0.46,
                    ),
                  ),
                ),
              ),
            ),
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      spec.deep.withValues(alpha: suite != 0 ? 0.72 : 0.20),
                      spec.accentLight.withValues(
                        alpha: suite != 0 ? 0.24 : 0.10,
                      ),
                      spec.darkBg.withValues(alpha: suite != 0 ? 0.70 : 0.22),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (suite != 0)
            Positioned.fill(
              child: IgnorePointer(
                child: ShopSuiteAmbientLayer(
                  suite: suite,
                  intensity: 0.9,
                ),
              ),
            ),
          // Soft specular corner glow
          Positioned(
            right: -30,
            top: -30,
            child: IgnorePointer(
              child: Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      spec.highlight.withValues(alpha: 0.36),
                      spec.highlight.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 15, 16, 15),
            child: Row(
              children: [
                _AnimatedReadProgressRing(
                  ratio: ratio,
                  percent: percent,
                  allRead: allRead,
                  spec: spec,
                  animate: animate,
                ),
                const SizedBox(width: 15),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Flexible(
                            child: Text(
                              '消息阅读情况',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.2,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2.5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: spec.highlight.withValues(alpha: 0.45),
                                width: 0.8,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (suite > 0) ...[
                                  Charm(suite, size: 12),
                                  const SizedBox(width: 4),
                                ],
                                Text(
                                  suite > 0
                                      ? ShopCatalog.nameOf(suite)
                                      : '玉璃同步',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        loadingMembers && totalRecipients == 0
                            ? '正在同步群成员阅读状态…'
                            : allRead
                            ? '全员 $readCount 人均已阅读'
                            : '$readCount 人已读 · $unreadCount 人未读',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: Container(
                          height: 5,
                          color: Colors.white.withValues(alpha: 0.18),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: TweenAnimationBuilder<double>(
                              tween: Tween<double>(
                                begin: animate ? 0 : ratio,
                                end: ratio,
                              ),
                              duration: const Duration(milliseconds: 620),
                              curve: Curves.easeOutCubic,
                              builder: (context, value, _) => FractionallySizedBox(
                                widthFactor: value.clamp(0.0, 1.0),
                                child: Container(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        spec.highlight,
                                        Colors.white,
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        latestReadMs > 0
                            ? '最近已读 ${_formatReadTime(latestReadMs)} · 共 $totalRecipients 位接收成员'
                            : '共 $totalRecipients 位接收成员',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.78),
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AnimatedReadProgressRing extends StatelessWidget {
  const _AnimatedReadProgressRing({
    required this.ratio,
    required this.percent,
    required this.allRead,
    required this.spec,
    required this.animate,
  });

  final double ratio;
  final int percent;
  final bool allRead;
  final ShopSuiteSpec spec;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 68,
      height: 68,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: animate ? 0 : ratio, end: ratio),
        duration: const Duration(milliseconds: 680),
        curve: Curves.easeOutCubic,
        builder: (context, value, _) {
          return CustomPaint(
            painter: _ReadRingPainter(
              progress: value,
              highlight: spec.highlight,
              accent: spec.accentEndDark,
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (allRead)
                    Icon(
                      Icons.check_rounded,
                      color: spec.highlight,
                      size: 24,
                    )
                  else
                    Text(
                      '$percent%',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        height: 1.05,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  const SizedBox(height: 1),
                  Text(
                    allRead ? '全员已读' : '已读率',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.78),
                      fontSize: 9.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ReadRingPainter extends CustomPainter {
  const _ReadRingPainter({
    required this.progress,
    required this.highlight,
    required this.accent,
  });

  final double progress;
  final Color highlight;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = (math.min(size.width, size.height) - 8) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    // Subtle track ring
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.18)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.2,
    );

    final sweep = progress.clamp(0.0, 1.0) * 2 * math.pi;
    if (sweep <= 0.001) return;

    // Outer glow arc
    canvas.drawArc(
      rect,
      -math.pi / 2,
      sweep,
      false,
      Paint()
        ..color = highlight.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );

    // Crisp luminous gradient arc
    final arcPaint = Paint()
      ..shader = SweepGradient(
        startAngle: -math.pi / 2,
        endAngle: 1.5 * math.pi,
        colors: [highlight, Colors.white, accent, highlight],
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.2
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, -math.pi / 2, sweep, false, arcPaint);

    // Glowing leading dot at arc tip
    final tipAngle = -math.pi / 2 + sweep;
    final tip = Offset(
      center.dx + math.cos(tipAngle) * radius,
      center.dy + math.sin(tipAngle) * radius,
    );
    canvas.drawCircle(
      tip,
      3.4,
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant _ReadRingPainter old) =>
      old.progress != progress ||
      old.highlight != highlight ||
      old.accent != accent;
}

class _SegmentedReadTabs extends StatelessWidget {
  const _SegmentedReadTabs({
    required this.current,
    required this.readCount,
    required this.unreadCount,
    required this.palette,
    required this.spec,
    required this.onChanged,
  });

  final _ReadTab current;
  final int readCount;
  final int unreadCount;
  final JadeGlassPalette palette;
  final ShopSuiteSpec spec;
  final ValueChanged<_ReadTab> onChanged;

  @override
  Widget build(BuildContext context) {
    final activeGrad = palette.isDark
        ? [
            Color.lerp(spec.accentLight, spec.accentDark, 0.25)!,
            Color.lerp(spec.accentEndLight, spec.accentEndDark, 0.22)!,
          ]
        : [spec.accentLight, spec.accentEndLight];

    Widget buildTab(_ReadTab tab, String label, int count, IconData icon) {
      final active = current == tab;
      return Expanded(
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => onChanged(tab),
            borderRadius: BorderRadius.circular(14),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                gradient: active ? LinearGradient(colors: activeGrad) : null,
                boxShadow: active
                    ? [
                        BoxShadow(
                          color: activeGrad.first.withValues(alpha: 0.30),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ]
                    : null,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    size: 15,
                    color: active ? Colors.white : palette.textSecondary,
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      '$label ($count)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: active ? Colors.white : palette.textSecondary,
                        fontSize: 13.5,
                        fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: palette.glassCardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.glassCardBorder, width: 1),
      ),
      child: Row(
        children: [
          buildTab(
            _ReadTab.read,
            '已读',
            readCount,
            Icons.done_all_rounded,
          ),
          const SizedBox(width: 4),
          buildTab(
            _ReadTab.unread,
            '未读',
            unreadCount,
            Icons.schedule_rounded,
          ),
        ],
      ),
    );
  }
}

class _MemberReceiptTile extends StatelessWidget {
  const _MemberReceiptTile({
    required this.userId,
    required this.displayName,
    required this.avatarUrl,
    required this.palette,
    required this.spec,
    required this.isRead,
    required this.trailingText,
    this.badgeLabel,
  });

  final String userId;
  final String displayName;
  final String? avatarUrl;
  final JadeGlassPalette palette;
  final ShopSuiteSpec spec;
  final bool isRead;
  final String trailingText;
  final String? badgeLabel;

  @override
  Widget build(BuildContext context) {
    final initial = displayName.isEmpty ? '?' : displayName.characters.first;
    final frameStyle = PeerLooks.slot(context, userId, 3);
    final accent = spec.accent(palette.isDark);

    final baseAvatar = Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withValues(alpha: 0.24),
            spec.highlight.withValues(alpha: 0.34),
          ],
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: avatarUrl == null
          ? Center(
              child: Text(
                initial,
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            )
          : PhotoPreview(
              image: AppImageCache.provider(avatarUrl!),
              thumbnailSide: 128,
              maxDecodeSide: 256,
              width: 40,
              height: 40,
              errorBuilder: (_, _, _) => Center(
                child: Text(
                  initial,
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: palette.glassCardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: badgeLabel != null
              ? accent.withValues(alpha: 0.36)
              : palette.glassCardBorder,
          width: 1,
        ),
      ),
      child: Row(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              DressedAvatar(style: frameStyle, child: baseAvatar),
              if (isRead)
                Positioned(
                  right: -2,
                  bottom: -2,
                  child: Container(
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(
                      color: spec.accentLight,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: palette.isDark ? spec.darkBg : Colors.white,
                        width: 1.5,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.check_rounded,
                      size: 10,
                      color: Colors.white,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (badgeLabel != null) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: accent.withValues(
                            alpha: palette.isDark ? 0.24 : 0.14,
                          ),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: accent.withValues(alpha: 0.34),
                            width: 0.7,
                          ),
                        ),
                        child: Text(
                          badgeLabel!,
                          style: TextStyle(
                            color: accent,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (displayName != userId) ...[
                  const SizedBox(height: 2),
                  Text(
                    userId,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: isRead
                  ? palette.softChipBg
                  : palette.textSecondary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isRead
                    ? palette.softChipBorder
                    : palette.textSecondary.withValues(alpha: 0.18),
                width: 0.7,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isRead) ...[
                  Icon(
                    Icons.schedule_rounded,
                    size: 11.5,
                    color: palette.accentIcon,
                  ),
                  const SizedBox(width: 4),
                ],
                Text(
                  trailingText,
                  style: TextStyle(
                    color: isRead ? palette.accentIcon : palette.textSecondary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyStatusCard extends StatelessWidget {
  const _EmptyStatusCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.palette,
    required this.spec,
    this.celebratory = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final JadeGlassPalette palette;
  final ShopSuiteSpec spec;
  final bool celebratory;

  @override
  Widget build(BuildContext context) {
    final accent = spec.accent(palette.isDark);
    return Center(
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 26),
        decoration: BoxDecoration(
          color: palette.glassCardBg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: celebratory
                ? accent.withValues(alpha: 0.36)
                : palette.glassCardBorder,
            width: 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    accent.withValues(alpha: 0.22),
                    spec.highlight.withValues(alpha: 0.34),
                  ],
                ),
              ),
              alignment: Alignment.center,
              child: Icon(icon, color: accent, size: 24),
            ),
            const SizedBox(height: 10),
            Text(
              title,
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: palette.textSecondary,
                fontSize: 12.5,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CloseSheetButton extends StatelessWidget {
  const _CloseSheetButton({
    required this.palette,
    required this.spec,
    required this.onPressed,
  });

  final JadeGlassPalette palette;
  final ShopSuiteSpec spec;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final accent = spec.accent(palette.isDark);
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        minimumSize: const Size(double.infinity, 46),
        backgroundColor: Color.alphaBlend(
          accent.withValues(alpha: palette.isDark ? 0.14 : 0.08),
          palette.glassCardBg,
        ),
        foregroundColor: palette.textPrimary,
        elevation: 0,
        shadowColor: Colors.transparent,
        side: BorderSide(
          color: accent.withValues(alpha: 0.22),
          width: 1,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
      child: const Text('关闭'),
    );
  }
}

class _StaggerReveal extends StatelessWidget {
  const _StaggerReveal({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final delayFraction = (index * 0.08).clamp(0.0, 0.45);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: Duration(milliseconds: 260 + index * 45),
      curve: Interval(delayFraction, 1.0, curve: Curves.easeOutCubic),
      builder: (context, value, inner) => Opacity(
        opacity: value.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, (1 - value) * 10),
          child: inner,
        ),
      ),
      child: child,
    );
  }
}

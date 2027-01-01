import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/getGroupInfoAPI.dart';
import '../../app/theme/app_colors.dart';
import '../../core/cache/app_image_cache.dart';
import '../../core/config/refresh_intervals.dart';
import '../../features/groups/data/group_data_cache.dart';
import '../../model/groupInfoModel.dart';
import '../../shared/widgets/jade_glass_scaffold.dart';
import '../../shared/widgets/photo_preview.dart';
import '../../utils/gloabl.dart';

class GroupChat {
  final int groupId;
  final String name;
  final String avatar;
  final String previousAvatar;
  final String creatorId;
  final String description;

  GroupChat({
    required this.groupId,
    required this.name,
    required this.avatar,
    required this.previousAvatar,
    this.creatorId = '',
    this.description = '',
  });

  factory GroupChat.fromGroupInfoModel(GroupInfoModel model) {
    return GroupChat(
      groupId: model.groupId,
      name: model.groupName,
      avatar: model.groupAvatar,
      previousAvatar: '',
      creatorId: model.creatorId,
      description: model.description,
    );
  }
}

class GroupChatListPage extends StatefulWidget {
  const GroupChatListPage({
    super.key,
    this.initialGroups = const [],
    this.autoRefresh = true,
    this.currentUserName,
    this.groupDataCache,
  });

  final List<GroupChat> initialGroups;
  final bool autoRefresh;
  final String? currentUserName;
  final GroupDataCache? groupDataCache;

  @override
  _GroupChatListPageState createState() => _GroupChatListPageState();
}

class _GroupChatListPageState extends State<GroupChatListPage> {
  final GlobalUtil globalUtil = GlobalUtil();
  List<GroupChat> _groupChats = [];
  final Map<String, String> previousAvatars = {};
  final TextEditingController _searchController = TextEditingController();
  List<GroupChat> _filteredGroupChats = [];
  Timer? _timer;
  static final Map<String, String> _avatarCache = {};
  late final GroupDataCache _groupDataCache =
      widget.groupDataCache ?? GroupDataCache();

  @override
  void initState() {
    super.initState();
    _groupChats = widget.initialGroups.isNotEmpty
        ? List<GroupChat>.from(widget.initialGroups)
        : _mapGroups(
            _groupDataCache.loadGroups(
              widget.currentUserName ?? globalUtil.userName ?? '',
            ),
          );
    _filteredGroupChats = List<GroupChat>.from(_groupChats);
    if (widget.autoRefresh) {
      _fetchGroups();
      _timer = RefreshIntervals.background(
        RefreshIntervals.groupFallback,
        (timer) => _fetchGroups(),
      );
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _filterGroupChats(String query) {
    setState(() {
      if (query.isEmpty) {
        _filteredGroupChats = _groupChats;
      } else {
        final keyword = query.toLowerCase();
        _filteredGroupChats = _groupChats.where((group) {
          return group.name.toLowerCase().contains(keyword) ||
              group.description.toLowerCase().contains(keyword);
        }).toList();
      }
    });
  }

  int _fetchVersion = 0;

  Future<void> _fetchGroups() async {
    if (globalUtil.userName == null) {
      return;
    }

    final version = ++_fetchVersion;
    try {
      List<GroupInfoModel> groupInfoModels = await getGroups(
        globalUtil.userName!,
      );
      if (!mounted || version != _fetchVersion) return;
      final newGroups = _mapGroups(groupInfoModels);
      _groupChats = newGroups;
      _filterGroupChats(_searchController.text);
    } catch (e) {
      debugPrint('获取群聊列表失败: $e');
    }
  }

  List<GroupChat> _mapGroups(Iterable<GroupInfoModel> groupInfoModels) {
    return groupInfoModels.map((model) {
      final avatarName = model.groupAvatar;
      final groupId = model.groupId;
      String avatarURL = _getAvatarUrl(groupId.toString(), avatarName);
      final groupIdStr = groupId.toString();
      final previousAvatar = previousAvatars[groupIdStr] ?? '';
      if (avatarURL != previousAvatar && avatarURL.isNotEmpty) {
        previousAvatars[groupIdStr] = avatarURL;
      }
      return GroupChat(
        groupId: groupId,
        name: model.groupName,
        avatar: avatarURL,
        previousAvatar: previousAvatar,
        creatorId: model.creatorId,
        description: model.description,
      );
    }).toList();
  }

  String _getAvatarUrl(String groupId, String avatarName) {
    try {
      final cacheKey = '$groupId-$avatarName';
      if (_avatarCache.containsKey(cacheKey)) {
        return _avatarCache[cacheKey]!;
      } else {
        String url = globalUtil.getImageURL(groupId, avatarName);
        _avatarCache[cacheKey] = url;
        return url;
      }
    } catch (e) {
      debugPrint('获取头像 URL 异常: $e');
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return JadeGlassPageScaffold(
      title: '我的群聊',
      trailing: Tooltip(
        message: '创建群聊',
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: palette.glassCardBg,
            shape: BoxShape.circle,
            border: Border.all(color: palette.glassCardBorder, width: 1),
            boxShadow: [
              BoxShadow(
                color: palette.glassShadow,
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: _openGroupCreator,
              child: Icon(
                Icons.add_rounded,
                color: palette.accentIcon,
                size: 22,
              ),
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
            child: Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: palette.glassCardBg,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: palette.glassCardBorder, width: 1),
                boxShadow: [
                  BoxShadow(
                    color: palette.glassShadow,
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.search_rounded,
                    size: 20,
                    color: palette.textSecondary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      onChanged: _filterGroupChats,
                      textInputAction: TextInputAction.search,
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 15,
                      ),
                      decoration: InputDecoration(
                        hintText: '搜索群名称或简介',
                        hintStyle: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 15,
                        ),
                        isCollapsed: true,
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                  if (_searchController.text.isNotEmpty)
                    GestureDetector(
                      onTap: () {
                        _searchController.clear();
                        _filterGroupChats('');
                      },
                      child: Icon(
                        Icons.cancel_rounded,
                        size: 18,
                        color: palette.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              color: AppColors.primary,
              onRefresh: _fetchGroups,
              child: _buildGroupList(palette),
            ),
          ),
        ],
      ),
    );
  }

  String? get _currentUserName => widget.currentUserName ?? globalUtil.userName;

  List<GroupChat> get _managedGroups => _filteredGroupChats
      .where((group) => group.creatorId == _currentUserName)
      .toList();

  List<GroupChat> get _joinedGroups => _filteredGroupChats
      .where((group) => group.creatorId != _currentUserName)
      .toList();

  Future<void> _openGroupCreator() async {
    final created = await Navigator.pushNamed(context, '/groupCreatePage');
    if (mounted && created == true) await _fetchGroups();
  }

  void _openGroup(GroupChat group) {
    Navigator.pushNamed(
      context,
      '/groupChatDialog',
      arguments: {'groupId': group.groupId, 'groupName': group.name},
    );
  }

  Widget _buildGroupList(JadeGlassPalette palette) {
    final searching = _searchController.text.trim().isNotEmpty;
    if (_filteredGroupChats.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          12,
          8,
          12,
          MediaQuery.paddingOf(context).bottom + 24,
        ),
        children: [
          if (!searching) _buildSummaryCard(palette),
          SizedBox(height: searching ? 140 : 120),
          Center(
            child: JadeGlassCard(
              radius: 24,
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 28),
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
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.groups_outlined,
                      size: 32,
                      color: palette.accentIcon,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    searching ? '没有找到匹配的群聊' : '暂时还没有群聊',
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        12,
        6,
        12,
        MediaQuery.paddingOf(context).bottom + 28,
      ),
      children: [
        if (!searching) ...[
          _buildSummaryCard(palette),
          const SizedBox(height: 20),
        ],
        if (_managedGroups.isNotEmpty) ...[
          _buildGroupSection(
            title: '我管理的',
            groups: _managedGroups,
            palette: palette,
            showOwnerBadge: true,
          ),
          const SizedBox(height: 20),
        ],
        if (_joinedGroups.isNotEmpty)
          _buildGroupSection(
            title: '我加入的',
            groups: _joinedGroups,
            palette: palette,
          ),
      ],
    );
  }

  Widget _buildSummaryCard(JadeGlassPalette palette) {
    return JadeGlassCard(
      key: const ValueKey('group_summary_card'),
      radius: 20,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _openGroupCreator,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                JadeGlassIconBox(
                  icon: Icons.groups_2_outlined,
                  background: palette.emeraldTileBg,
                  color: palette.accentIcon,
                  size: 42,
                  iconSize: 22,
                  radius: 13,
                ),
                const SizedBox(width: 12),
                Text(
                  '共 ${_groupChats.length} 个群聊',
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: palette.emeraldTileBg,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '创建群聊',
                        style: TextStyle(
                          color: palette.accentIcon,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: palette.accentIcon,
                        size: 18,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGroupSection({
    required String title,
    required List<GroupChat> groups,
    required JadeGlassPalette palette,
    bool showOwnerBadge = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 2, 8, 9),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: title,
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                TextSpan(
                  text: '  ${groups.length}',
                  style: TextStyle(
                    color: palette.accentIcon,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
        JadeGlassCard(
          radius: 20,
          child: Column(
            children: List.generate(groups.length, (index) {
              return Column(
                children: [
                  _buildGroupRow(
                    groups[index],
                    palette: palette,
                    showOwnerBadge: showOwnerBadge,
                  ),
                  if (index < groups.length - 1)
                    Divider(
                      height: 1,
                      indent: 80,
                      endIndent: 16,
                      color: palette.divider,
                    ),
                ],
              );
            }),
          ),
        ),
      ],
    );
  }

  Widget _buildGroupRow(
    GroupChat group, {
    required JadeGlassPalette palette,
    required bool showOwnerBadge,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _openGroup(group),
        child: SizedBox(
          height: 78,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                _buildGroupAvatar(group, palette),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        group.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        group.description.trim().isEmpty
                            ? '暂无群简介'
                            : group.description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
                if (showOwnerBadge) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: palette.emeraldTileBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '群主',
                      style: TextStyle(
                        color: palette.accentIcon,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: 6),
                Icon(
                  Icons.chevron_right_rounded,
                  color: palette.textSecondary.withValues(alpha: 0.75),
                  size: 22,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGroupAvatar(GroupChat group, JadeGlassPalette palette) {
    final fallback = Container(
      color: palette.emeraldTileBg,
      alignment: Alignment.center,
      child: Icon(
        Icons.groups_rounded,
        color: palette.accentIcon,
        size: 26,
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        width: 52,
        height: 52,
        child: group.avatar.trim().isEmpty
            ? fallback
            : PhotoPreview(
                image: AppImageCache.provider(group.avatar),
                thumbnailSide: 128,
                maxDecodeSide: 256,
                placeholder: fallback,
                errorBuilder: (_, _, _) => fallback,
              ),
      ),
    );
  }
}

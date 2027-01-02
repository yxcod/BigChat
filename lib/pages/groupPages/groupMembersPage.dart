import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/getGroupMemberAPI.dart';
import '../../core/config/refresh_intervals.dart';
import '../../features/chat/domain/chat_realtime_event.dart';
import '../../features/groups/application/group_membership_verifier.dart';
import '../../features/groups/domain/group_role_policy.dart';
import '../../features/groups/presentation/group_route_registry.dart';
import '../../model/groupMemberModel.dart';
import '../../shared/widgets/app_modal.dart';
import '../../shared/widgets/jade_glass_scaffold.dart';
import '../../shared/widgets/user_avatar.dart';
import '../../utils/WebSocketManager.dart';
import '../../utils/gloabl.dart';

enum _MemberAction { changeRole, toggleMute }

class GroupMembersPage extends StatefulWidget {
  final String groupId;
  final String groupName;

  const GroupMembersPage({
    super.key,
    required this.groupId,
    required this.groupName,
  });

  @override
  _GroupMembersPageState createState() => _GroupMembersPageState();
}

class _GroupMembersPageState extends State<GroupMembersPage> {
  final TextEditingController _searchController = TextEditingController();
  List<GroupMemberModel> _groupMembers = [];
  List<GroupMemberModel> _filteredMembers = [];
  late Timer _timer;
  final globalUtil = GlobalUtil();
  static final Map<String, String> _avatarCache = {};
  int _myRole = GroupRolePolicy.member;
  WebSocketMessageSubscription? _groupEventSubscription;

  @override
  void initState() {
    super.initState();
    GroupRouteRegistry.enter(int.tryParse(widget.groupId) ?? 0);
    _groupEventSubscription = WebSocketManager().addMessageListener(
      _handleGroupEvent,
    );
    final groupId = int.tryParse(widget.groupId) ?? 0;
    _groupMembers = globalUtil.getGroupMembers(groupId);
    _filteredMembers = _groupMembers;
    _fetchGroupMembers();
    _timer = RefreshIntervals.background(
      RefreshIntervals.groupFallback,
      (timer) => _fetchGroupMembers(),
    );
  }

  @override
  void dispose() {
    GroupRouteRegistry.leave(int.tryParse(widget.groupId) ?? 0);
    _groupEventSubscription?.cancel();
    _timer.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchGroupMembers() async {
    try {
      int groupIdInt = int.parse(widget.groupId);
      List<GroupMemberModel> members = await getGroupMembers(groupIdInt);
      if (members.isNotEmpty) globalUtil.addGroupMembers(groupIdInt, members);

      final currentUserId = globalUtil.userName?.trim() ?? '';
      if (currentUserId.isEmpty) return;
      final membership = await resolveGroupMembership(
        userId: currentUserId,
        groupId: groupIdInt,
        members: members,
      );
      if (!membership.hasAccess) return;
      final myRole =
          membership.currentMember?.role ??
          (membership.visibleGroup?.creatorId == currentUserId
              ? GroupRolePolicy.owner
              : GroupRolePolicy.member);

      if (!mounted) return;
      setState(() {
        if (members.isNotEmpty) {
          _groupMembers = members;
          _filterMembers(_searchController.text);
        }
        _myRole = myRole;
      });
    } catch (e) {
      debugPrint('获取群成员失败: $e');
    }
  }

  void _handleGroupEvent(dynamic rawMessage) {
    if (rawMessage is! Map<String, dynamic>) return;
    final event = ChatRealtimeEvent.parse(rawMessage);
    if (event.groupId == int.tryParse(widget.groupId) &&
        (event.type == ChatRealtimeEventType.groupMemberRoleUpdated ||
            event.type == ChatRealtimeEventType.groupMemberMuteUpdated)) {
      unawaited(_fetchGroupMembers());
    }
  }

  Future<void> _showMemberActions(GroupMemberModel member) async {
    final canChangeRole = GroupRolePolicy.canChangeRole(
      actorRole: _myRole,
      targetRole: member.role,
    );
    final canMute = GroupRolePolicy.canMute(
      actorRole: _myRole,
      targetRole: member.role,
    );
    if (!canChangeRole && !canMute) {
      return;
    }
    final promote = member.role == GroupRolePolicy.member;
    final action = await showAppMenu<_MemberAction>(
      context: context,
      title: '成员管理',
      items: (sheetContext) {
        final palette = JadeGlassPalette.of(sheetContext);
        final muteColor = member.isMuted
            ? palette.accentIcon
            : palette.dangerFg;
        final muteBg = member.isMuted
            ? palette.emeraldTileBg
            : palette.dangerTileBg;
        return [
          if (canChangeRole)
            ListTile(
              leading: JadeGlassIconBox(
                icon: Icons.admin_panel_settings_outlined,
                background: palette.emeraldTileBg,
                color: palette.accentIcon,
                size: 36,
                iconSize: 19,
                radius: 11,
              ),
              title: Text(
                promote ? '设为管理员' : '取消管理员',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              trailing: Icon(
                Icons.chevron_right_rounded,
                size: 19,
                color: palette.textSecondary,
              ),
              onTap: () => Navigator.pop(sheetContext, _MemberAction.changeRole),
            ),
          if (canMute)
            ListTile(
              leading: JadeGlassIconBox(
                icon: member.isMuted
                    ? Icons.volume_up_outlined
                    : Icons.volume_off_outlined,
                background: muteBg,
                color: muteColor,
                size: 36,
                iconSize: 19,
                radius: 11,
              ),
              title: Text(
                member.isMuted ? '取消禁言' : '禁言',
                style: TextStyle(
                  color: muteColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
              trailing: Icon(
                Icons.chevron_right_rounded,
                size: 19,
                color: muteColor.withValues(alpha: 0.65),
              ),
              onTap: () => Navigator.pop(sheetContext, _MemberAction.toggleMute),
            ),
        ];
      },
    );
    if (action == null) return;

    try {
      final code = action == _MemberAction.changeRole
          ? await updateGroupMemberRole(
              member.userId,
              int.parse(widget.groupId),
              promote ? GroupRolePolicy.administrator : GroupRolePolicy.member,
            )
          : await updateGroupMemberMute(
              member.userId,
              int.parse(widget.groupId),
              !member.isMuted,
            );
      if (code != 100) throw Exception('服务器返回错误码 $code');
      await _fetchGroupMembers();
      if (!mounted) return;
      final successMessage = switch (action) {
        _MemberAction.changeRole => promote ? '已设为管理员' : '已取消管理员',
        _MemberAction.toggleMute => member.isMuted ? '已取消禁言' : '已禁言',
      };
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(successMessage),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('修改群成员设置失败：$error'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  void _filterMembers(String query) {
    final trimmed = query.trim().toLowerCase();
    if (trimmed.isEmpty) {
      _filteredMembers = _groupMembers;
    } else {
      _filteredMembers = _groupMembers.where((member) {
        return member.groupNickName.toLowerCase().contains(trimmed) ||
            member.userId.toLowerCase().contains(trimmed);
      }).toList();
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return JadeGlassPageScaffold(
      title: '群聊成员 (${_groupMembers.length})',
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
                      onChanged: (query) {
                        setState(() => _filterMembers(query));
                      },
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 15,
                      ),
                      decoration: InputDecoration(
                        hintText: '搜索群成员昵称或账号',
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
                        setState(() => _filterMembers(''));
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
            child: _filteredMembers.isEmpty
                ? Center(
                    child: JadeGlassCard(
                      radius: 22,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 28,
                        vertical: 26,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              color: palette.emeraldTileBg,
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              Icons.person_search_rounded,
                              size: 28,
                              color: palette.accentIcon,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _searchController.text.trim().isNotEmpty
                                ? '未找到匹配的群成员'
                                : '暂无群成员',
                            style: TextStyle(
                              color: palette.textSecondary,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: EdgeInsets.fromLTRB(
                      12,
                      4,
                      12,
                      MediaQuery.paddingOf(context).bottom + 24,
                    ),
                    itemCount: _filteredMembers.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 9),
                    itemBuilder: (context, index) {
                      final member = _filteredMembers[index];
                      final manageable = GroupRolePolicy.canManageTarget(
                        actorRole: _myRole,
                        targetRole: member.role,
                      );
                      return JadeGlassCard(
                        radius: 18,
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: manageable
                                ? () => _showMemberActions(member)
                                : null,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              child: Row(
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
                                    child: UserAvatar(
                                      imageUrl: _getAvatarUrl(member),
                                      radius: 23,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                member.groupNickName,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: palette.textPrimary,
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 7),
                                            _buildRoleBadge(
                                              member.role,
                                              palette,
                                            ),
                                            if (member.isMuted) ...[
                                              const SizedBox(width: 5),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                      vertical: 2,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: palette.dangerTileBg,
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                ),
                                                child: Text(
                                                  '已禁言',
                                                  style: TextStyle(
                                                    color: palette.dangerFg,
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '账号：${member.userId}',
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
                                  if (manageable) ...[
                                    const SizedBox(width: 6),
                                    Icon(
                                      Icons.chevron_right_rounded,
                                      color: palette.textSecondary,
                                      size: 21,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  String _getAvatarUrl(GroupMemberModel member) {
    try {
      String userId = member.userId;
      String avatarName = member.avatar.isNotEmpty ? member.avatar : 'head.jpg';
      String newAvatarUrl = globalUtil.getImageURL(userId, avatarName);
      if (_avatarCache[userId] != newAvatarUrl) {
        _avatarCache[userId] = newAvatarUrl;
      }
      return _avatarCache[userId]!;
    } catch (e) {
      debugPrint('获取头像 URL 失败: $e');
      return '';
    }
  }

  Widget _buildRoleBadge(int role, JadeGlassPalette palette) {
    final (text, fg, bg) = switch (role) {
      2 => (
        '群主',
        palette.isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309),
        palette.isDark ? const Color(0x28F59E0B) : const Color(0xFFFEF3C7),
      ),
      1 => ('管理员', palette.accentIcon, palette.emeraldTileBg),
      _ => ('成员', palette.slateIcon, palette.slateTileBg),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: fg,
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

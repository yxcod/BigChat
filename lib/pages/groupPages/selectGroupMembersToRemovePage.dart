import 'package:flutter/material.dart';

import '../../api/getGroupMemberAPI.dart';
import '../../app/theme/app_colors.dart';
import '../../features/groups/application/group_membership_verifier.dart';
import '../../features/groups/domain/group_role_policy.dart';
import '../../features/groups/presentation/group_route_registry.dart';
import '../../model/groupMemberModel.dart';
import '../../shared/widgets/app_modal.dart';
import '../../shared/widgets/jade_glass_scaffold.dart';
import '../../shared/widgets/user_avatar.dart';
import '../../utils/gloabl.dart';

class SelectGroupMembersToRemovePage extends StatefulWidget {
  final String groupId;

  const SelectGroupMembersToRemovePage({super.key, required this.groupId});

  @override
  _SelectGroupMembersToRemovePageState createState() =>
      _SelectGroupMembersToRemovePageState();
}

class _SelectGroupMembersToRemovePageState
    extends State<SelectGroupMembersToRemovePage> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  List<GroupMemberModel> _allMembers = [];
  List<GroupMemberModel> _filteredMembers = [];
  final List<GroupMemberModel> _selectedMembers = [];
  List<String> _alphabetList = [];
  Map<String, List<GroupMemberModel>> _membersByAlphabet = {};
  Map<String, GlobalKey> _alphabetKeys = {};
  bool _isLoading = true;
  int _actorRole = GroupRolePolicy.member;

  @override
  void initState() {
    super.initState();
    GroupRouteRegistry.enter(int.tryParse(widget.groupId) ?? 0);
    _loadData();
  }

  @override
  void dispose() {
    GroupRouteRegistry.leave(int.tryParse(widget.groupId) ?? 0);
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    await _fetchGroupMembers();
    if (!mounted) return;
    _loadMembers();
    setState(() {
      _isLoading = false;
    });
  }

  Future<void> _fetchGroupMembers() async {
    try {
      int? groupIdInt = int.tryParse(widget.groupId);
      if (groupIdInt == null) {
        throw Exception('无效的群 ID 格式');
      }

      List<GroupMemberModel> members = await getGroupMembers(groupIdInt);

      final currentUserName = GlobalUtil().userName?.trim() ?? '';
      if (currentUserName.isEmpty) return;
      final membership = await resolveGroupMembership(
        userId: currentUserName,
        groupId: groupIdInt,
        members: members,
      );
      if (membership.removalConfirmed) {
        if (mounted) {
          showAppDialog(
            context: context,
            barrierDismissible: false,
            builder: (context) => AppDialog(
              title: const Text('提示'),
              content: const Text('您已被移除出群聊'),
              actions: [
                AppModalAction(
                  onPressed: () {
                    Navigator.of(context).popUntil((route) => route.isFirst);
                  },
                  child: const Text('确定'),
                ),
              ],
            ),
          );
        }
        return;
      }

      _actorRole =
          membership.currentMember?.role ??
          (membership.visibleGroup?.creatorId == currentUserName
              ? GroupRolePolicy.owner
              : GroupRolePolicy.member);

      if (!mounted) return;
      setState(() {
        _allMembers = members;
      });
    } catch (e) {
      debugPrint('获取群成员列表失败: $e');
      _allMembers = [];
    }
  }

  void _groupByAlphabet(List<GroupMemberModel> list) {
    _membersByAlphabet = {};
    _alphabetList = [];
    _alphabetKeys = {};

    for (var member in list) {
      String firstChar = member.groupNickName.isNotEmpty
          ? member.groupNickName[0].toUpperCase()
          : '#';
      if (!RegExp(r'[A-Z]').hasMatch(firstChar)) {
        firstChar = '#';
      }

      if (!_membersByAlphabet.containsKey(firstChar)) {
        _membersByAlphabet[firstChar] = [];
        _alphabetList.add(firstChar);
        _alphabetKeys[firstChar] = GlobalKey();
      }
      _membersByAlphabet[firstChar]!.add(member);
    }

    _alphabetList.sort((a, b) {
      if (a == '#') return 1;
      if (b == '#') return -1;
      return a.compareTo(b);
    });
  }

  void _loadMembers() {
    String? currentUserName = GlobalUtil().userName;

    List<GroupMemberModel> filteredMembers = _allMembers.where((member) {
      return member.userId != currentUserName &&
          GroupRolePolicy.canRemove(
            actorRole: _actorRole,
            targetRole: member.role,
          );
    }).toList();

    _filteredMembers = filteredMembers;
    _groupByAlphabet(_filteredMembers);
  }

  void _filterMembers(String query) {
    final currentUserName = GlobalUtil().userName;
    final trimmed = query.trim().toLowerCase();
    _filteredMembers = _allMembers.where((member) {
      final eligible =
          member.userId != currentUserName &&
          GroupRolePolicy.canRemove(
            actorRole: _actorRole,
            targetRole: member.role,
          );
      if (!eligible) return false;
      if (trimmed.isEmpty) return true;
      return member.groupNickName.toLowerCase().contains(trimmed) ||
          member.userId.toLowerCase().contains(trimmed);
    }).toList();

    _groupByAlphabet(_filteredMembers);
    setState(() {});
  }

  void _toggleMemberSelection(GroupMemberModel member) {
    setState(() {
      if (_selectedMembers.contains(member)) {
        _selectedMembers.remove(member);
      } else {
        _selectedMembers.add(member);
      }
    });
  }

  void _confirmSelection() async {
    try {
      List<String> selectedUserIds = _selectedMembers
          .map((member) => member.userId)
          .toList();

      if (selectedUserIds.isEmpty) {
        throw Exception('请至少选择一个成员');
      }

      final groupIdInt = int.tryParse(widget.groupId);
      if (groupIdInt == null) {
        throw Exception('无效的群 ID 格式');
      }

      int code = await minuGroup(groupIdInt, selectedUserIds);

      if (code == 100) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('移除群成员成功'),
              duration: Duration(seconds: 2),
            ),
          );

          setState(() {
            _allMembers.removeWhere(
              (member) => _selectedMembers.contains(member),
            );
            _loadMembers();
            _selectedMembers.clear();
          });

          Navigator.pop(context, _selectedMembers);
        }
      } else {
        throw Exception('移除群成员失败，错误码: $code');
      }
    } catch (e) {
      debugPrint('移除群成员失败: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('移除群成员失败: $e'),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }

  void _scrollToAlphabet(String alphabet) {
    if (_alphabetKeys.containsKey(alphabet)) {
      final key = _alphabetKeys[alphabet];
      final targetContext = key?.currentContext;
      if (targetContext != null) {
        Scrollable.ensureVisible(
          targetContext,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOut,
        );
      }
    }
  }

  String _memberAvatarUrl(GroupMemberModel member) {
    final avatarName = member.avatar.isNotEmpty ? member.avatar : 'head.jpg';
    try {
      return GlobalUtil().getImageURL(member.userId, avatarName);
    } catch (_) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final hasSelection = _selectedMembers.isNotEmpty;

    return JadeGlassPageScaffold(
      title: '选择要移除的成员',
      leading: Tooltip(
        message: '关闭',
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
              onTap: () => Navigator.pop(context),
              child: Icon(
                Icons.close_rounded,
                size: 18,
                color: palette.textPrimary,
              ),
            ),
          ),
        ),
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
                  child: Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: palette.glassCardBg,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: palette.glassCardBorder,
                        width: 1,
                      ),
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
                            onChanged: _filterMembers,
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontSize: 15,
                            ),
                            decoration: InputDecoration(
                              hintText: '搜索成员昵称或账号',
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
                              _filterMembers('');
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
                  child: _alphabetList.isEmpty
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
                                    color: palette.slateTileBg,
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  child: Icon(
                                    Icons.person_off_outlined,
                                    size: 28,
                                    color: palette.slateIcon,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  _searchController.text.trim().isNotEmpty
                                      ? '未找到可移除的成员'
                                      : '暂无可移除的群成员',
                                  style: TextStyle(
                                    color: palette.textSecondary,
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      : Stack(
                          children: [
                            ListView.builder(
                              controller: _scrollController,
                              padding: const EdgeInsets.fromLTRB(12, 4, 24, 16),
                              itemCount: _alphabetList.length,
                              itemBuilder: (context, index) {
                                final alphabet = _alphabetList[index];
                                final members = _membersByAlphabet[alphabet]!;

                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      key: _alphabetKeys[alphabet],
                                      padding: const EdgeInsets.fromLTRB(
                                        8,
                                        8,
                                        8,
                                        6,
                                      ),
                                      child: Text(
                                        alphabet,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: palette.accentIcon,
                                        ),
                                      ),
                                    ),
                                    JadeGlassCard(
                                      radius: 20,
                                      child: Column(
                                        children: [
                                          for (
                                            var i = 0;
                                            i < members.length;
                                            i++
                                          ) ...[
                                            if (i > 0)
                                              Divider(
                                                height: 1,
                                                indent: 66,
                                                endIndent: 16,
                                                color: palette.divider,
                                              ),
                                            _buildMemberRow(
                                              members[i],
                                              palette,
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                            Positioned(
                              right: 2,
                              top: 8,
                              bottom: 8,
                              child: SizedBox(
                                width: 20,
                                child: ListView.builder(
                                  itemCount: _alphabetList.length,
                                  itemBuilder: (context, index) {
                                    return GestureDetector(
                                      onTap: () => _scrollToAlphabet(
                                        _alphabetList[index],
                                      ),
                                      child: SizedBox(
                                        height: 20,
                                        child: Center(
                                          child: Text(
                                            _alphabetList[index],
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w600,
                                              color: palette.textSecondary,
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                    child: JadeGlassCard(
                      radius: 22,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          Text(
                            hasSelection
                                ? '已选择 ${_selectedMembers.length} 位成员'
                                : '请选择要移除的成员',
                            style: TextStyle(
                              color: hasSelection
                                  ? palette.dangerFg
                                  : palette.textSecondary,
                              fontSize: 14,
                              fontWeight: hasSelection
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                          const Spacer(),
                          FilledButton(
                            onPressed: hasSelection ? _confirmSelection : null,
                            style: FilledButton.styleFrom(
                              backgroundColor: palette.dangerFg,
                              foregroundColor: Colors.white,
                              disabledBackgroundColor: palette.slateTileBg,
                              disabledForegroundColor: palette.textSecondary,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 10,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            child: const Text(
                              '完成',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildMemberRow(GroupMemberModel member, JadeGlassPalette palette) {
    final selected = _selectedMembers.contains(member);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _toggleMemberSelection(member),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                width: 23,
                height: 23,
                decoration: BoxDecoration(
                  color: selected ? palette.dangerFg : Colors.transparent,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected
                        ? palette.dangerFg
                        : palette.textSecondary.withValues(alpha: 0.35),
                    width: 1.6,
                  ),
                ),
                alignment: Alignment.center,
                child: selected
                    ? const Icon(
                        Icons.check_rounded,
                        color: Colors.white,
                        size: 15,
                      )
                    : null,
              ),
              const SizedBox(width: 12),
              UserAvatar(imageUrl: _memberAvatarUrl(member), radius: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      member.groupNickName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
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
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../api/getGroupMemberAPI.dart';
import '../../app/theme/app_colors.dart';
import '../../features/groups/presentation/group_route_registry.dart';
import '../../model/friendInfoModel.dart';
import '../../shared/widgets/jade_glass_scaffold.dart';
import '../../shared/widgets/user_avatar.dart';
import '../../utils/gloabl.dart';

class SelectContactsPage extends StatefulWidget {
  final String groupId;

  const SelectContactsPage({super.key, required this.groupId});

  @override
  _SelectContactsPageState createState() => _SelectContactsPageState();
}

class _SelectContactsPageState extends State<SelectContactsPage> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  List<FriendInfoModel> _allFriends = [];
  List<FriendInfoModel> _filteredFriends = [];
  final List<FriendInfoModel> _selectedFriends = [];
  List<String> _alphabetList = [];
  Map<String, List<FriendInfoModel>> _friendsByAlphabet = {};
  Map<String, GlobalKey> _alphabetKeys = {};
  List<String> _groupMemberUserIds = [];
  bool _isLoading = true;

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
    _groupMemberUserIds = [];
    await _fetchGroupMembers();
    if (!mounted) return;
    _loadFriends();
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

      List<dynamic> members = await getGroupMembers(groupIdInt);
      if (!mounted) return;
      setState(() {
        _groupMemberUserIds = members
            .map((member) => (member.userId ?? '').toString())
            .toList();
      });
    } catch (e) {
      debugPrint('获取群成员列表失败: $e');
      _groupMemberUserIds = [];
    }
  }

  void _groupByAlphabet(List<FriendInfoModel> list) {
    _friendsByAlphabet = {};
    _alphabetList = [];
    _alphabetKeys = {};

    for (var friend in list) {
      final displayName = (friend.remarks?.trim().isNotEmpty == true)
          ? friend.remarks!.trim()
          : (friend.nickName ?? '');
      String firstChar = displayName.isNotEmpty
          ? displayName[0].toUpperCase()
          : '#';
      if (!RegExp(r'[A-Z]').hasMatch(firstChar)) {
        firstChar = '#';
      }

      if (!_friendsByAlphabet.containsKey(firstChar)) {
        _friendsByAlphabet[firstChar] = [];
        _alphabetList.add(firstChar);
        _alphabetKeys[firstChar] = GlobalKey();
      }
      _friendsByAlphabet[firstChar]!.add(friend);
    }

    _alphabetList.sort((a, b) {
      if (a == '#') return 1;
      if (b == '#') return -1;
      return a.compareTo(b);
    });
  }

  void _loadFriends() {
    List<FriendInfoModel> allFriends =
        GlobalUtil().userInfoModel.friendListData ?? [];

    _allFriends = allFriends.where((friend) {
      return !_groupMemberUserIds.contains(friend.userName ?? '');
    }).toList();

    _filteredFriends = _allFriends;
    _groupByAlphabet(_filteredFriends);
  }

  void _filterFriends(String query) {
    final trimmed = query.trim().toLowerCase();
    if (trimmed.isEmpty) {
      _filteredFriends = _allFriends
          .where((f) => !_groupMemberUserIds.contains(f.userName ?? ''))
          .toList();
    } else {
      _filteredFriends = _allFriends.where((friend) {
        return !_groupMemberUserIds.contains(friend.userName ?? '') &&
            ((friend.nickName?.toLowerCase().contains(trimmed) ?? false) ||
                (friend.remarks?.toLowerCase().contains(trimmed) ?? false));
      }).toList();
    }
    _groupByAlphabet(_filteredFriends);
    setState(() {});
  }

  void _toggleFriendSelection(FriendInfoModel friend) {
    setState(() {
      if (_selectedFriends.contains(friend)) {
        _selectedFriends.remove(friend);
      } else {
        _selectedFriends.add(friend);
      }
    });
  }

  void _confirmSelection() async {
    try {
      List<String> selectedUserNames = _selectedFriends
          .map((friend) => friend.userName ?? '')
          .where((userName) => userName.isNotEmpty)
          .toList();

      if (selectedUserNames.isEmpty) {
        throw Exception('请至少选择一个好友');
      }

      final groupIdInt = int.tryParse(widget.groupId);
      if (groupIdInt == null) {
        throw Exception('无效的群 ID 格式');
      }

      int code = await addGroup(
        groupIdInt,
        selectedUserNames,
        operatorId: GlobalUtil().userName ?? '',
      );

      if (code == 100) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('邀请好友进群成功'),
              duration: Duration(seconds: 2),
            ),
          );

          setState(() {
            for (var friend in _selectedFriends) {
              if (!_groupMemberUserIds.contains(friend.userName ?? '')) {
                _groupMemberUserIds.add(friend.userName ?? '');
              }
            }
          });

          Future.delayed(const Duration(milliseconds: 100), () {
            if (!mounted) return;
            setState(() {
              _loadFriends();
              _selectedFriends.clear();
            });
            Navigator.pop(context, _selectedFriends);
          });
        }
      } else {
        throw Exception('邀请好友进群失败，错误码: $code');
      }
    } catch (e) {
      debugPrint('邀请好友进群失败: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('邀请好友进群失败: $e'),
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

  String _friendAvatarUrl(FriendInfoModel friend) {
    final userName = friend.userName?.trim() ?? '';
    final avatar = friend.avatar?.trim() ?? '';
    if (userName.isEmpty || avatar.isEmpty || UserAvatar.isDefault(avatar)) {
      return '';
    }
    if (avatar.startsWith('http')) return avatar;
    try {
      return GlobalUtil().getImageURL(userName, avatar);
    } catch (_) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final hasSelection = _selectedFriends.isNotEmpty;

    return JadeGlassPageScaffold(
      title: '选择联系人',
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
                            onChanged: _filterFriends,
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontSize: 15,
                            ),
                            decoration: InputDecoration(
                              hintText: '搜索好友昵称或备注',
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
                              _filterFriends('');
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
                                    color: palette.emeraldTileBg,
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  child: Icon(
                                    Icons.person_add_alt_1_outlined,
                                    size: 28,
                                    color: palette.accentIcon,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  _searchController.text.trim().isNotEmpty
                                      ? '未找到可邀请的好友'
                                      : '暂无可邀请的好友',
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
                                final friends = _friendsByAlphabet[alphabet]!;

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
                                            i < friends.length;
                                            i++
                                          ) ...[
                                            if (i > 0)
                                              Divider(
                                                height: 1,
                                                indent: 66,
                                                endIndent: 16,
                                                color: palette.divider,
                                              ),
                                            _buildFriendRow(
                                              friends[i],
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
                                ? '已选择 ${_selectedFriends.length} 位好友'
                                : '请选择要邀请的好友',
                            style: TextStyle(
                              color: hasSelection
                                  ? palette.textPrimary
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
                              backgroundColor: const Color(0xFF10B981),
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

  Widget _buildFriendRow(FriendInfoModel friend, JadeGlassPalette palette) {
    final selected = _selectedFriends.contains(friend);
    final displayName = (friend.remarks?.trim().isNotEmpty == true)
        ? friend.remarks!.trim()
        : (friend.nickName ?? friend.userName ?? '');
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _toggleFriendSelection(friend),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                width: 23,
                height: 23,
                decoration: BoxDecoration(
                  color: selected
                      ? const Color(0xFF10B981)
                      : Colors.transparent,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected
                        ? const Color(0xFF10B981)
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
              UserAvatar(imageUrl: _friendAvatarUrl(friend), radius: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

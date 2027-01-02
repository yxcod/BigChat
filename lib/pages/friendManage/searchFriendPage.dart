import 'package:flutter/material.dart';

import '../../api/getInfoAPI.dart';
import '../../model/userInfoModel.dart';
import '../../shared/widgets/jade_glass_effects.dart';
import '../../shared/widgets/jade_glass_scaffold.dart';
import '../../shared/widgets/user_avatar.dart';
import '../../utils/gloabl.dart';
import 'addFriendRequestPage.dart';
import 'friendDetailPage.dart';

class SearchFriendPage extends StatefulWidget {
  const SearchFriendPage({
    super.key,
    this.userLoader = getUserInfoApi,
    this.currentUserLoader = getUserInfoApi,
    this.profileBuilder,
  });

  final Future<UserInfoModel> Function(String userName) userLoader;
  final Future<UserInfoModel> Function(String userName) currentUserLoader;
  final Widget Function(Map<String, dynamic> userData)? profileBuilder;

  @override
  State<SearchFriendPage> createState() => _SearchFriendPageState();
}

class _SearchFriendPageState extends State<SearchFriendPage> {
  final TextEditingController _phoneController = TextEditingController();
  final FocusNode _phoneFocusNode = FocusNode();
  Animation<double>? _routeAnimation;
  bool _initialFocusScheduled = false;

  Map<String, dynamic>? _searchResult;
  bool _isLoading = false;
  bool _isAddedFriend = false;
  String? _error;
  int _searchId = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialFocusScheduled) return;
    _initialFocusScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scheduleFocusAfterTransition();
    });
  }

  void _scheduleFocusAfterTransition() {
    final route = ModalRoute.of(context);
    if (route == null) {
      _phoneFocusNode.requestFocus();
      return;
    }
    if (route.offstage) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scheduleFocusAfterTransition();
      });
      return;
    }
    final animation = route.animation;
    if (animation == null || animation.status == AnimationStatus.completed) {
      _phoneFocusNode.requestFocus();
      return;
    }
    _routeAnimation = animation;
    animation.addStatusListener(_handleRouteAnimationStatus);
  }

  void _handleRouteAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _routeAnimation?.removeStatusListener(_handleRouteAnimationStatus);
      _routeAnimation = null;
      if (mounted) _phoneFocusNode.requestFocus();
    }
  }

  @override
  void dispose() {
    _routeAnimation?.removeStatusListener(_handleRouteAnimationStatus);
    _phoneController.dispose();
    _phoneFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return JadeGlassPageScaffold(
      title: '添加好友',
      body: SafeArea(
        top: false,
        child: CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverToBoxAdapter(
              child: TextFieldTapRegion(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _phoneFocusNode.requestFocus(),
                  child: _buildSearchSection(palette),
                ),
              ),
            ),
            if (_searchResult != null)
              SliverToBoxAdapter(child: _buildSearchResultSection(palette))
            else if (!_isLoading)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Align(
                  alignment: const Alignment(0, -.22),
                  child: _buildHint(palette),
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _queryChanged(String _) {
    // Invalidate any outstanding response even if the same text is retyped.
    setState(() {
      _searchId++;
      _searchResult = null;
      _isLoading = false;
      _error = null;
    });
  }

  Widget _buildSearchSection(JadeGlassPalette palette) {
    final canSearch = _phoneController.text.trim().isNotEmpty && !_isLoading;
    final idleFill = palette.emeraldTileBg;
    final idleText = palette.accentIcon;
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final height = 52.0 + (scale - 1).clamp(0, 2) * 20;
    final muted = palette.textSecondary;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
      height: height,
      decoration: BoxDecoration(
        color: palette.glassCardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.glassCardBorder, width: 1),
        boxShadow: [
          BoxShadow(
            color: palette.glassShadow,
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        key: const Key('friend_search_bar'),
        children: [
          Icon(Icons.search_rounded, size: 22, color: muted),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _phoneController,
              focusNode: _phoneFocusNode,
              onTapOutside: (_) => _phoneFocusNode.unfocus(),
              textInputAction: TextInputAction.search,
              autocorrect: false,
              enableSuggestions: false,
              textAlignVertical: TextAlignVertical.center,
              onChanged: _queryChanged,
              onSubmitted: (_) => _performSearch(),
              style: TextStyle(color: palette.textPrimary, fontSize: 16),
              decoration: InputDecoration(
                hint: Padding(
                  padding: const EdgeInsets.only(left: 3),
                  child: Text(
                    '全信账号或手机号',
                    style: TextStyle(color: muted, fontSize: 16),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                isCollapsed: true,
                border: InputBorder.none,
              ),
            ),
          ),
          if (_phoneController.text.isNotEmpty)
            IconButton(
              tooltip: '清除',
              onPressed: () {
                _phoneController.clear();
                _queryChanged('');
                _phoneFocusNode.requestFocus();
              },
              icon: Icon(Icons.cancel, color: muted, size: 18),
              constraints: const BoxConstraints.tightFor(width: 40, height: 44),
              padding: EdgeInsets.zero,
            )
          else
            const SizedBox(width: 6),
          SizedBox(
            width: 72,
            height: double.infinity,
            child: FilledButton(
              key: const Key('friend_search_submit'),
              onPressed: _isLoading ? null : _performSearch,
              style: FilledButton.styleFrom(
                backgroundColor: canSearch
                    ? jadePrimaryAccent(context)
                    : idleFill,
                foregroundColor: canSearch ? Colors.white : idleText,
                disabledBackgroundColor: idleFill,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: _isLoading
                  ? SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: palette.accentIcon,
                        semanticsLabel: '搜索中',
                      ),
                    )
                  : const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '搜索',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHint(JadeGlassPalette palette) {
    return RepaintBoundary(
      child: Padding(
        padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: Stack(
              children: [
                Container(
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    color: palette.emeraldTileBg,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: palette.glassCardBorder,
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: palette.glassShadow,
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    _error == null
                        ? Icons.person_rounded
                        : Icons.person_search_rounded,
                    size: 42,
                    color: palette.accentIcon,
                  ),
                ),
                if (_error == null)
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: jadePrimaryGradientColors(context),
                        ),
                        shape: BoxShape.circle,
                        border: Border.all(width: 2.5, color: palette.pageBg),
                      ),
                      child: const Padding(
                        padding: EdgeInsets.all(5),
                        child: Icon(
                          Icons.add_rounded,
                          size: 16,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Semantics(
            liveRegion: _error != null,
            child: Text(
              _error ?? '对方通过申请后，就可以开始聊天了',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: _error != null
                    ? palette.dangerFg
                    : palette.textSecondary,
              ),
            ),
          ),
        ],
      ),
    ),
    );
  }

  Widget _buildSearchResultSection(JadeGlassPalette palette) {
    final result = _searchResult!;
    final secondary = TextStyle(fontSize: 13, color: palette.textSecondary);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 2, 8, 9),
            child: Text(
              '搜索结果',
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          JadeGlassCard(
            key: const Key('search_friend_result_card'),
            radius: 20,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: _openUserProfile,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 15, 14, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildIdentity(result, secondary, palette),
                      const SizedBox(height: 12),
                      Divider(height: 1, color: palette.divider),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      '查看公开资料',
                                      style: secondary,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    size: 18,
                                    color: palette.textSecondary,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            _buildFriendAction(palette),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.shield_outlined,
                size: 16,
                color: palette.accentIcon,
              ),
              const SizedBox(width: 6),
              Flexible(child: Text('仅会展示对方公开的基本资料', style: secondary)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildIdentity(
    Map<String, dynamic> result,
    TextStyle secondary,
    JadeGlassPalette palette,
  ) {
    final nickname = result['nickname'].toString().trim();
    final signature = result['signature'].toString().trim();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(1.5),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: palette.glassCardBorder, width: 1),
          ),
          child: UserAvatar(imageUrl: result['avatar'], radius: 25),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                nickname.isEmpty ? result['userName'] : nickname,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text('账号：${result['phone']}', style: secondary),
              const SizedBox(height: 4),
              Text(
                _profileMeta,
                style: secondary,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (signature.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  signature,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: secondary,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFriendAction(JadeGlassPalette palette) {
    return SizedBox(
      width: 92,
      child: FilledButton(
        key: Key(
          _isAddedFriend
              ? 'search_friend_added_status'
              : 'search_friend_add_button',
        ),
        onPressed: _isAddedFriend ? null : _navigateToAddFriend,
        style: FilledButton.styleFrom(
          backgroundColor: jadePrimaryAccent(context),
          foregroundColor: Colors.white,
          disabledBackgroundColor: palette.slateTileBg,
          disabledForegroundColor: palette.textSecondary,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            _isAddedFriend ? '已添加' : '添加好友',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
        ),
      ),
    );
  }

  String get _profileMeta {
    final region = (_searchResult?['region'] ?? '').toString().trim();
    final genderValue = _searchResult?['gender'];
    final gender = genderValue == 1 || genderValue?.toString() == '1'
        ? '男'
        : genderValue == 2 || genderValue?.toString() == '2'
        ? '女'
        : '';
    final values = [region, gender].where((value) => value.isNotEmpty).toList();
    return values.isEmpty ? '地区未知' : values.join(' · ');
  }

  Future<void> _performSearch() async {
    final phone = _phoneController.text.trim();
    if (_isLoading) return;
    if (phone.isEmpty) {
      _phoneFocusNode.requestFocus();
      return;
    }

    if (RegExp(r'^\d+$').hasMatch(phone) && phone.length != 11) {
      setState(() => _error = '请输入 11 位手机号');
      return;
    }

    final currentUserName = GlobalUtil().userName;
    if (currentUserName != null && phone == currentUserName) {
      setState(() => _error = '不能添加自己为好友');
      return;
    }

    _phoneFocusNode.unfocus();
    final searchId = ++_searchId;
    setState(() {
      _error = null;
      _isLoading = true;
      _searchResult = null;
      _isAddedFriend = false;
    });

    try {
      final userInfo = await widget.userLoader(phone);
      if (!mounted || searchId != _searchId) return;
      final targetUserName = userInfo.userName?.trim() ?? phone;
      final isAddedFriend = await _resolveFriendship(targetUserName);
      if (!mounted || searchId != _searchId) return;

      final avatarName = userInfo.avatar ?? '';
      String avatarUrl = '';
      final globalUtil = GlobalUtil();
      if (globalUtil.token != null && avatarName.isNotEmpty) {
        try {
          avatarUrl = globalUtil.getImageURL(targetUserName, avatarName);
        } catch (error) {
          debugPrint('获取头像URL失败: $error');
        }
      }

      setState(() {
        _isLoading = false;
        _searchResult = {
          'avatar': avatarUrl,
          'nickname': userInfo.nickName ?? '',
          'phone': targetUserName,
          'userName': targetUserName,
          'signature': userInfo.signature ?? '',
          'gender': userInfo.gender,
          'region': userInfo.region,
          'isFriend': isAddedFriend,
        };
        _isAddedFriend = isAddedFriend;
      });
    } catch (error) {
      if (!mounted || searchId != _searchId) return;
      setState(() {
        _isLoading = false;
        _searchResult = null;
        _isAddedFriend = false;
        _error = error is UserNotFoundException
            ? '未找到该用户，请核对账号或手机号'
            : '搜索失败，请稍后重试';
      });
    }
  }

  Future<bool> _resolveFriendship(String targetUserName) async {
    final globalUtil = GlobalUtil();
    if (globalUtil.hasFriend(targetUserName)) return true;

    final currentUserName = globalUtil.userName?.trim() ?? '';
    if (currentUserName.isEmpty) return false;
    try {
      final refreshedUser = await widget.currentUserLoader(currentUserName);
      if (globalUtil.userName == currentUserName &&
          refreshedUser.friendListData != null) {
        globalUtil.userInfoModel = refreshedUser;
      }
    } catch (error) {
      debugPrint('刷新当前好友列表失败，使用本地好友状态: $error');
    }
    return globalUtil.hasFriend(targetUserName);
  }

  void _navigateToAddFriend() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AddFriendRequestPage(targetUser: _searchResult!),
      ),
    );
  }

  Future<void> _openUserProfile() async {
    final result = _searchResult;
    if (result == null) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            widget.profileBuilder?.call(Map.of(result)) ??
            FriendDetailPage(friendData: Map.of(result)),
      ),
    );
    if (!mounted || result != _searchResult) return;
    final targetUserName = result['userName']?.toString() ?? '';
    final latestFriendship = GlobalUtil().hasFriend(targetUserName);
    if (latestFriendship != _isAddedFriend) {
      setState(() {
        _isAddedFriend = latestFriendship;
        _searchResult!['isFriend'] = latestFriendship;
      });
    }
  }
}

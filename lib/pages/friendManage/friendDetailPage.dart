import 'dart:async';

import 'package:flutter/material.dart';
import '../../features/games/profile_game_watch.dart';
import '../../features/games/game_room.dart';
import '../../features/user_space/data/user_space_repository.dart';
import '../../features/user_space/domain/user_space.dart';
import '../../features/user_space/presentation/space_cover.dart';
import '../../shared/widgets/user_avatar.dart';
import '../../app/theme/app_theme_context.dart';
import '../../core/cache/app_image_cache.dart';
import '../../shared/widgets/photo_preview.dart';
import '../../features/moments/data/moments_repository.dart';
import '../../features/moments/data/server_moments_repository.dart';
import '../../features/moments/domain/moment.dart';
import '../../features/moments/presentation/my_moments_page.dart';
import '../../utils/gloabl.dart';
import '../../features/calls/application/call_coordinator.dart';
import '../../shared/widgets/fullscreen_image_viewer.dart';
import '../../core/media/video_media.dart';
import '../../shared/widgets/app_video_player.dart';
import '../../shared/widgets/app_back_button.dart';
import 'friendSettingsPage.dart';
import '../../model/userInfoModel.dart';
import '../../features/reporting/presentation/user_report_page.dart';

class FriendDetailPage extends StatefulWidget {
  final Map<String, dynamic> friendData;
  final MomentsRepository? momentsRepository;
  final Stream<String> Function(String userName) gameWatch;
  final Future<UserSpaceData> Function(String userName)? spaceLoader;
  final Future<UserInfoModel> Function(String userName)? profileLoader;

  const FriendDetailPage({
    super.key,
    required this.friendData,
    this.momentsRepository,
    this.profileLoader,
    this.spaceLoader,
    this.gameWatch = watchProfileGame,
  });

  @override
  State<FriendDetailPage> createState() => _FriendDetailPageState();
}

class _FriendDetailPageState extends State<FriendDetailPage>
    with WidgetsBindingObserver {
  StreamSubscription<String>? _gameWatch;
  String _playing = '';
  bool _foreground = true, _currentRoute = false;
  final GlobalUtil _globalUtil = GlobalUtil();
  late final MomentsRepository _momentsRepository;
  Moment? _latestVisibleMoment;
  bool _isLoadingMoments = true;
  bool _momentLoadFailed = false;
  UserSpaceData? _space;
  bool _loadingCover = true;
  late String _signature;
  late String _remark;
  late String _avatar;
  late int _gender;
  late String _region;

  String get _targetUserName =>
      widget.friendData['userName']?.toString().trim() ?? '';

  String get _displayName {
    final nickname = widget.friendData['nickname']?.toString().trim() ?? '';
    if (_isFriend && _remark.isNotEmpty) return _remark;
    return nickname.isEmpty ? _targetUserName : nickname;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _foreground =
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    _momentsRepository =
        widget.momentsRepository ?? ServerMomentsRepository.instance;
    _gender = int.tryParse(widget.friendData['gender']?.toString() ?? '') ?? 0;
    _region = widget.friendData['region']?.toString().trim() ?? '';
    _signature = widget.friendData['signature']?.toString().trim() ?? '';
    _remark = widget.friendData['remark']?.toString().trim() ?? '';
    _avatar = widget.friendData['avatar']?.toString().trim() ?? '';
    _loadSpaceProfile();
    _loadBasicProfile();
    _loadMomentPreview();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _currentRoute = ModalRoute.isCurrentOf(context) ?? true;
    _syncGameWatch();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed;
    if (foreground == _foreground) return;
    _foreground = foreground;
    setState(_syncGameWatch);
  }

  void _syncGameWatch() {
    if (!_foreground ||
        !_currentRoute ||
        _targetUserName.isEmpty ||
        !(_isFriend || _space?.isOwner == true)) {
      _gameWatch?.cancel();
      _gameWatch = null;
      _playing = '';
      return;
    }
    _gameWatch ??= widget.gameWatch(_targetUserName).listen((id) {
      if (!mounted || _playing == id) return;
      setState(() => _playing = id);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _gameWatch?.cancel();
    super.dispose();
  }

  Future<void> _loadSpaceProfile() async {
    try {
      if (_targetUserName.isEmpty) return;
      if (widget.spaceLoader == null && (_globalUtil.token ?? '').isEmpty) {
        return;
      }
      final loader =
          widget.spaceLoader ?? ServerUserSpaceRepository().fetchProfile;
      final space = await loader(_targetUserName);
      if (mounted && space.ownerUserName == _targetUserName) {
        setState(() => _space = space);
        _syncGameWatch();
      }
    } catch (_) {
      // A missing space or old server must not hide the base profile.
    } finally {
      if (mounted) setState(() => _loadingCover = false);
    }
  }

  Future<void> _loadBasicProfile() async {
    final loader = widget.profileLoader;
    if (_targetUserName.isEmpty || loader == null) return;
    try {
      final userInfo = await loader(_targetUserName);
      if (!mounted) return;
      setState(() {
        _gender = userInfo.gender;
        _region = userInfo.region.trim();
        if ((userInfo.avatar ?? '').trim().isNotEmpty) {
          _avatar = userInfo.avatar!.trim();
        }
        _signature = userInfo.signature?.trim() ?? '';
      });
    } catch (error) {
      debugPrint('加载用户性别和地区失败，使用已有资料: $error');
    }
  }

  Future<void> _loadMomentPreview() async {
    if (_targetUserName.isEmpty) {
      _isLoadingMoments = false;
      return;
    }
    try {
      final moments = await _momentsRepository.fetchUserMoments(
        _targetUserName,
        maxItems: _isFriend ? 1 : 20,
      );
      final visibleMoments = _isFriend
          ? moments
          : moments
                .where((moment) => moment.visibility == MomentVisibility.public)
                .toList(growable: false);
      if (!mounted) return;
      setState(() {
        _latestVisibleMoment = visibleMoments.isEmpty
            ? null
            : visibleMoments.first;
        _isLoadingMoments = false;
        _momentLoadFailed = false;
      });
    } catch (error) {
      debugPrint('加载好友动态预览失败: $error');
      if (!mounted) return;
      setState(() {
        _isLoadingMoments = false;
        _momentLoadFailed = true;
      });
    }
  }

  bool get _isFriend {
    final explicitValue = widget.friendData['isFriend'];
    if (explicitValue is bool) {
      return explicitValue;
    }
    final userName = widget.friendData['userName']?.toString() ?? '';
    final friendList = _globalUtil.userInfoModel.friendListData;
    return friendList?.any((friend) => friend.userName == userName) ?? false;
  }

  Color get _ink =>
      context.isDarkMode ? context.appTextPrimary : const Color(0xFF102039);
  Color get _accent =>
      context.isDarkMode ? const Color(0xFFACD6FF) : const Color(0xFF1255A7);
  Color get _tint =>
      context.isDarkMode ? const Color(0xFF193552) : const Color(0xFFE3F2FF);

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final header = (width * .5).clamp(170.0, 270.0);
    final avatarSize = (width * .24).clamp(76.0, 104.0);
    final space = _space;
    final games =
        <String>{
              if (_playing.isNotEmpty) _playing,
              if (space != null && (_isFriend || space.isOwner))
                ...space.recentGames,
            }
            .map((id) => BuiltInGame.catalog[id])
            .whereType<BuiltInGame>()
            .take(4)
            .toList();
    final customCover = _space?.coverImageUrl ?? '';
    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: context.appSurface,
      appBar: AppBar(
        backgroundColor: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.scrolledUnder)
              ? context.appSurface
              : Colors.transparent,
        ),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: _ink,
        leading: AppBackButton(color: _ink),
        centerTitle: true,
        title: Text(
          '个人资料',
          style: TextStyle(
            fontSize: 20,
            color: _ink,
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: [
          if (_isFriend)
            IconButton(
              icon: Icon(Icons.more_horiz, color: _ink),
              tooltip: '好友设置',
              onPressed: _openFriendSettings,
            )
          else
            IconButton(
              icon: Icon(Icons.outlined_flag_rounded, color: _ink),
              tooltip: '举报用户',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => UserReportPage(
                    userName: _targetUserName,
                    displayName: _displayName,
                  ),
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: _buildBottomActionBar(),
      body: SingleChildScrollView(
        child: Stack(
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: header + 24,
              child: SpaceCover(imageUrl: customCover, loading: _loadingCover),
            ),
            if (customCover.isNotEmpty || context.isDarkMode)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: header,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        context.appSurface.withValues(alpha: .92),
                        context.appSurface.withValues(alpha: .74),
                        context.appSurface.withValues(alpha: 0),
                      ],
                      stops: const [0, .43, 1],
                    ),
                  ),
                ),
              ),
            Container(
              margin: EdgeInsets.only(top: header),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              decoration: BoxDecoration(
                color: context.appSurface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildFriendInfoSection(avatarSize),
                  if (games.isNotEmpty) _buildGames(games),
                  _buildMomentsSection(),
                ],
              ),
            ),
            Positioned(
              top: header - avatarSize * .27,
              left: 20,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: context.appSurface,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: UserAvatar(
                    imageUrl: _resolvedAvatarUrl(),
                    radius: avatarSize / 2 - 4,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomActionBar() {
    return Container(
      decoration: BoxDecoration(
        color: context.appSurface,
        border: Border(top: BorderSide(color: context.appDivider)),
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: _buildActionButtons(),
      ),
    );
  }

  Widget _chip(IconData icon, String text, {bool region = false}) {
    final female = icon == Icons.female;
    final color = female
        ? (context.isDarkMode
              ? const Color(0xFFFFADD2)
              : const Color(0xFFAE326D))
        : _accent;
    return Container(
      decoration: BoxDecoration(
        color: female ? color.withValues(alpha: .12) : _tint,
        borderRadius: BorderRadius.circular(20),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            key: region ? const Key('profile_region_icon') : null,
            size: 17,
            color: color,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              text,
              key: region ? const Key('profile_region_label') : null,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: color, fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFriendInfoSection(double avatarSize) {
    final nickname = widget.friendData['nickname']?.toString().trim() ?? '';
    final secondary = TextStyle(color: context.appTextSecondary, fontSize: 14);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(left: avatarSize + 14),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: avatarSize * .73 - 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 3),
                Text('账号：$_targetUserName', style: secondary),
                if (_isFriend &&
                    nickname.isNotEmpty &&
                    _displayName != nickname)
                  Text(
                    '昵称：$nickname',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: secondary,
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 6,
          children: [
            if (_gender != 0)
              _chip(
                _gender == 2 ? Icons.female : Icons.male,
                userGenderLabel(_gender),
              ),
            _chip(
              Icons.location_on_outlined,
              _region.isEmpty ? '未知' : _region,
              region: true,
            ),
          ],
        ),
        if (_signature.isNotEmpty) ...[
          const SizedBox(height: 14),
          Row(
            children: [
              const RotatedBox(
                quarterTurns: 2,
                child: Icon(
                  Icons.format_quote_rounded,
                  color: Color(0xFF7EBCFF),
                  size: 21,
                ),
              ),
              const SizedBox(width: 5),
              Text('个性签名', style: secondary),
            ],
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(left: 10),
            child: Text(
              _signature,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 16, height: 1.4, color: _ink),
            ),
          ),
        ],
        const SizedBox(height: 18),
      ],
    );
  }

  TextStyle get _sectionTitle =>
      TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: _ink);

  Widget _gameIcon(BuiltInGame game, double size) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * .23),
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              'assets/images/profile/${game.id}.webp',
              fit: BoxFit.cover,
              excludeFromSemantics: true,
            ),
            if (_playing == game.id)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  key: const Key('profile_playing_badge'),
                  color: const Color(0xFF008364),
                  height: size * .29,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.circle,
                          size: 6,
                          color: Color(0xFF98FFD7),
                        ),
                        const SizedBox(width: 3),
                        const Text(
                          '正在游玩',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildGames(List<BuiltInGame> games) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Divider(height: 1, color: context.appDivider),
        const SizedBox(height: 14),
        Text('最近玩过', style: _sectionTitle),
        const SizedBox(height: 11),
        LayoutBuilder(
          builder: (context, box) {
            final size = (box.maxWidth / 4 - 10).clamp(40.0, 68.0);
            return Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: List.generate(4, (index) {
                if (index >= games.length) return SizedBox(width: size + 8);
                final game = games[index];
                return SizedBox(
                  width: size + 8,
                  child: Column(
                    children: [
                      _gameIcon(game, size),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          game.name,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: _ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            );
          },
        ),
        const SizedBox(height: 15),
      ],
    );
  }

  // 构建朋友圈区域
  Widget _buildMomentsSection() {
    final previewImages =
        _latestVisibleMoment?.mediaPaths.take(6).toList() ?? const <String>[];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.only(top: 10),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: context.appDivider)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            key: const Key('friend_moments_section'),
            borderRadius: BorderRadius.circular(10),
            onTap: _viewAllMoments,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Expanded(child: Text('动态', style: _sectionTitle)),
                  Text(
                    '查看全部',
                    style: TextStyle(
                      fontSize: 14,
                      color: context.appTextSecondary,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(Icons.chevron_right, color: context.appTextSecondary),
                ],
              ),
            ),
          ),
          if (_isLoadingMoments ||
              _momentLoadFailed ||
              _latestVisibleMoment != null)
            const SizedBox(height: 6),
          if (_isLoadingMoments)
            const SizedBox(
              height: 72,
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else if (_momentLoadFailed)
            GestureDetector(
              onTap: _viewAllMoments,
              child: _buildMomentStatus('动态加载失败，点击进入空间重试'),
            )
          else if (_latestVisibleMoment == null)
            const SizedBox.shrink()
          else ...[
            if (previewImages.isNotEmpty)
              GridView.builder(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: 6,
                  mainAxisSpacing: 6,
                  childAspectRatio: .68,
                ),
                itemCount: previewImages.length,
                itemBuilder: (context, index) =>
                    isVideoPath(previewImages[index])
                    ? AppVideoPreview(
                        source: previewImages[index],
                        width: double.infinity,
                        height: double.infinity,
                      )
                    : GestureDetector(
                        onTap: () => showFullscreenPhoto(
                          context,
                          previewImages[index],
                          thumbnailSide: 320,
                        ),
                        child: ClipRRect(
                          key: ValueKey('friend_moment_preview_image_$index'),
                          borderRadius: BorderRadius.circular(10),
                          child: PhotoPreview(
                            thumbnailSide: 320,
                            image: AppImageCache.provider(previewImages[index]),
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => ColoredBox(
                              color: Colors.grey[200]!,
                              child: Icon(
                                Icons.broken_image_outlined,
                                color: Colors.grey[400],
                              ),
                            ),
                          ),
                        ),
                      ),
              ),
            if (_latestVisibleMoment!.content.isNotEmpty) ...[
              if (previewImages.isNotEmpty) const SizedBox(height: 10),
              Text(
                _latestVisibleMoment!.content,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: context.appTextSecondary,
                  fontSize: 14,
                  height: 1.4,
                ),
              ),
            ],
            if (previewImages.isEmpty && _latestVisibleMoment!.content.isEmpty)
              _buildMomentStatus('最近一条动态暂无图片'),
          ],
        ],
      ),
    );
  }

  Widget _buildMomentStatus(String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 22),
      decoration: BoxDecoration(
        color: context.appElevatedSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.appDivider),
      ),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: TextStyle(color: context.appTextSecondary, fontSize: 14),
      ),
    );
  }

  // 构建操作按钮区域
  Widget _buildActionButtons() {
    if (!_isFriend) {
      return SizedBox(
        width: double.infinity,
        height: 48,
        child: ElevatedButton.icon(
          key: const Key('profile_add_friend_button'),
          onPressed: _addFriend,
          icon: Icon(Icons.person_add_alt_1),
          label: Text('添加好友'),
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF0875EA),
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
          ),
        ),
      );
    }
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 50,
            child: OutlinedButton.icon(
              onPressed: () => _startVideoCall(),
              icon: const Icon(Icons.videocam_outlined, size: 22),
              label: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '视频通话',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: _accent,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                backgroundColor: _tint,
                side: BorderSide.none,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: SizedBox(
            height: 50,
            child: ElevatedButton.icon(
              onPressed: () => _sendMessage(),
              icon: const Icon(Icons.chat_bubble_outline, size: 20),
              label: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '发消息',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ),
              style: ElevatedButton.styleFrom(
                elevation: 0,
                backgroundColor: const Color(0xFF0875EA),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _addFriend() {
    Navigator.pushNamed(
      context,
      '/addFriendRequestPage',
      arguments: {
        'avatar': _resolvedAvatarUrl(),
        'nickname': widget.friendData['nickname'] ?? '',
        'phone': widget.friendData['userName'] ?? '',
        'signature': _signature,
      },
    );
  }

  Future<void> _openFriendSettings() async {
    final result = await Navigator.push<FriendSettingsResult>(
      context,
      MaterialPageRoute(
        builder: (_) => FriendSettingsPage(
          friendData: {...widget.friendData, 'remark': _remark},
        ),
      ),
    );
    if (!mounted) return;

    final cachedRemark = _globalUtil
        .getFriendInfoByUserName(_targetUserName)
        .remarks
        ?.trim();
    setState(() {
      _remark = result?.remark ?? cachedRemark ?? _remark;
    });
    if (result?.friendDeleted == true) {
      Navigator.pop(context, true);
    }
  }

  // 查看全部朋友圈
  void _viewAllMoments() {
    if (_targetUserName.isEmpty) {
      _showMessage('用户信息不完整');
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MyMomentsPage(
          repository: _momentsRepository,
          userId: _targetUserName,
          displayName: _displayName,
          avatarUrl: _resolvedAvatarUrl(),
          allowPublishing: false,
          pageTitle: '$_displayName的空间',
          visibilityFilter: _isFriend ? null : MomentVisibility.public,
          gender: userGenderLabel(_gender),
          region: _region,
          signature: _signature,
        ),
      ),
    );
  }

  // 发送信息
  void _sendMessage() {
    Navigator.pushNamed(
      context,
      '/chatDialog',
      arguments: widget.friendData['userName'],
    );
  }

  // 发起视频通话
  Future<void> _startVideoCall() async {
    String friendUserName = widget.friendData['userName'] ?? '';
    if (friendUserName.isEmpty) {
      _showMessage('获取好友信息失败');
      return;
    }

    final started = await CallCoordinator.instance.startPrivateCall(
      peerId: friendUserName,
      peerName: _displayName,
    );
    if (!started && mounted) _showMessage('当前无法发起视频通话，请检查网络或结束现有通话');
  }

  String _resolvedAvatarUrl() {
    String avatarUrl = _avatar;
    if (UserAvatar.isDefault(avatarUrl)) return '';
    if (avatarUrl.isNotEmpty &&
        !avatarUrl.startsWith('http://') &&
        !avatarUrl.startsWith('https://')) {
      try {
        avatarUrl = _globalUtil.getImageURL(_targetUserName, avatarUrl);
      } catch (error) {
        debugPrint('生成资料页头像地址失败: $error');
        avatarUrl = '';
      }
    }
    return avatarUrl;
  }

  // 显示提示信息
  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: Duration(seconds: 2)),
    );
  }
}

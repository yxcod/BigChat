import 'package:flutter_base/features/star_shop/shop.dart';
import 'package:flutter_base/features/star_shop/skin.dart';
import 'package:flutter_base/features/star_shop/space_theme_fx.dart';
import 'package:flutter_base/features/star_shop/themed_icons.dart';
import 'package:flutter_base/features/spark/spark_store.dart';
import 'package:flutter_base/features/spark/spark_widgets.dart';
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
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
import '../../utils/storageUtil.dart';
import '../../features/calls/application/call_coordinator.dart';
import '../../shared/widgets/fullscreen_image_viewer.dart';
import '../../core/media/video_media.dart';
import '../../shared/widgets/app_video_player.dart';
import '../../shared/widgets/app_back_button.dart';
import '../../shared/widgets/jade_glass_effects.dart';
import '../../shared/widgets/jade_glass_scaffold.dart';
import 'friendSettingsPage.dart';
import '../../model/userInfoModel.dart';
import '../../features/reporting/presentation/user_report_page.dart';

/// Cached snapshot of a visited user's profile, space header, recent games,
/// and latest visible moment preview for instant Frame-0 rendering with silent
/// background revalidation (stale-while-revalidate).
class FriendProfileSnapshot {
  const FriendProfileSnapshot({
    this.nickname = '',
    this.avatar = '',
    this.signature = '',
    this.gender = 0,
    this.region = '',
    this.space,
    this.hasLoadedSpace = false,
    this.latestMoment,
    this.hasLoadedMoments = false,
    this.momentsForFriend = false,
  });

  final String nickname;
  final String avatar;
  final String signature;
  final int gender;
  final String region;
  final UserSpaceData? space;
  final bool hasLoadedSpace;
  final Moment? latestMoment;
  final bool hasLoadedMoments;
  final bool momentsForFriend;

  FriendProfileSnapshot copyWith({
    String? nickname,
    String? avatar,
    String? signature,
    int? gender,
    String? region,
    UserSpaceData? space,
    bool clearSpace = false,
    bool? hasLoadedSpace,
    Moment? latestMoment,
    bool clearLatestMoment = false,
    bool? hasLoadedMoments,
    bool? momentsForFriend,
  }) => FriendProfileSnapshot(
    nickname: nickname ?? this.nickname,
    avatar: avatar ?? this.avatar,
    signature: signature ?? this.signature,
    gender: gender ?? this.gender,
    region: region ?? this.region,
    space: clearSpace ? null : (space ?? this.space),
    hasLoadedSpace: hasLoadedSpace ?? this.hasLoadedSpace,
    latestMoment: clearLatestMoment
        ? null
        : (latestMoment ?? this.latestMoment),
    hasLoadedMoments: hasLoadedMoments ?? this.hasLoadedMoments,
    momentsForFriend: momentsForFriend ?? this.momentsForFriend,
  );
}

class FriendProfileSnapshotCache {
  FriendProfileSnapshotCache._();
  static final FriendProfileSnapshotCache instance =
      FriendProfileSnapshotCache._();

  static const String _diskPrefix = 'friend_profile_basic_v1_';
  static const int _maxEntries = 120;

  String _owner = '';
  bool _diskLoaded = false;
  final Map<String, FriendProfileSnapshot> _entries = {};

  void _ensureOwner() {
    final owner = (GlobalUtil().userName ?? '').trim();
    if (owner == _owner) return;
    _owner = owner;
    _diskLoaded = false;
    _entries.clear();
  }

  void _ensureDiskLoaded() {
    _ensureOwner();
    if (_diskLoaded || _owner.isEmpty) return;
    _diskLoaded = true;
    try {
      final raw = StorageUtil.getString(
        '$_diskPrefix${Uri.encodeComponent(_owner)}',
      );
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      decoded.forEach((k, v) {
        final target = k.toString().trim();
        if (target.isEmpty || v is! Map || _entries.containsKey(target)) return;
        _entries[target] = FriendProfileSnapshot(
          nickname: v['n']?.toString() ?? '',
          signature: v['s']?.toString() ?? '',
          gender: (v['g'] as num?)?.toInt() ?? 0,
          region: v['r']?.toString() ?? '',
        );
      });
    } catch (_) {}
  }

  void _persistBasicDisk() {
    if (_owner.isEmpty) return;
    try {
      final payload = <String, Map<String, dynamic>>{};
      final keys = _entries.keys.toList();
      final start = keys.length > _maxEntries ? keys.length - _maxEntries : 0;
      for (final target in keys.sublist(start)) {
        final snap = _entries[target]!;
        if (snap.nickname.isEmpty &&
            snap.signature.isEmpty &&
            snap.gender == 0 &&
            snap.region.isEmpty) {
          continue;
        }
        // Only persist non-sensitive public basic fields (never signed URLs).
        payload[target] = {
          'n': snap.nickname,
          's': snap.signature,
          'g': snap.gender,
          'r': snap.region,
        };
      }
      unawaited(
        StorageUtil.setString(
          '$_diskPrefix${Uri.encodeComponent(_owner)}',
          jsonEncode(payload),
        ),
      );
    } catch (_) {}
  }

  FriendProfileSnapshot? read(String targetUserName) {
    final key = targetUserName.trim();
    if (key.isEmpty) return null;
    _ensureDiskLoaded();
    return _entries[key];
  }

  void saveBasic(
    String targetUserName, {
    String? nickname,
    String? avatar,
    String? signature,
    int? gender,
    String? region,
  }) {
    final key = targetUserName.trim();
    if (key.isEmpty) return;
    _ensureDiskLoaded();
    final prev = _entries[key] ?? const FriendProfileSnapshot();
    final next = prev.copyWith(
      nickname: nickname != null && nickname.isNotEmpty ? nickname : null,
      avatar: avatar != null && avatar.isNotEmpty ? avatar : null,
      signature: signature,
      gender: gender,
      region: region,
    );
    _entries.remove(key);
    _entries[key] = next;
    while (_entries.length > _maxEntries) {
      _entries.remove(_entries.keys.first);
    }
    _persistBasicDisk();
  }

  void saveSpace(String targetUserName, UserSpaceData space) {
    final key = targetUserName.trim();
    if (key.isEmpty) return;
    _ensureDiskLoaded();
    final prev = _entries[key] ?? const FriendProfileSnapshot();
    _entries.remove(key);
    _entries[key] = prev.copyWith(space: space, hasLoadedSpace: true);
    while (_entries.length > _maxEntries) {
      _entries.remove(_entries.keys.first);
    }
  }

  void saveLatestMoment(
    String targetUserName, {
    required Moment? moment,
    required bool forFriend,
  }) {
    final key = targetUserName.trim();
    if (key.isEmpty) return;
    _ensureDiskLoaded();
    final prev = _entries[key] ?? const FriendProfileSnapshot();
    _entries.remove(key);
    _entries[key] = prev.copyWith(
      latestMoment: moment,
      clearLatestMoment: moment == null,
      hasLoadedMoments: true,
      momentsForFriend: forFriend,
    );
    while (_entries.length > _maxEntries) {
      _entries.remove(_entries.keys.first);
    }
  }

  @visibleForTesting
  void resetForTest() {
    _owner = '';
    _diskLoaded = false;
    _entries.clear();
  }
}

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
  Timer? _recentGamesRefresh;
  final ScrollController _scrollController = ScrollController();
  String _playing = '';
  bool _foreground = true, _currentRoute = false;
  final GlobalUtil _globalUtil = GlobalUtil();
  late final MomentsRepository _momentsRepository;
  Moment? _latestVisibleMoment;
  bool _isLoadingMoments = true;
  bool _momentLoadFailed = false;
  bool _hadCachedMoments = false;
  UserSpaceData? _space;
  bool _loadingCover = true;
  late String _nickname;
  late String _signature;
  late String _remark;
  late String _avatar;
  late int _gender;
  late String _region;

  String get _targetUserName =>
      widget.friendData['userName']?.toString().trim() ?? '';

  String get _displayName {
    if (_isFriend && _remark.isNotEmpty) return _remark;
    return _nickname.isEmpty ? _targetUserName : _nickname;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _foreground =
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    _momentsRepository =
        widget.momentsRepository ?? ServerMomentsRepository.instance;
    final cached = FriendProfileSnapshotCache.instance.read(_targetUserName);
    final argNickname = widget.friendData['nickname']?.toString().trim() ?? '';
    final argGender = int.tryParse(widget.friendData['gender']?.toString() ?? '');
    final argRegion = widget.friendData['region']?.toString().trim() ?? '';
    final argSignature = widget.friendData['signature']?.toString().trim() ?? '';
    final argAvatar = widget.friendData['avatar']?.toString().trim() ?? '';

    _nickname = argNickname.isNotEmpty ? argNickname : (cached?.nickname ?? '');
    _gender = (argGender != null && argGender != 0)
        ? argGender
        : (cached?.gender ?? 0);
    _region = argRegion.isNotEmpty ? argRegion : (cached?.region ?? '');
    _signature = argSignature.isNotEmpty
        ? argSignature
        : (cached?.signature ?? '');
    _remark = widget.friendData['remark']?.toString().trim() ?? '';
    _avatar = argAvatar.isNotEmpty ? argAvatar : (cached?.avatar ?? '');

    if (cached != null) {
      if (cached.hasLoadedSpace) {
        _space = cached.space;
        _loadingCover = false;
      }
      if (cached.hasLoadedMoments && cached.momentsForFriend == _isFriend) {
        _latestVisibleMoment = cached.latestMoment;
        _isLoadingMoments = false;
        _hadCachedMoments = true;
      }
    }

    _loadSpaceProfile();
    _loadBasicProfile();
    _loadMomentPreview();
    if (_targetUserName.isNotEmpty) {
      unawaited(SparkStore.instance.fetchDetail(_targetUserName));
    }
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
      _recentGamesRefresh?.cancel();
      _gameWatch?.cancel();
      _gameWatch = null;
      _playing = '';
      return;
    }
    _gameWatch ??= widget.gameWatch(_targetUserName).listen((id) {
      if (!mounted || _playing == id) return;
      _recentGamesRefresh?.cancel();
      if (id.isEmpty) {
        // The exit heartbeat can arrive before the separate history write.
        // Read authorized history again instead of inferring it from presence.
        _recentGamesRefresh = Timer(const Duration(seconds: 2), _loadSpaceProfile);
      }
      setState(() => _playing = id);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _recentGamesRefresh?.cancel();
    _gameWatch?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  static bool _sameSpace(UserSpaceData? a, UserSpaceData b) {
    if (a == null) return false;
    return a.ownerUserName == b.ownerUserName &&
        a.isOwner == b.isOwner &&
        a.coverImageUrl == b.coverImageUrl &&
        listEquals(a.recentGames, b.recentGames);
  }

  static bool _sameMomentPreview(Moment? a, Moment? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null) return false;
    return a.id == b.id &&
        a.content == b.content &&
        a.visibility == b.visibility &&
        listEquals(a.mediaPaths, b.mediaPaths);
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
      if (space.ownerUserName == _targetUserName) {
        FriendProfileSnapshotCache.instance.saveSpace(_targetUserName, space);
        if (mounted && !_sameSpace(_space, space)) {
          setState(() => _space = space);
          _syncGameWatch();
        }
      }
    } catch (_) {
      // A missing space or old server must not hide the base profile.
    } finally {
      if (mounted && _loadingCover) setState(() => _loadingCover = false);
    }
  }

  Future<void> _loadBasicProfile() async {
    final loader = widget.profileLoader;
    if (_targetUserName.isEmpty || loader == null) return;
    try {
      final userInfo = await loader(_targetUserName);
      final nextNickname = (userInfo.nickName ?? '').trim().isNotEmpty
          ? userInfo.nickName!.trim()
          : _nickname;
      final nextAvatar = (userInfo.avatar ?? '').trim().isNotEmpty
          ? userInfo.avatar!.trim()
          : _avatar;
      final nextSignature = userInfo.signature?.trim() ?? '';
      final nextGender = userInfo.gender;
      final nextRegion = userInfo.region.trim();

      FriendProfileSnapshotCache.instance.saveBasic(
        _targetUserName,
        nickname: nextNickname,
        avatar: nextAvatar,
        signature: nextSignature,
        gender: nextGender,
        region: nextRegion,
      );
      if (!mounted) return;
      final changed =
          nextNickname != _nickname ||
          nextAvatar != _avatar ||
          nextSignature != _signature ||
          nextGender != _gender ||
          nextRegion != _region;
      if (changed) {
        setState(() {
          _nickname = nextNickname;
          _avatar = nextAvatar;
          _signature = nextSignature;
          _gender = nextGender;
          _region = nextRegion;
        });
      }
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
      final nextLatest = visibleMoments.isEmpty ? null : visibleMoments.first;
      FriendProfileSnapshotCache.instance.saveLatestMoment(
        _targetUserName,
        moment: nextLatest,
        forFriend: _isFriend,
      );
      if (!mounted) return;
      final changed =
          _isLoadingMoments ||
          _momentLoadFailed ||
          !_sameMomentPreview(_latestVisibleMoment, nextLatest);
      if (changed) {
        setState(() {
          _latestVisibleMoment = nextLatest;
          _isLoadingMoments = false;
          _momentLoadFailed = false;
          _hadCachedMoments = true;
        });
      }
    } catch (error) {
      debugPrint('加载好友动态预览失败: $error');
      if (!mounted) return;
      if (_hadCachedMoments) {
        // Keep previously cached moment preview intact during transient errors.
        if (_isLoadingMoments) setState(() => _isLoadingMoments = false);
      } else {
        setState(() {
          _isLoadingMoments = false;
          _momentLoadFailed = true;
        });
      }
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

  bool get _isFriendOnline {
    if (!_isFriend || _targetUserName.isEmpty) return false;
    final list = _globalUtil.userInfoModel.friendListData;
    if (list == null) return false;
    for (final item in list) {
      if (item.userName == _targetUserName) return item.isOnline ?? false;
    }
    return false;
  }

  Widget _buildGlassNavButton(
    BuildContext context, {
    required Widget child,
    double scrollT = 0.0,
    _DetailGlassPalette? palette,
  }) {
    final skin = ShopSkin.of(context);
    final p = palette ?? _DetailGlassPalette.of(context);
    final darkBg = skin.suite > 0
        ? skin.spec.deep.withValues(alpha: 0.44)
        : const Color(0x470F231C);
    final scrolledBg = p.isDark
        ? Colors.white.withValues(alpha: 0.10)
        : Colors.white.withValues(alpha: 0.86);
    final darkBorder = (skin.suite > 0 ? skin.spec.highlight : Colors.white)
        .withValues(alpha: 0.42);
    final scrolledBorder = p.glassCardBorder;
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: Color.lerp(darkBg, scrolledBg, scrollT),
        shape: BoxShape.circle,
        border: Border.all(
          color: Color.lerp(darkBorder, scrolledBorder, scrollT)!,
          width: 0.9,
        ),
      ),
      alignment: Alignment.center,
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isSelf = _targetUserName.isNotEmpty &&
        _targetUserName == (_globalUtil.userName ?? '').trim();
    return PeerSpaceThemeHost(
      targetUserName: _targetUserName,
      isOwner: isSelf,
      ownerDisplayName: _displayName,
      builder: (context, effectiveLook, replayEntrance) {
        final palette = _DetailGlassPalette.of(context);
        final skin = ShopSkin.of(context);
        final frameStyle = effectiveLook.length > 3 ? effectiveLook[3] : 0;
        final width = MediaQuery.sizeOf(context).width;
        final avatarSize = (width * .215).clamp(72.0, 88.0);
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
        final isEmptyShowcase =
            games.isEmpty &&
            !_isLoadingMoments &&
            !_momentLoadFailed &&
            _latestVisibleMoment == null;
        final header = isEmptyShowcase
            ? (width * .60).clamp(218.0, 286.0)
            : (width * .48).clamp(174.0, 236.0);
        final customCover = _space?.coverImageUrl ?? '';
        return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: palette.pageBg,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: AnimatedBuilder(
          animation: _scrollController,
          builder: (context, _) {
            final offset = _scrollController.positions.length == 1
                ? _scrollController.offset
                : 0.0;
            final threshold = (header - kToolbarHeight - 20).clamp(48.0, 220.0);
            final t = (offset / threshold).clamp(0.0, 1.0);
            final navFg = Color.lerp(Colors.white, palette.textPrimary, t)!;
            final shadowAlpha = (1.0 - t) * 0.28;
            return AppBar(
              backgroundColor: palette.pageBg.withValues(alpha: 0.94 * t),
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              scrolledUnderElevation: 0,
              leadingWidth: 56,
              leading: Center(
                child: _buildGlassNavButton(
                  context,
                  scrollT: t,
                  palette: palette,
                  child: AppBackButton(color: navFg),
                ),
              ),
              centerTitle: true,
              title: Text(
                '个人资料',
                style: TextStyle(
                  fontSize: 17,
                  color: navFg,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.4,
                  shadows: shadowAlpha > 0.01
                      ? [
                          Shadow(
                            color: Colors.black.withValues(alpha: shadowAlpha),
                            blurRadius: 8,
                            offset: const Offset(0, 1),
                          ),
                        ]
                      : null,
                ),
              ),
              actions: [
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Center(
                    child: _buildGlassNavButton(
                      context,
                      scrollT: t,
                      palette: palette,
                      child: _isFriend
                          ? IconButton(
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints.tightFor(
                                width: 36,
                                height: 36,
                              ),
                              icon: Icon(
                                Icons.more_horiz,
                                color: navFg,
                                size: 20,
                              ),
                              tooltip: '好友设置',
                              onPressed: _openFriendSettings,
                            )
                          : IconButton(
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints.tightFor(
                                width: 36,
                                height: 36,
                              ),
                              icon: Icon(
                                Icons.outlined_flag_rounded,
                                color: navFg,
                                size: 19,
                              ),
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
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
      bottomNavigationBar: _buildBottomActionBar(context, palette),
      body: Stack(
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: JadeAmbientBackdrop(
                palette: JadeGlassPalette.of(context),
              ),
            ),
          ),
          SingleChildScrollView(
            controller: _scrollController,
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            child: Stack(
              children: [
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: header + 28,
                  child: ClipRect(
                    child: AnimatedBuilder(
                      animation: _scrollController,
                      builder: (context, child) {
                        final offset = _scrollController.positions.length == 1
                            ? _scrollController.offset
                            : 0.0;
                        final stretch = offset < 0
                            ? (1 + (-offset / 240)).clamp(1.0, 1.26)
                            : 1.0;
                        final parallaxY = offset > 0
                            ? (offset * 0.24).clamp(0.0, 56.0)
                            : 0.0;
                        return Transform.translate(
                          offset: Offset(0, parallaxY),
                          child: Transform.scale(scale: stretch, child: child),
                        );
                      },
                      child: SpaceCover(
                        imageUrl: customCover,
                        loading: _loadingCover,
                        cacheWidth: 960,
                        showAmbientLayer: false,
                        alignment: isEmptyShowcase
                            ? const Alignment(0, -0.12)
                            : const Alignment(0, -0.35),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: header + 28,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            const Color(0x52081C16),
                            const Color(0x14081C16),
                            const Color(0x00081C16),
                            palette.pageBg.withValues(alpha: 0.34),
                          ],
                          stops: const [0, 0.34, 0.72, 1],
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(12, header - 18, 12, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildProfileInfoCard(
                        context,
                        avatarSize,
                        palette,
                        skin.suite,
                      ),
                      if (games.isNotEmpty) ...[
                        const SizedBox(height: 11),
                        _buildGames(context, games, palette),
                      ],
                      const SizedBox(height: 11),
                      if (isEmptyShowcase)
                        _buildAdaptiveEmptyBento(
                          context,
                          palette,
                          skin,
                          replayEntrance,
                        )
                      else
                        _buildMomentsSection(context, palette, skin),
                    ],
                  ),
                ),
                Positioned(
                  top: header - avatarSize * 0.44,
                  left: 26,
                  child: _buildProfileAvatar(
                    context,
                    avatarSize,
                    palette,
                    frameStyle: frameStyle,
                  ),
                ),
                if (skin.suite > 0)
                  Positioned(
                    top: header - 50,
                    right: 14,
                    child: SpaceReplayFxPill(
                      suite: skin.suite,
                      onTap: replayEntrance,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
        );
      },
    );
  }

  Widget _buildProfileAvatar(
    BuildContext context,
    double avatarSize,
    _DetailGlassPalette palette, {
    int frameStyle = 0,
  }) {
    final skin = ShopSkin.of(context);
    final resolved = _resolvedAvatarUrl();
    final innerRadius = avatarSize / 2 - 5;
    final core = resolved.isEmpty
        ? Container(
            width: innerRadius * 2,
            height: innerRadius * 2,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: palette.isDark
                    ? const [Color(0xFF1A3A2E), Color(0xFF132A21)]
                    : const [Color(0xFFD9F7E9), Color(0xFFBBEFD7)],
              ),
            ),
            alignment: Alignment.center,
            child: Icon(
              Icons.person_rounded,
              color: palette.isDark
                  ? const Color(0xFF6EE7B7)
                  : const Color(0xFF0F766E),
              size: innerRadius * 1.18,
            ),
          )
        : UserAvatar(imageUrl: resolved, radius: innerRadius);

    final ringColors = skin.suite > 0
        ? [skin.spec.highlight, skin.spec.accentLight, skin.spec.accentEndLight]
        : const [Color(0xFF6EE7B7), Color(0xFF10B981), Color(0xFF059669)];
    return Container(
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: ringColors,
        ),
        boxShadow: [
          BoxShadow(
            color: (skin.suite > 0
                    ? skin.spec.accentLight
                    : const Color(0xFF0C4831))
                .withValues(alpha: palette.isDark ? 0.36 : 0.22),
            blurRadius: 18,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: Container(
        padding: const EdgeInsets.all(2.5),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: palette.ringInner,
        ),
        child: DressedAvatar(style: frameStyle, child: core),
      ),
    );
  }

  Widget _buildBottomActionBar(
    BuildContext context,
    _DetailGlassPalette palette,
  ) {
    final skin = ShopSkin.of(context);
    return Container(
      decoration: BoxDecoration(
        color: palette.bottomBarBg.withValues(
          alpha: palette.isDark ? 0.94 : 0.95,
        ),
        border: Border(
          top: BorderSide(
            color: skin.suite > 0
                ? skin.spec.highlight.withValues(
                    alpha: palette.isDark ? 0.26 : 0.65,
                  )
                : palette.bottomBarBorder,
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: palette.glassShadow,
            blurRadius: 16,
            offset: const Offset(0, -5),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        child: _buildActionButtons(context, palette),
      ),
    );
  }

  Widget _chip(
    IconData icon,
    String text,
    _DetailGlassPalette palette, {
    bool region = false,
  }) {
    final female = icon == Icons.female;
    final bg = female
        ? (palette.isDark ? const Color(0x2EFF77B2) : const Color(0xFFFDECF4))
        : (region ? palette.chipTealBg : palette.chipBg);
    final fg = female
        ? (palette.isDark ? const Color(0xFFFFADD2) : const Color(0xFFAE326D))
        : (region ? palette.chipTealFg : palette.chipFg);
    final border = female
        ? fg.withValues(alpha: 0.18)
        : (region ? palette.chipTealBorder : palette.chipBorder);

    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border, width: 0.8),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            key: region ? const Key('profile_region_icon') : null,
            size: 14.5,
            color: fg,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              text,
              key: region ? const Key('profile_region_label') : null,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileInfoCard(
    BuildContext context,
    double avatarSize,
    _DetailGlassPalette palette,
    int activeSuite,
  ) {
    final skin = ShopSkin.of(context);
    final spec = skin.spec;
    final nickname = _nickname;
    final secondary = TextStyle(color: palette.textSecondary, fontSize: 12.5);
    final pack = activeSuite == 0 ? 0 : spec.iconPack;
    final cardRadius = pack == 4 ? 18.0 : 24.0;
    return ClipRRect(
      borderRadius: BorderRadius.circular(cardRadius),
      child: CustomPaint(
        painter: activeSuite > 0
            ? _DetailCardOrnamentPainter(
                pack: pack,
                spec: spec,
                isDark: palette.isDark,
              )
            : null,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          decoration: BoxDecoration(
            color: palette.glassCardBg.withValues(
              alpha: palette.isDark ? 0.88 : 0.93,
            ),
            borderRadius: BorderRadius.circular(cardRadius),
            border: Border.all(
              color: activeSuite > 0
                  ? spec.highlight.withValues(
                      alpha: palette.isDark ? 0.36 : 0.82,
                    )
                  : palette.glassCardBorder,
              width: 1.1,
            ),
            boxShadow: [
              BoxShadow(
                color: palette.glassShadow,
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: EdgeInsets.only(left: avatarSize + 14),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: avatarSize * 0.56),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                _displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 20.5,
                                  fontWeight: FontWeight.w700,
                                  color: palette.textPrimary,
                                ),
                              ),
                            ),
                            if (_isFriendOnline) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1.5,
                                ),
                                decoration: BoxDecoration(
                                  color: palette.chipBg,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  '在线',
                                  style: TextStyle(
                                    color: palette.chipFg,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    height: 1.1,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text('账号：$_targetUserName', style: secondary),
                        if (_isFriend &&
                            nickname.isNotEmpty &&
                            _displayName != nickname)
                          Padding(
                            padding: const EdgeInsets.only(top: 1.5),
                            child: Text(
                              '昵称：$nickname',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: secondary,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (activeSuite > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              spec.accentLight.withValues(
                                alpha: palette.isDark ? 0.28 : 0.14,
                              ),
                              spec.accentEndLight.withValues(
                                alpha: palette.isDark ? 0.22 : 0.12,
                              ),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: spec.accentLight.withValues(alpha: 0.30),
                            width: 0.85,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Charm(activeSuite, size: 12),
                            const SizedBox(width: 4),
                            Text(
                              ShopCatalog.nameOf(activeSuite),
                              style: TextStyle(
                                color: palette.isDark
                                    ? spec.highlight
                                    : spec.accentLight,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (_targetUserName.isNotEmpty && _isFriend)
                      ListenableBuilder(
                        listenable: SparkStore.instance,
                        builder: (ctx, _) {
                          final spark = SparkStore.instance.of(_targetUserName);
                          if (spark == null || !spark.isVisibleInList) {
                            return const SizedBox.shrink();
                          }
                          return SparkHeaderCapsule(
                            spark: spark,
                            onTap: () => showSparkDetailSheet(
                              context,
                              spark: spark,
                              peerName: _displayName,
                            ),
                          );
                        },
                      ),
                    if (_gender != 0)
                      _chip(
                        _gender == 2 ? Icons.female : Icons.male,
                        userGenderLabel(_gender),
                        palette,
                      ),
                    _chip(
                      Icons.location_on_outlined,
                      _region.isEmpty ? '未知' : _region,
                      palette,
                      region: true,
                    ),
                  ],
                ),
                if (_signature.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: palette.subBoxBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: palette.subBoxBorder,
                        width: 0.8,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        RotatedBox(
                          quarterTurns: 2,
                          child: Icon(
                            Icons.format_quote_rounded,
                            color: palette.accentIcon,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '个性签名',
                                style: TextStyle(
                                  color: palette.textSecondary,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 2.5),
                              Text(
                                _signature,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  height: 1.4,
                                  color: palette.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
    );
  }

  Widget _gameIcon(BuiltInGame game, double size) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * .25),
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              game.id == 'bug_hunter'
                  ? 'assets/games/bug_hunter/cover.webp'
                  : 'assets/images/profile/${game.id}.webp',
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
                  color: const Color(0xEB047857),
                  height: size * .29,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Icon(
                          Icons.circle,
                          size: 6,
                          color: Color(0xFF98FFD7),
                        ),
                        SizedBox(width: 3),
                        Text(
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

  Widget _buildGames(
    BuildContext context,
    List<BuiltInGame> games,
    _DetailGlassPalette palette,
  ) {
    final skin = ShopSkin.of(context);
    final pack = skin.suite == 0 ? 0 : skin.spec.iconPack;
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: palette.glassCardBg,
        borderRadius: BorderRadius.circular(pack == 4 ? 16 : 22),
        border: Border.all(
          color: skin.suite > 0
              ? skin.spec.highlight.withValues(
                  alpha: palette.isDark ? 0.28 : 0.72,
                )
              : palette.glassCardBorder,
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: palette.glassShadow,
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: palette.jadeTileBg,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: ShopThemedIcon(
                  kind: ShopThemedIconKind.games,
                  fallback: Icons.sports_esports_outlined,
                  color: palette.jadeIcon,
                  size: 16.5,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '最近玩过',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600,
                  color: palette.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, box) {
              final size = (box.maxWidth / 4 - 10).clamp(40.0, 62.0);
              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: List.generate(4, (index) {
                  if (index >= games.length) return SizedBox(width: size + 8);
                  final game = games[index];
                  return SizedBox(
                    width: size + 8,
                    child: Column(
                      children: [
                        DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(size * .25),
                            boxShadow: [
                              BoxShadow(
                                color: palette.glassShadow,
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: _gameIcon(game, size),
                        ),
                        const SizedBox(height: 5),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            game.name,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: palette.textPrimary,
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
        ],
      ),
    );
  }

  /// Adaptive 2-column Bento Showcase displayed when the friend currently has
  /// no visible moments and no recent games — keeps the profile visually rich,
  /// purposeful, and seamlessly connected to the friend's Space & Guestbook.
  Widget _buildAdaptiveEmptyBento(
    BuildContext context,
    _DetailGlassPalette palette,
    ShopSkin skin,
    VoidCallback replayEntrance,
  ) {
    final spec = skin.spec;
    final hasSuite = skin.suite > 0;
    final pack = hasSuite ? spec.iconPack : 0;
    final radius = pack == 4 ? 16.0 : 22.0;
    final spaceName = hasSuite ? ShopCatalog.nameOf(skin.suite) : '玉雾空间';
    final leftColors = hasSuite
        ? spec.balanceGradient
        : (palette.isDark
              ? const [Color(0xFF0E3A2F), Color(0xFF155E4B), Color(0xFF0F766E)]
              : const [Color(0xFF0E6B53), Color(0xFF109872), Color(0xFF2CC29E)]);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Left Bento Card: Direct Portal to Friend's Suite Space
          Expanded(
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(radius),
              child: InkWell(
                onTap: _viewAllMoments,
                borderRadius: BorderRadius.circular(radius),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(radius),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: leftColors,
                            ),
                          ),
                        ),
                      ),
                      if (hasSuite)
                        Positioned.fill(
                          child: Opacity(
                            opacity: 0.32,
                            child: Image(
                              image: ResizeImage.resizeIfNeeded(
                                420,
                                null,
                                wallImageProvider(skin.suite),
                              ),
                              fit: BoxFit.cover,
                              alignment: Alignment.center,
                              filterQuality: FilterQuality.low,
                              gaplessPlayback: true,
                            ),
                          ),
                        ),
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _DetailBentoOrnamentPainter(
                            pack: pack,
                            highlight: hasSuite
                                ? spec.highlight
                                : const Color(0xFFA7F3D0),
                          ),
                        ),
                      ),
                      Container(
                        constraints: const BoxConstraints(minHeight: 152),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(radius),
                          border: Border.all(
                            color: (hasSuite ? spec.highlight : Colors.white)
                                .withValues(alpha: 0.42),
                            width: 1,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                if (hasSuite) ...[
                                  Charm(skin.suite, size: 15),
                                  const SizedBox(width: 6),
                                ] else ...[
                                  const Icon(
                                    Icons.auto_awesome_rounded,
                                    color: Color(0xFFA7F3D0),
                                    size: 16,
                                  ),
                                  const SizedBox(width: 5),
                                ],
                                const Expanded(
                                  child: Text(
                                    'TA 的空间',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                const Icon(
                                  Icons.chevron_right_rounded,
                                  color: Colors.white,
                                  size: 18,
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  hasSuite
                                      ? '$spaceName · ${spec.badgeLabel}'
                                      : '玉雾流光 · 个人主页',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.90),
                                    fontSize: 12,
                                    height: 1.35,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.22),
                                    borderRadius: BorderRadius.circular(
                                      pack == 4 ? 10 : 999,
                                    ),
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: 0.42,
                                      ),
                                      width: 0.85,
                                    ),
                                  ),
                                  child: Text(
                                    hasSuite ? '进入欣赏特效' : '逛逛空间',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          // Right Bento Card: Moments & Guestbook Quick Invitation
          Expanded(
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(radius),
              child: InkWell(
                key: const Key('friend_moments_section'),
                onTap: _viewAllMoments,
                borderRadius: BorderRadius.circular(radius),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 152),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: palette.glassCardBg,
                    borderRadius: BorderRadius.circular(radius),
                    border: Border.all(
                      color: hasSuite
                          ? spec.highlight.withValues(
                              alpha: palette.isDark ? 0.34 : 0.78,
                            )
                          : palette.glassCardBorder,
                      width: 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: palette.glassShadow,
                        blurRadius: 16,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              color: palette.emeraldTileBg,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: ShopThemedIcon(
                              kind: ShopThemedIconKind.space,
                              fallback: Icons.forum_outlined,
                              color: palette.accentIcon,
                              size: 15,
                            ),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              _isFriend ? '动态与留言' : '公开动态',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: palette.textPrimary,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: palette.accentIcon,
                            size: 17,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        _isFriend
                            ? '去空间给 TA 留个言打声招呼吧～'
                            : '点击进入 TA 的空间查看更多动态与点评',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 12,
                          height: 1.42,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: palette.subBoxBg,
                          borderRadius: BorderRadius.circular(
                            pack == 4 ? 10 : 12,
                          ),
                          border: Border.all(
                            color: palette.subBoxBorder,
                            width: 0.9,
                          ),
                        ),
                        child: Text(
                          _isFriend ? '去空间留言' : '查看空间',
                          style: TextStyle(
                            color: palette.accentIcon,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // 构建朋友圈区域（有动态 / 加载中 / 失败态）
  Widget _buildMomentsSection(
    BuildContext context,
    _DetailGlassPalette palette,
    ShopSkin skin,
  ) {
    final previewImages =
        _latestVisibleMoment?.mediaPaths.take(6).toList() ?? const <String>[];
    final pack = skin.suite == 0 ? 0 : skin.spec.iconPack;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: palette.glassCardBg,
        borderRadius: BorderRadius.circular(pack == 4 ? 16 : 22),
        border: Border.all(
          color: skin.suite > 0
              ? skin.spec.highlight.withValues(
                  alpha: palette.isDark ? 0.28 : 0.72,
                )
              : palette.glassCardBorder,
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: palette.glassShadow,
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            key: const Key('friend_moments_section'),
            borderRadius: BorderRadius.circular(10),
            onTap: _viewAllMoments,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: palette.emeraldTileBg,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: ShopThemedIcon(
                      kind: ShopThemedIconKind.space,
                      fallback: Icons.auto_awesome_rounded,
                      color: palette.accentIcon,
                      size: 16,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '动态',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                  Text(
                    '进入空间',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: palette.accentIcon,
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
          ),
          if (_isLoadingMoments ||
              _momentLoadFailed ||
              _latestVisibleMoment != null)
            const SizedBox(height: 10),
          if (_isLoadingMoments)
            const SizedBox(
              height: 68,
              child: Center(
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Color(0xFF10B981),
                ),
              ),
            )
          else if (_momentLoadFailed)
            GestureDetector(
              onTap: _viewAllMoments,
              child: _buildMomentStatus('动态加载失败，点击进入空间重试', palette),
            )
          else if (_latestVisibleMoment == null)
            const SizedBox.shrink()
          else ...[
            if (_latestVisibleMoment!.content.isNotEmpty) ...[
              Text(
                _latestVisibleMoment!.content,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 13.5,
                  height: 1.45,
                ),
              ),
              if (previewImages.isNotEmpty) const SizedBox(height: 10),
            ],
            if (previewImages.isNotEmpty)
              GridView.builder(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: 7,
                  mainAxisSpacing: 7,
                  childAspectRatio: .85,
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
                          borderRadius: BorderRadius.circular(12),
                          child: PhotoPreview(
                            thumbnailSide: 320,
                            image: AppImageCache.provider(previewImages[index]),
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => ColoredBox(
                              color: palette.subBoxBg,
                              child: Icon(
                                Icons.broken_image_outlined,
                                color: palette.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      ),
              ),
            if (previewImages.isEmpty && _latestVisibleMoment!.content.isEmpty)
              _buildMomentStatus('最近一条动态暂无图片', palette),
          ],
        ],
      ),
    );
  }

  Widget _buildMomentStatus(String message, _DetailGlassPalette palette) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      decoration: BoxDecoration(
        color: palette.subBoxBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.subBoxBorder, width: 0.8),
      ),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: TextStyle(color: palette.textSecondary, fontSize: 13),
      ),
    );
  }

  // 构建操作按钮区域（配合当前套装呈现专属几何、渐变与装饰微效）
  Widget _buildActionButtons(BuildContext context, _DetailGlassPalette palette) {
    final skin = ShopSkin.of(context);
    final spec = skin.spec;
    final pack = skin.suite == 0 ? 0 : spec.iconPack;
    final btnRadius = pack == 4 ? 12.0 : (pack == 7 ? 24.0 : 16.0);
    final primaryColors = skin.suite == 0
        ? const [Color(0xFF07C160), Color(0xFF10B981)]
        : pack == 7
        ? const [Color(0xFFD9468F), Color(0xFF8B5CF6), Color(0xFF38BDF8)]
        : [spec.accentLight, spec.accentEndLight];

    if (!_isFriend) {
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: primaryColors,
          ),
          borderRadius: BorderRadius.circular(pack == 4 ? 14 : 24),
          border: Border.all(
            color: (skin.suite > 0 ? spec.highlight : Colors.white).withValues(
              alpha: pack == 4 ? 0.85 : 0.45,
            ),
            width: pack == 4 ? 1.2 : 0.9,
          ),
          boxShadow: [
            BoxShadow(
              color: primaryColors.first.withValues(
                alpha: palette.isDark ? 0.34 : 0.30,
              ),
              blurRadius: 15,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(pack == 4 ? 14 : 24),
          child: CustomPaint(
            painter: skin.suite > 0
                ? _DetailButtonOrnamentPainter(
                    pack: pack,
                    spec: spec,
                    primary: true,
                  )
                : null,
            child: SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                key: const Key('profile_add_friend_button'),
                onPressed: _addFriend,
                icon: ShopThemedIcon(
                  kind: ShopThemedIconKind.addFriend,
                  fallback: Icons.person_add_alt_1_rounded,
                  size: 20,
                  color: Colors.white,
                  onSolidBackground: true,
                ),
                label: const Text(
                  '添加好友',
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(pack == 4 ? 14 : 24),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }
    return Row(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(btnRadius),
            child: CustomPaint(
              painter: skin.suite > 0
                  ? _DetailButtonOrnamentPainter(
                      pack: pack,
                      spec: spec,
                      primary: false,
                    )
                  : null,
              child: SizedBox(
                height: 48,
                child: OutlinedButton.icon(
                  onPressed: () => _startVideoCall(),
                  icon: ShopThemedIcon(
                    kind: ShopThemedIconKind.videoCall,
                    fallback: Icons.videocam_outlined,
                    size: 21,
                    color: palette.secondaryBtnFg,
                  ),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '视频通话',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: palette.secondaryBtnFg,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    backgroundColor: palette.secondaryBtnBg,
                    side: BorderSide(
                      color: skin.suite > 0
                          ? spec.accentLight.withValues(
                              alpha: palette.isDark ? 0.50 : 0.34,
                            )
                          : palette.secondaryBtnBorder,
                      width: pack == 4 ? 1.2 : 1.0,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(btnRadius),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: primaryColors,
              ),
              borderRadius: BorderRadius.circular(btnRadius),
              border: Border.all(
                color: (skin.suite > 0 ? spec.highlight : Colors.white)
                    .withValues(alpha: pack == 4 ? 0.85 : 0.45),
                width: pack == 4 ? 1.25 : 0.9,
              ),
              boxShadow: [
                BoxShadow(
                  color: primaryColors.first.withValues(
                    alpha: palette.isDark ? 0.34 : 0.30,
                  ),
                  blurRadius: 15,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(btnRadius),
              child: CustomPaint(
                painter: skin.suite > 0
                    ? _DetailButtonOrnamentPainter(
                        pack: pack,
                        spec: spec,
                        primary: true,
                      )
                    : null,
                child: SizedBox(
                  height: 48,
                  child: ElevatedButton.icon(
                    onPressed: () => _sendMessage(),
                    icon: skin.suite > 0
                        ? ShopThemedIcon(
                            kind: ShopThemedIconKind.chat,
                            fallback: Icons.chat_bubble_outline_rounded,
                            size: 19,
                            color: Colors.white,
                            onSolidBackground: true,
                          )
                        : const CustomPaint(
                            size: Size.square(18),
                            painter: _ProfileChatBubblePainter(
                              color: Colors.white,
                            ),
                          ),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '发消息',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      elevation: 0,
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(btnRadius),
                      ),
                    ),
                  ),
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

class _DetailCardOrnamentPainter extends CustomPainter {
  const _DetailCardOrnamentPainter({
    required this.pack,
    required this.spec,
    required this.isDark,
  });

  final int pack;
  final ShopSuiteSpec spec;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final accent = isDark ? spec.highlight : spec.accentLight;
    if (pack == 4) {
      final p = Paint()
        ..color = const Color(0xFF38E8FF).withValues(alpha: 0.65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(size.width - 14, 24),
        Offset(size.width - 14, 12),
        p,
      );
      canvas.drawLine(
        Offset(size.width - 14, 12),
        Offset(size.width - 26, 12),
        p,
      );
    } else if (pack == 7) {
      for (int i = 0; i < 3; i++) {
        canvas.drawCircle(
          Offset(size.width - 16.0 - i * 8.0, 14.0),
          1.4,
          Paint()..color = const Color(0xFFFDE68A).withValues(alpha: 0.78),
        );
      }
      _drawDetailStar(
        canvas,
        Offset(size.width - 18, 28),
        3.8,
        Paint()..color = const Color(0xFFF472B6).withValues(alpha: 0.45),
      );
    } else {
      _drawDetailStar(
        canvas,
        Offset(size.width - 18, 18),
        3.8,
        Paint()..color = accent.withValues(alpha: 0.42),
      );
    }
  }

  @override
  bool shouldRepaint(_DetailCardOrnamentPainter old) =>
      old.pack != pack || old.isDark != isDark;
}

class _DetailBentoOrnamentPainter extends CustomPainter {
  const _DetailBentoOrnamentPainter({
    required this.pack,
    required this.highlight,
  });

  final int pack;
  final Color highlight;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    // Soft ambient radial glow in bottom-right corner.
    final glowRect = Rect.fromCircle(
      center: Offset(size.width * 0.88, size.height * 0.82),
      radius: size.width * 0.52,
    );
    canvas.drawOval(
      glowRect,
      Paint()
        ..shader = RadialGradient(
          colors: [
            highlight.withValues(alpha: 0.24),
            Colors.transparent,
          ],
        ).createShader(glowRect),
    );

    if (pack == 4 || pack == 2 || pack == 5) {
      canvas.drawArc(
        Rect.fromCenter(
          center: Offset(size.width * 0.85, size.height * 0.65),
          width: size.width * 0.9,
          height: size.height * 0.55,
        ),
        2.1,
        2.6,
        false,
        Paint()
          ..color = highlight.withValues(alpha: 0.34)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    }
    _drawDetailStar(
      canvas,
      Offset(size.width - 22, size.height * 0.44),
      4.5,
      Paint()..color = highlight.withValues(alpha: 0.62),
    );
  }

  @override
  bool shouldRepaint(_DetailBentoOrnamentPainter old) => old.pack != pack;
}

class _DetailButtonOrnamentPainter extends CustomPainter {
  const _DetailButtonOrnamentPainter({
    required this.pack,
    required this.spec,
    required this.primary,
  });

  final int pack;
  final ShopSuiteSpec spec;
  final bool primary;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final ink = primary ? Colors.white : spec.accentLight;
    // Specular sheen on upper edge.
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, size.height * 0.42),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: primary ? 0.22 : 0.14),
            Colors.transparent,
          ],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height * 0.42)),
    );

    if (pack == 4) {
      final p = Paint()
        ..color = const Color(0xFF7DF9FF).withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round;
      const m = 4.5;
      const l = 7.5;
      canvas.drawLine(const Offset(m, m + l), const Offset(m, m), p);
      canvas.drawLine(const Offset(m, m), const Offset(m + l, m), p);
      canvas.drawLine(
        Offset(size.width - m, size.height - m - l),
        Offset(size.width - m, size.height - m),
        p,
      );
      canvas.drawLine(
        Offset(size.width - m, size.height - m),
        Offset(size.width - m - l, size.height - m),
        p,
      );
    } else if (pack == 7) {
      final lace = Path()..moveTo(10, size.height - 2.5);
      for (double x = 10; x < size.width - 12; x += 10) {
        lace.quadraticBezierTo(
          x + 5,
          size.height - 6.0,
          (x + 10).clamp(10.0, size.width - 10),
          size.height - 2.5,
        );
      }
      canvas.drawPath(
        lace,
        Paint()
          ..color = ink.withValues(alpha: 0.34)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.9,
      );
      _drawDetailStar(
        canvas,
        Offset(size.width - 12, 10),
        3.2,
        Paint()..color = const Color(0xFFFDE68A).withValues(alpha: 0.88),
      );
    } else if (pack == 1) {
      canvas.drawCircle(
        Offset(size.width - 12, size.height * 0.35),
        3.4,
        Paint()
          ..color = ink.withValues(alpha: 0.38)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0,
      );
    } else if (pack == 6) {
      canvas.drawCircle(
        Offset(size.width - 12, 10),
        2.4,
        Paint()..color = const Color(0xFFFEF9C3).withValues(alpha: 0.85),
      );
    } else {
      _drawDetailStar(
        canvas,
        Offset(size.width - 12, 10),
        3.2,
        Paint()..color = spec.highlight.withValues(alpha: 0.78),
      );
    }
  }

  @override
  bool shouldRepaint(_DetailButtonOrnamentPainter old) =>
      old.pack != pack || old.primary != primary;
}

void _drawDetailStar(Canvas canvas, Offset c, double r, Paint paint) {
  final inn = r * 0.28;
  final path = Path()
    ..moveTo(c.dx, c.dy - r)
    ..lineTo(c.dx + inn, c.dy - inn)
    ..lineTo(c.dx + r, c.dy)
    ..lineTo(c.dx + inn, c.dy + inn)
    ..lineTo(c.dx, c.dy + r)
    ..lineTo(c.dx - inn, c.dy + inn)
    ..lineTo(c.dx - r, c.dy)
    ..lineTo(c.dx - inn, c.dy - inn)
    ..close();
  canvas.drawPath(path, paint);
}

class _ProfileChatBubblePainter extends CustomPainter {
  const _ProfileChatBubblePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0 * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path()
      ..moveTo(21 * s, 11.5 * s)
      ..cubicTo(21 * s, 16.2 * s, 17.2 * s, 20 * s, 12.5 * s, 20 * s)
      ..cubicTo(11.1 * s, 20 * s, 9.8 * s, 19.65 * s, 8.7 * s, 19.05 * s)
      ..lineTo(3.5 * s, 20.6 * s)
      ..lineTo(5.15 * s, 15.6 * s)
      ..cubicTo(4.4 * s, 14.4 * s, 4 * s, 13 * s, 4 * s, 11.5 * s)
      ..cubicTo(4 * s, 6.8 * s, 7.8 * s, 3 * s, 12.5 * s, 3 * s)
      ..cubicTo(17.2 * s, 3 * s, 21 * s, 6.8 * s, 21 * s, 11.5 * s)
      ..close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_ProfileChatBubblePainter oldDelegate) =>
      oldDelegate.color != color;
}

class _DetailGlassPalette {
  const _DetailGlassPalette({
    required this.isDark,
    required this.pageBg,
    required this.ringInner,
    required this.glassCardBg,
    required this.glassCardBorder,
    required this.glassShadow,
    required this.ambientGlowLeft,
    required this.ambientGlowRight,
    required this.subBoxBg,
    required this.subBoxBorder,
    required this.textPrimary,
    required this.textSecondary,
    required this.accentIcon,
    required this.chipBg,
    required this.chipFg,
    required this.chipBorder,
    required this.chipTealBg,
    required this.chipTealFg,
    required this.chipTealBorder,
    required this.emeraldTileBg,
    required this.jadeTileBg,
    required this.jadeIcon,
    required this.bottomBarBg,
    required this.bottomBarBorder,
    required this.secondaryBtnBg,
    required this.secondaryBtnFg,
    required this.secondaryBtnBorder,
  });

  final bool isDark;
  final Color pageBg;
  final Color ringInner;
  final Color glassCardBg;
  final Color glassCardBorder;
  final Color glassShadow;
  final Color ambientGlowLeft;
  final Color ambientGlowRight;
  final Color subBoxBg;
  final Color subBoxBorder;
  final Color textPrimary;
  final Color textSecondary;
  final Color accentIcon;
  final Color chipBg;
  final Color chipFg;
  final Color chipBorder;
  final Color chipTealBg;
  final Color chipTealFg;
  final Color chipTealBorder;
  final Color emeraldTileBg;
  final Color jadeTileBg;
  final Color jadeIcon;
  final Color bottomBarBg;
  final Color bottomBarBorder;
  final Color secondaryBtnBg;
  final Color secondaryBtnFg;
  final Color secondaryBtnBorder;

  factory _DetailGlassPalette.of(BuildContext context) {
    final skin = ShopSkin.of(context);
    if (skin.suite != 0) {
      final p = JadeGlassPalette.of(context);
      return _DetailGlassPalette(
        isDark: p.isDark,
        pageBg: p.pageBg,
        ringInner: p.glassCardBg,
        glassCardBg: p.glassCardBg,
        glassCardBorder: p.glassCardBorder,
        glassShadow: p.glassShadow,
        ambientGlowLeft: p.ambientGlowLeft,
        ambientGlowRight: p.ambientGlowRight,
        subBoxBg: p.softChipBg,
        subBoxBorder: p.softChipBorder,
        textPrimary: p.textPrimary,
        textSecondary: p.textSecondary,
        accentIcon: p.accentIcon,
        chipBg: p.emeraldTileBg,
        chipFg: p.accentIcon,
        chipBorder: p.softChipBorder,
        chipTealBg: p.tealTileBg,
        chipTealFg: p.tealIcon,
        chipTealBorder: p.tealIcon.withValues(alpha: 0.22),
        emeraldTileBg: p.emeraldTileBg,
        jadeTileBg: p.jadeTileBg,
        jadeIcon: p.jadeIcon,
        bottomBarBg: p.glassCardBg,
        bottomBarBorder: p.glassCardBorder,
        secondaryBtnBg: p.softChipBg,
        secondaryBtnFg: p.accentIcon,
        secondaryBtnBorder: p.softChipBorder,
      );
    }
    if (context.isDarkMode) {
      return const _DetailGlassPalette(
        isDark: true,
        pageBg: Color(0xFF0B1210),
        ringInner: Color(0xFF16231E),
        glassCardBg: Color(0xCC182520),
        glassCardBorder: Color(0x266EE7B7),
        glassShadow: Color(0x3D000000),
        ambientGlowLeft: Color(0x2910B981),
        ambientGlowRight: Color(0x1C2DD4BF),
        subBoxBg: Color(0x1710B981),
        subBoxBorder: Color(0x226EE7B7),
        textPrimary: Color(0xFFEDF8F3),
        textSecondary: Color(0xFF89A599),
        accentIcon: Color(0xFF34D399),
        chipBg: Color(0x2E10B981),
        chipFg: Color(0xFFA7F3D0),
        chipBorder: Color(0x3334D399),
        chipTealBg: Color(0x2E14B8A6),
        chipTealFg: Color(0xFF99F6E4),
        chipTealBorder: Color(0x332DD4BF),
        emeraldTileBg: Color(0x3310B981),
        jadeTileBg: Color(0x334ADE80),
        jadeIcon: Color(0xFF86EFAC),
        bottomBarBg: Color(0xE0111A17),
        bottomBarBorder: Color(0x226EE7B7),
        secondaryBtnBg: Color(0x2910B981),
        secondaryBtnFg: Color(0xFF6EE7B7),
        secondaryBtnBorder: Color(0x3D6EE7B7),
      );
    }
    return const _DetailGlassPalette(
      isDark: false,
      pageBg: Color(0xFFF3F8F6),
      ringInner: Color(0xFFFFFFFF),
      glassCardBg: Color(0xE6FFFFFF),
      glassCardBorder: Color(0xFFFFFFFF),
      glassShadow: Color(0x120F4C36),
      ambientGlowLeft: Color(0x386EE7B7),
      ambientGlowRight: Color(0x3399F6E4),
      subBoxBg: Color(0xFFF1FAF5),
      subBoxBorder: Color(0x1A10B981),
      textPrimary: Color(0xFF11241D),
      textSecondary: Color(0xFF677D74),
      accentIcon: Color(0xFF059669),
      chipBg: Color(0xFFE6F9F0),
      chipFg: Color(0xFF057A55),
      chipBorder: Color(0x1F10B981),
      chipTealBg: Color(0xFFE5F6F4),
      chipTealFg: Color(0xFF0F766E),
      chipTealBorder: Color(0x1F14B8A6),
      emeraldTileBg: Color(0xFFE6F9F0),
      jadeTileBg: Color(0xFFE7F8E6),
      jadeIcon: Color(0xFF15803D),
      bottomBarBg: Color(0xDEFFFFFF),
      bottomBarBorder: Color(0xF2FFFFFF),
      secondaryBtnBg: Color(0xFFE6F9F0),
      secondaryBtnFg: Color(0xFF057A55),
      secondaryBtnBorder: Color(0x2E10B981),
    );
  }
}

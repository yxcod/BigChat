import "package:flutter_base/features/plans/plans.dart";
import 'package:flutter_base/features/star_shop/skin.dart';
import 'package:flutter_base/features/star_shop/shop_page.dart';
import 'package:flutter_base/features/star_shop/themed_icons.dart';
import '../../features/points/points_page.dart';
import '../../features/updates/android_updates.dart';
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api/getInfoAPI.dart';
import '../../shared/widgets/jade_glass_effects.dart';
import '../../shared/widgets/jade_glass_scaffold.dart';
import '../../app/theme/app_theme_context.dart';
import '../../core/cache/app_image_cache.dart';
import '../../shared/widgets/photo_preview.dart';
import '../../shared/widgets/user_avatar.dart';
import '../../core/media/video_media.dart';
import '../../features/moments/data/moments_repository.dart';
import '../../features/moments/data/server_moments_repository.dart';
import '../../features/moments/domain/moment.dart';
import '../../features/moments/application/moment_notification_center.dart';
import '../../features/nearby/presentation/nearby_merchants_page.dart';
import '../../features/games/games_page.dart';
import '../../model/userInfoModel.dart';
import '../../utils/gloabl.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({
    super.key,
    this.profileLoader = getUserInfoApi,
    this.momentsRepository,
    this.initialProfile,
    this.initialMoments = const [],
    this.autoLoad = true,
    this.notificationCenter,
  });

  final Future<UserInfoModel> Function(String userName) profileLoader;
  final MomentsRepository? momentsRepository;
  final UserInfoModel? initialProfile;
  final List<Moment> initialMoments;
  final bool autoLoad;
  final MomentNotificationCenter? notificationCenter;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage>
    with AutomaticKeepAliveClientMixin {
  late final MomentsRepository _momentsRepository;
  late final MomentNotificationCenter _notificationCenter;
  String signature = '有个性，不签名';
  String nickName = '默认昵称';
  int gender = 0;
  String region = '';
  Map<String, dynamic> _profileEditInfo = {};
  String _currentAvatarUrl = '';
  List<Moment> _moments = const [];
  bool _isLoadingMoments = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _momentsRepository =
        widget.momentsRepository ?? ServerMomentsRepository.instance;
    _notificationCenter =
        widget.notificationCenter ?? MomentNotificationCenter.instance;
    _notificationCenter.addListener(_handleNotificationChanged);
    _moments = List<Moment>.from(widget.initialMoments);
    _applyProfile(widget.initialProfile ?? GlobalUtil().userInfoModel);
    if (widget.autoLoad) {
      _fetchProfileInfo();
      _fetchMoments();
      unawaited(_notificationCenter.initialize());
    }
  }

  @override
  void dispose() {
    _notificationCenter.removeListener(_handleNotificationChanged);
    super.dispose();
  }

  void _handleNotificationChanged() {
    if (mounted) setState(() {});
  }

  void _applyProfile(UserInfoModel userInfo) {
    nickName = userInfo.nickName?.trim().isNotEmpty == true
        ? userInfo.nickName!.trim()
        : '默认昵称';
    signature = userInfo.signature?.trim().isNotEmpty == true
        ? userInfo.signature!.trim()
        : '有个性，不签名';
    gender = userInfo.gender;
    region = userInfo.region.trim();
    _profileEditInfo = {
      'nickName': nickName,
      'signature': signature,
      'gender': gender,
      'region': region,
    };

    final userName = GlobalUtil().userName ?? userInfo.userName ?? '';
    final avatarName = userInfo.avatar ?? '';
    if (userName.isEmpty || avatarName.isEmpty) {
      _currentAvatarUrl = '';
      return;
    }
    try {
      _currentAvatarUrl = GlobalUtil().getImageURL(userName, avatarName);
    } catch (_) {
      _currentAvatarUrl = '';
    }
  }

  Future<void> _fetchProfileInfo() async {
    final userName = GlobalUtil().userName ?? '';
    if (userName.isEmpty) return;
    try {
      final userInfo = await widget.profileLoader(userName);
      if (!mounted) return;
      GlobalUtil().userInfoModel = userInfo;
      setState(() => _applyProfile(userInfo));
    } catch (error) {
      debugPrint('获取个性信息失败: $error');
    }
  }

  Future<void> _fetchMoments() async {
    final userName = GlobalUtil().userName ?? '';
    if (userName.isEmpty) return;
    if (mounted) setState(() => _isLoadingMoments = true);
    if (_momentsRepository case final CachedMomentsReader cachedRepository) {
      final cached = await cachedRepository.loadCachedMoments(userName);
      if (mounted && cached.isNotEmpty) {
        setState(() {
          _moments = cached;
          _isLoadingMoments = false;
        });
      }
    }
    try {
      final moments = await _momentsRepository.fetchOwnMoments(userName);
      if (!mounted) return;
      setState(() {
        _moments = moments;
        _isLoadingMoments = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _isLoadingMoments = false);
      debugPrint('加载个人动态预览失败: $error');
    }
  }

  Future<void> _refreshAll() async {
    await Future.wait([_fetchProfileInfo(), _fetchMoments()]);
  }

  Future<void> _editProfile() async {
    await Navigator.pushNamed(
      context,
      '/ProfileEditPage',
      arguments: _profileEditInfo,
    );
    if (!mounted) return;
    await _fetchProfileInfo();
  }

  Future<void> _openMySpace() async {
    await Navigator.pushNamed(context, '/myMoments');
    if (!mounted) return;
    await _fetchMoments();
  }

  List<String> get _previewImages => _moments
      .expand((moment) => moment.mediaPaths)
      .where((path) => path.trim().isNotEmpty && !isVideoPath(path))
      .take(3)
      .toList(growable: false);

  int get _totalLikes =>
      _moments.fold<int>(0, (total, moment) => total + moment.likeCount);

  String get _account =>
      GlobalUtil().userName ?? widget.initialProfile?.userName ?? '';

  String get _profileMeta {
    final values = <String>[];
    if (gender != 0) values.add(userGenderLabel(gender));
    if (region.isNotEmpty) values.add(region);
    return values.isEmpty ? '资料待完善' : values.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final palette = _ProfileGlassPalette.of(context);
    final jadePalette = JadeGlassPalette.of(context);
    final overlayStyle =
        (jadePalette.isDark
                ? SystemUiOverlayStyle.light
                : SystemUiOverlayStyle.dark)
            .copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: Colors.transparent,
            );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: Scaffold(
        backgroundColor: palette.pageBg,
        body: Stack(
          children: [
            Positioned.fill(child: JadeAmbientBackdrop(palette: jadePalette)),
            SafeArea(
            bottom: false,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                  child: Center(
                    child: Text(
                      '我的',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 17.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: RefreshIndicator(
                    color: jadePalette.accentIcon,
                    onRefresh: _refreshAll,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: EdgeInsets.fromLTRB(
                        16,
                        6,
                        16,
                        MediaQuery.paddingOf(context).bottom + 20,
                      ),
                      children: [
                        _buildProfileCard(palette),
                        const SizedBox(height: 12),
                        const PointsTile(),
                        const SizedBox(height: 12),
                        const ShopEntrances(),
                        const SizedBox(height: 12),
                        _buildMomentsCard(palette),
                        const SizedBox(height: 12),
                        _buildNearbyCard(palette),
                        const SizedBox(height: 12),
                        _buildSettingsCard(palette),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
    );
  }

  Widget _buildProfileCard(_ProfileGlassPalette palette) {
    final radius = BorderRadius.circular(22);
    return Container(
      key: const ValueKey('profile_summary_card'),
      decoration: BoxDecoration(
        color: palette.glassCardBg,
        borderRadius: radius,
        border: Border.all(color: palette.glassCardBorder, width: 1),
        boxShadow: [
          BoxShadow(
            color: palette.glassShadow,
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            right: -24,
            top: -24,
            child: IgnorePointer(
              child: Container(
                width: 112,
                height: 112,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      palette.emeraldIcon.withValues(
                        alpha: palette.isDark ? 0.20 : 0.14,
                      ),
                      palette.emeraldIcon.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Material(
            color: Colors.transparent,
            borderRadius: radius,
            child: Semantics(
              button: true,
              hint: '编辑资料',
              child: InkWell(
                onTap: _editProfile,
                borderRadius: radius,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      _buildAvatar(palette),
                      const SizedBox(width: 14),
                      Expanded(child: _buildProfileDetails(palette)),
                      const SizedBox(width: 8),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: palette.textSecondary,
                        size: 21,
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

  Widget _buildProfileDetails(_ProfileGlassPalette palette) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          nickName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: 19.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          '账号：${_account.isEmpty ? '未设置' : _account}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: palette.textSecondary, fontSize: 12),
        ),
        const SizedBox(height: 4),
        Text(
          _profileMeta,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: palette.textSecondary, fontSize: 12),
        ),
        const SizedBox(height: 4),
        Text(
          signature,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: palette.textSecondary, fontSize: 12.5),
        ),
      ],
    );
  }

  Widget _buildAvatar(_ProfileGlassPalette palette) {
    final spec = ShopSkin.of(context).spec;
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [spec.highlight, spec.accent(palette.isDark)],
        ),
      ),
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: palette.ringInner,
          shape: BoxShape.circle,
        ),
        child: DressedAvatar(
          style: ShopSkin.of(context).look[3],
          child: UserAvatar(imageUrl: _currentAvatarUrl, radius: 33),
        ),
      ),
    );
  }

  Widget _buildMomentsCard(_ProfileGlassPalette palette) {
    final images = _previewImages;
    final radius = BorderRadius.circular(20);
    return Container(
      key: const ValueKey('my_space_card'),
      decoration: BoxDecoration(
        color: palette.glassCardBg,
        borderRadius: radius,
        border: Border.all(color: palette.glassCardBorder, width: 1),
        boxShadow: [
          BoxShadow(
            color: palette.glassShadow,
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          onTap: _openMySpace,
          borderRadius: radius,
          child: Padding(
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: palette.emeraldTileBg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      alignment: Alignment.center,
                      child: ShopThemedIcon(
                        kind: ShopThemedIconKind.space,
                        fallback: Icons.auto_awesome_rounded,
                        color: palette.emeraldIcon,
                        size: 21,
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '我的空间',
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontSize: 15.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2.5),
                          Text(
                            '记录生活中的每个瞬间',
                            style: TextStyle(
                              color: palette.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_notificationCenter.hasUnread)
                      Container(
                        key: const ValueKey('moment_notification_unread_dot'),
                        width: 9,
                        height: 9,
                        margin: const EdgeInsets.only(right: 6),
                        decoration: const BoxDecoration(
                          color: Color(0xFFFF3B30),
                          shape: BoxShape.circle,
                        ),
                      ),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: palette.textSecondary,
                      size: 21,
                    ),
                  ],
                ),
                if (images.isNotEmpty) ...[
                  const SizedBox(height: 13),
                  _buildMomentPreview(images),
                ],
                const SizedBox(height: 11),
                Text(
                  _isLoadingMoments && _moments.isEmpty
                      ? '正在加载动态…'
                      : '动态 ${_moments.length} · 获赞 $_totalLikes',
                  style: TextStyle(color: palette.textSecondary, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMomentPreview(List<String> images) {
    if (images.length == 1) {
      return SizedBox(
        height: 88,
        child: SizedBox(width: 108, child: _buildPreviewImage(images.first)),
      );
    }
    return SizedBox(
      height: 88,
      child: Row(
        children: List.generate(images.length, (index) {
          return Expanded(
            child: Padding(
              padding: EdgeInsets.only(
                right: index == images.length - 1 ? 0 : 8,
              ),
              child: _buildPreviewImage(images[index]),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildPreviewImage(String path) {
    final fallback = ColoredBox(
      color: context.appSearchBackground,
      child: Icon(Icons.broken_image_outlined, color: context.appTextSecondary),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: path.startsWith('http://') || path.startsWith('https://')
          ? PhotoPreview(
              image: AppImageCache.provider(path),
              thumbnailSide: 320,
              maxDecodeSide: 512,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => fallback,
            )
          : PhotoPreview(
              image: FileImage(File(path)),
              maxDecodeSide: 512,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => fallback,
            ),
    );
  }

  Widget _buildSettingsCard(_ProfileGlassPalette palette) {
    return Container(
      key: const ValueKey('profile_settings_card'),
      decoration: BoxDecoration(
        color: palette.glassCardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: palette.glassCardBorder, width: 1),
        boxShadow: [
          BoxShadow(
            color: palette.glassShadow,
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          _buildMenuRow(
            palette: palette,
            icon: Icons.sports_esports_outlined,
            themedIcon: ShopThemedIconKind.games,
            iconBg: palette.jadeTileBg,
            iconColor: palette.jadeIcon,
            title: '游戏',
            subtitle: '内置小游戏',
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute<void>(builder: (_) => const GamesPage())),
          ),
          Divider(
            height: 1,
            indent: 64,
            endIndent: 14,
            color: palette.divider,
          ),
          _buildMenuRow(
            palette: palette,
            icon: Icons.widgets_outlined,
            themedIcon: ShopThemedIconKind.tools,
            iconBg: palette.tealTileBg,
            iconColor: palette.tealIcon,
            title: '工具',
            subtitle: '计划导图',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const ToolsPage()),
            ),
          ),
          Divider(height: 1, indent: 64, endIndent: 14, color: palette.divider),
          _buildMenuRow(
            palette: palette,
            icon: Icons.settings_outlined,
            themedIcon: ShopThemedIconKind.settings,
            iconBg: palette.emeraldTileBg,
            iconColor: palette.emeraldIcon,
            title: '设置',
            subtitle: '偏好设置与更多',
            onTap: () => Navigator.pushNamed(context, '/settings'),
          ),
          Divider(
            height: 1,
            indent: 64,
            endIndent: 14,
            color: palette.divider,
          ),
          ValueListenableBuilder(
            valueListenable: AndroidUpdates.available,
            builder: (_, release, _) => _buildMenuRow(
              palette: palette,
              icon: Icons.more_horiz_rounded,
              themedIcon: ShopThemedIconKind.about,
              iconBg: palette.slateTileBg,
              iconColor: palette.slateIcon,
              title: '其它',
              subtitle: release == null ? '关于全信' : '发现新版本 ${release.version}',
              onTap: () => Navigator.pushNamed(context, '/about'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNearbyCard(_ProfileGlassPalette palette) {
    return Container(
      key: const ValueKey('profile_nearby_card'),
      decoration: BoxDecoration(
        color: palette.glassCardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.glassCardBorder, width: 1),
        boxShadow: [
          BoxShadow(
            color: palette.glassShadow,
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: _buildMenuRow(
        palette: palette,
        icon: Icons.near_me_outlined,
        themedIcon: ShopThemedIconKind.nearby,
        iconBg: palette.tealTileBg,
        iconColor: palette.tealIcon,
        title: '附近',
        subtitle: '发现身边的商家与地点',
        onTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const NearbyMerchantsPage())),
      ),
    );
  }

  Widget _buildMenuRow({
    required _ProfileGlassPalette palette,
    required IconData icon,
    ShopThemedIconKind? themedIcon,
    required Color iconBg,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 62),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: iconBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: themedIcon != null
                      ? ShopThemedIcon(
                          kind: themedIcon,
                          fallback: icon,
                          color: iconColor,
                          size: 21,
                        )
                      : Icon(icon, color: iconColor, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2.5),
                      Text(
                        subtitle,
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: palette.textSecondary,
                  size: 21,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProfileGlassPalette {
  const _ProfileGlassPalette({
    required this.isDark,
    required this.pageBg,
    required this.ringInner,
    required this.glassCardBg,
    required this.glassCardBorder,
    required this.glassShadow,
    required this.ambientGlowLeft,
    required this.ambientGlowRight,
    required this.textPrimary,
    required this.textSecondary,
    required this.divider,
    required this.emeraldTileBg,
    required this.emeraldIcon,
    required this.tealTileBg,
    required this.tealIcon,
    required this.jadeTileBg,
    required this.jadeIcon,
    required this.slateTileBg,
    required this.slateIcon,
  });

  final bool isDark;
  final Color pageBg;
  final Color ringInner;
  final Color glassCardBg;
  final Color glassCardBorder;
  final Color glassShadow;
  final Color ambientGlowLeft;
  final Color ambientGlowRight;
  final Color textPrimary;
  final Color textSecondary;
  final Color divider;
  final Color emeraldTileBg;
  final Color emeraldIcon;
  final Color tealTileBg;
  final Color tealIcon;
  final Color jadeTileBg;
  final Color jadeIcon;
  final Color slateTileBg;
  final Color slateIcon;

  factory _ProfileGlassPalette.of(BuildContext context) {
    if (ShopSkin.of(context).suite != 0) {
      final p = JadeGlassPalette.of(context);
      return _ProfileGlassPalette(isDark: p.isDark, pageBg: p.pageBg, ringInner: p.glassCardBg,
        glassCardBg: p.glassCardBg, glassCardBorder: p.glassCardBorder, glassShadow: p.glassShadow,
        ambientGlowLeft: p.ambientGlowLeft, ambientGlowRight: p.ambientGlowRight,
        textPrimary: p.textPrimary, textSecondary: p.textSecondary, divider: p.divider,
        emeraldTileBg: p.emeraldTileBg, emeraldIcon: p.accentIcon, tealTileBg: p.tealTileBg,
        tealIcon: p.tealIcon, jadeTileBg: p.jadeTileBg, jadeIcon: p.jadeIcon,
        slateTileBg: p.slateTileBg, slateIcon: p.slateIcon);
    }
    if (context.isDarkMode) {
      return const _ProfileGlassPalette(
        isDark: true,
        pageBg: Color(0xFF0B1210),
        ringInner: Color(0xFF16231E),
        glassCardBg: Color(0xC2182520),
        glassCardBorder: Color(0x266EE7B7),
        glassShadow: Color(0x3D000000),
        ambientGlowLeft: Color(0x3810B981),
        ambientGlowRight: Color(0x242DD4BF),
        textPrimary: Color(0xFFEDF8F3),
        textSecondary: Color(0xFF89A599),
        divider: Color(0xFF20332B),
        emeraldTileBg: Color(0x3310B981),
        emeraldIcon: Color(0xFF34D399),
        tealTileBg: Color(0x332DD4BF),
        tealIcon: Color(0xFF5EEAD4),
        jadeTileBg: Color(0x334ADE80),
        jadeIcon: Color(0xFF86EFAC),
        slateTileBg: Color(0x246EE7B7),
        slateIcon: Color(0xFFA7F3D0),
      );
    }
    return const _ProfileGlassPalette(
      isDark: false,
      pageBg: Color(0xFFF3F8F6),
      ringInner: Color(0xFFFFFFFF),
      glassCardBg: Color(0xB8FFFFFF),
      glassCardBorder: Color(0xFFFFFFFF),
      glassShadow: Color(0x120F4C36),
      ambientGlowLeft: Color(0x4D6EE7B7),
      ambientGlowRight: Color(0x4099F6E4),
      textPrimary: Color(0xFF11241D),
      textSecondary: Color(0xFF677D74),
      divider: Color(0xFFEBF3EF),
      emeraldTileBg: Color(0xFFE6F9F0),
      emeraldIcon: Color(0xFF059669),
      tealTileBg: Color(0xFFE4F7F5),
      tealIcon: Color(0xFF0D9488),
      jadeTileBg: Color(0xFFE7F8E6),
      jadeIcon: Color(0xFF15803D),
      slateTileBg: Color(0xFFEAF4F0),
      slateIcon: Color(0xFF356354),
    );
  }
}

import '../../app/theme/app_effects_controller.dart';
import '../../features/star_shop/skin.dart';
import '../../features/star_shop/space_theme_fx.dart';
import '../../features/star_shop/themed_icons.dart';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:async';
import '../../shared/widgets/jade_glass_effects.dart';
import '../../shared/widgets/jade_glass_scaffold.dart';
import '../../utils/gloabl.dart';
import '../../api/getInfoAPI.dart';
import '../../api/getFriendRequestsAPI.dart';
import '../../model/friendRequestModel.dart';
import '../../utils/friend_search_util.dart';
import '../../shared/widgets/user_avatar.dart';
import '../../core/config/refresh_intervals.dart';
import '../../utils/WebSocketManager.dart';
import '../../utils/presence_event.dart';
import '../../utils/friend_sort_util.dart';
import '../../model/friendInfoModel.dart';
import '../../model/userInfoModel.dart';
import '../../app/theme/android_display_polish.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme_context.dart';
import 'package:shared_preferences/shared_preferences.dart';

@visibleForTesting
int countUnseenIncomingFriendRequests(
  Iterable<FriendRequestModel> requests,
  Set<int> seenRequestIds,
) {
  return requests.where((request) {
    final id = request.requestId;
    return request.isIncoming &&
        request.status == RequestStatus.pending &&
        id != null &&
        !seenRequestIds.contains(id);
  }).length;
}

class Friendspage extends StatefulWidget {
  final List<Friend> friendListDate;
  final bool autoRefresh;

  const Friendspage({
    super.key,
    required this.friendListDate,
    this.autoRefresh = true,
  });

  @override
  _FriendsPage createState() => _FriendsPage();
}

class _FriendsPage extends State<Friendspage>
    with AutomaticKeepAliveClientMixin, TickerProviderStateMixin {
  List<Friend> friends = [];
  Map<String, String> previousAvatars = {};
  Map<String, List<int>> _friendOutfits = {};
  late final AnimationController _suiteFxTicker = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
  );
  Timer? _pollingTimer;
  WebSocketMessageSubscription? _presenceSubscription;
  WebSocketStatusSubscription? _webSocketStatusSubscription;
  final Map<String, bool> _presenceOverrides = {};
  final GlobalUtil _globalUtil = GlobalUtil();
  int _friendRequestCount = 0;
  List<FriendRequestModel> _pendingRequests = [];
  Set<int> _seenIncomingRequestIds = <int>{};
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _friendScrollController = ScrollController();
  String _searchQuery = '';
  bool _isRefreshing = false;
  bool _syncingOutfits = false;

  bool get _isFlutterTestEnv {
    if (kIsWeb) return false;
    try {
      return Platform.environment['FLUTTER_TEST'] == 'true';
    } catch (_) {
      return false;
    }
  }

  List<int>? _outfitOf(String userName) =>
      _friendOutfits[userName] ?? PeerOutfitCache.peek(userName);

  Animation<double>? get _activeSuitePulse {
    if (_isFlutterTestEnv || !AppEffectsController.instance.enabled) {
      return null;
    }
    if (MediaQuery.disableAnimationsOf(context)) return null;
    return _suiteFxTicker;
  }

  void _hydrateFriendOutfits() {
    final next = <String, List<int>>{};
    for (final f in friends) {
      final cached = PeerOutfitCache.peek(f.userName);
      if (cached != null) next[f.userName] = cached;
    }
    _friendOutfits = next;
  }

  void _syncSuiteFxTicker() {
    if (!mounted) return;
    final hasAnySuite = friends.any(
      (f) => PeerOutfitCache.primarySuiteOf(_outfitOf(f.userName)) > 0,
    );
    final allow =
        hasAnySuite &&
        !_isFlutterTestEnv &&
        AppEffectsController.instance.enabled &&
        !MediaQuery.disableAnimationsOf(context);
    if (allow && !_suiteFxTicker.isAnimating) {
      _suiteFxTicker.repeat();
    } else if (!allow && _suiteFxTicker.isAnimating) {
      _suiteFxTicker.stop();
    }
  }

  Future<void> _syncFriendOutfits({bool forceRefresh = false}) async {
    if (_syncingOutfits || friends.isEmpty) return;
    _syncingOutfits = true;
    try {
      final fetched = await PeerOutfitCache.fetchFriends([
        for (final f in friends) f.userName,
      ], forceRefresh: forceRefresh);
      if (!mounted) return;
      if (fetched.isNotEmpty) {
        setState(() {
          _friendOutfits = {..._friendOutfits, ...fetched};
        });
      }
      _syncSuiteFxTicker();
    } finally {
      _syncingOutfits = false;
    }
  }

  static const _alphabetIndex = <String>[
    '↑',
    '#',
    'A',
    'B',
    'C',
    'D',
    'E',
    'F',
    'G',
    'H',
    'I',
    'J',
    'K',
    'L',
    'M',
    'N',
    'O',
    'P',
    'Q',
    'R',
    'S',
    'T',
    'U',
    'V',
    'W',
    'X',
    'Y',
    'Z',
  ];

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    friends = widget.friendListDate.isNotEmpty
        ? List<Friend>.from(widget.friendListDate)
        : _friendsFromUserInfo(_globalUtil.userInfoModel);
    _hydrateFriendOutfits();
    AppEffectsController.instance.addListener(_syncSuiteFxTicker);
    if (!widget.autoRefresh) return;
    final webSocketManager = WebSocketManager();
    _presenceSubscription = webSocketManager.addMessageListener(
      _handlePresenceMessage,
    );
    _webSocketStatusSubscription = webSocketManager.addStatusListener((status) {
      if (status == WebSocketStatus.connected && mounted) {
        _presenceOverrides.clear();
        _refreshFriends();
      }
    });
    unawaited(_syncFriendOutfits());
    unawaited(_initializeRequestNotices());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncSuiteFxTicker();
  }

  Future<void> _initializeRequestNotices() async {
    final userName = _globalUtil.userName?.trim() ?? '';
    if (userName.isNotEmpty) {
      final preferences = await SharedPreferences.getInstance();
      _seenIncomingRequestIds =
          preferences
              .getStringList('seen_friend_request_ids_$userName')
              ?.map(int.tryParse)
              .whereType<int>()
              .toSet() ??
          <int>{};
    }
    if (mounted) _startPolling();
  }

  @override
  void dispose() {
    AppEffectsController.instance.removeListener(_syncSuiteFxTicker);
    _suiteFxTicker.dispose();
    _pollingTimer?.cancel();
    _presenceSubscription?.cancel();
    _webSocketStatusSubscription?.cancel();
    _searchController.dispose();
    _friendScrollController.dispose();
    super.dispose();
  }

  void _handlePresenceMessage(dynamic message) {
    if (message is Map<String, dynamic> &&
        message['type'] == 'friendRequestUpdated') {
      final action = message['action']?.toString();
      final target = message['toUserId']?.toString();
      if (action == 'created' && target == _globalUtil.userName) {
        final requestId = int.tryParse(message['id']?.toString() ?? '');
        if (requestId != null) _seenIncomingRequestIds.remove(requestId);
      }
      unawaited(_refreshFriends());
      return;
    }
    final event = PresenceEvent.tryParse(message);
    if (event == null || !mounted) return;

    _presenceOverrides[event.userName] = event.isOnline;
    final globalFriend = _globalUtil.userInfoModel.friendListData
        ?.where((friend) => friend.userName == event.userName)
        .firstOrNull;
    if (globalFriend != null) globalFriend.isOnline = event.isOnline;

    final index = friends.indexWhere(
      (friend) => friend.userName == event.userName,
    );
    if (index == -1 || friends[index].isOnline == event.isOnline) return;
    setState(() {
      friends[index] = friends[index].copyWith(isOnline: event.isOnline);
    });
  }

  void _startPolling() {
    _pollingTimer = RefreshIntervals.background(
      RefreshIntervals.friendFallback,
      (timer) => _refreshFriends(),
    );
    _refreshFriends();
  }

  Future<void> _refreshFriends() async {
    if (_isRefreshing) {
      return;
    }
    _isRefreshing = true;
    try {
      await Future.wait([
        _fetchFriendList(),
        _fetchFriendRequests(),
        _syncFriendOutfits(),
      ]);
    } finally {
      _isRefreshing = false;
    }
  }

  Future<void> _fetchFriendRequests() async {
    // 获取好友申请列表
    final userName = _globalUtil.userName;
    if (userName == null || userName.isEmpty) {
      return;
    }
    try {
      final requests = await getFriendRequestsApi(userName);
      if (mounted) {
        setState(() {
          _pendingRequests = requests;
          _friendRequestCount = countUnseenIncomingFriendRequests(
            requests,
            _seenIncomingRequestIds,
          );
        });
      }
    } catch (e) {
      debugPrint('获取好友申请列表失败: $e');
    }
  }

  Future<void> _markFriendRequestEventsSeen() async {
    final ids = _pendingRequests
        .where(
          (request) =>
              request.isIncoming && request.status == RequestStatus.pending,
        )
        .map((request) => request.requestId)
        .whereType<int>();
    _seenIncomingRequestIds.addAll(ids);
    if (mounted) setState(() => _friendRequestCount = 0);
    final userName = _globalUtil.userName?.trim() ?? '';
    if (userName.isEmpty) return;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setStringList(
      'seen_friend_request_ids_$userName',
      _seenIncomingRequestIds.map((id) => id.toString()).toList(),
    );
  }

  Future<void> _fetchFriendList() async {
    final userName = _globalUtil.userName;
    if (userName == null || userName.isEmpty) {
      return;
    }
    try {
      final userInfo = await getUserInfoApi(userName);
      if (mounted && _globalUtil.userName == userName) {
        if (userInfo.friendListData != null) {
          _globalUtil.userInfoModel = userInfo;
          setState(() {
            friends = _friendsFromUserInfo(userInfo);
            _hydrateFriendOutfits();
          });
          _syncSuiteFxTicker();
        }
      }
    } catch (e) {
      debugPrint('获取好友列表失败: $e');
    }
  }

  List<Friend> _friendsFromUserInfo(UserInfoModel userInfo) {
    return (userInfo.friendListData ?? const <FriendInfoModel>[])
        .map((friend) {
          final avatarName = friend.avatar ?? '';
          final userName = friend.userName ?? '';
          final remark = friend.remarks?.trim() ?? '';
          var avatarUrl = '';
          if (avatarName.isNotEmpty && userName.isNotEmpty) {
            try {
              avatarUrl = _globalUtil.getImageURL(
                userName,
                avatarName,
                version: friend.modifyTime,
              );
            } catch (_) {
              avatarUrl = '';
            }
          }
          final previousAvatar = previousAvatars[userName] ?? '';
          if (avatarUrl.isNotEmpty && avatarUrl != previousAvatar) {
            previousAvatars[userName] = avatarUrl;
          }
          final isOnline =
              _presenceOverrides[userName] ?? friend.isOnline ?? false;
          friend.isOnline = isOnline;
          return Friend(
            userName: userName,
            remark: remark,
            name: remark.isNotEmpty ? remark : friend.nickName ?? '',
            avatar: avatarUrl.isNotEmpty ? avatarUrl : '👤',
            nickName: friend.nickName ?? '',
            previousAvatar: previousAvatars[userName] ?? '',
            signature: friend.signature ?? '',
            time: '',
            isOnline: isOnline,
          );
        })
        .where((friend) => friend.userName.isNotEmpty)
        .toList();
  }

  //搜索好友
  void _showFindFriend() {
    Navigator.pushNamed(context, '/searchFriendPage');
  }

  List<Friend> get _filteredFriends {
    final keyword = _searchQuery.trim();
    final result = keyword.isEmpty
        ? List<Friend>.from(friends)
        : friends
              .where(
                (friend) => FriendSearchUtil.matches(
                  keyword: keyword,
                  displayName: friend.name,
                  nickname: friend.nickName,
                ),
              )
              .toList();
    result.sort(
      (left, right) => FriendSortUtil.compare(
        leftOnline: left.isOnline,
        leftDisplayName: left.name,
        leftUserName: left.userName,
        rightOnline: right.isOnline,
        rightDisplayName: right.name,
        rightUserName: right.userName,
      ),
    );
    return result;
  }

  Future<void> _openFriendDetail(Friend friend) async {
    if (PeerOutfitCache.peek(friend.userName) != null) {
      // Already cached from friend list or prior visit: open immediately and
      // revalidate outfit silently in the background.
      unawaited(PeerOutfitCache.prefetch(friend.userName));
    } else {
      await PeerOutfitCache.prefetch(
        friend.userName,
        timeout: const Duration(milliseconds: 280),
      );
    }
    if (!mounted) return;
    final rawFriend = _globalUtil.userInfoModel.friendListData
        ?.where((item) => item.userName == friend.userName)
        .firstOrNull;
    final friendDeleted = await Navigator.pushNamed(
      context,
      '/friendDetailPage',
      arguments: {
        'avatar': friend.avatar,
        'remark': friend.remark,
        'nickname': friend.nickName,
        'userName': friend.userName,
        'signature': friend.signature,
        if (rawFriend != null) ...{
          'gender': rawFriend.gender,
          'region': rawFriend.region,
        },
        'isFriend': true,
      },
    );
    if (!mounted) return;

    if (friendDeleted == true) {
      setState(() {
        friends = friends
            .where((item) => item.userName != friend.userName)
            .toList();
      });
      await _fetchFriendList();
      return;
    }

    final cachedFriend = _globalUtil.userInfoModel.friendListData
        ?.where((item) => item.userName == friend.userName)
        .firstOrNull;
    if (cachedFriend != null) {
      final latestRemark = cachedFriend.remarks?.trim() ?? '';
      setState(() {
        friends = friends.map((item) {
          if (item.userName != friend.userName) return item;
          return item.copyWith(
            remark: latestRemark,
            name: latestRemark.isNotEmpty ? latestRemark : item.nickName,
          );
        }).toList();
      });
    }
    await _fetchFriendList();
  }

  Widget _buildHighlightedText(String text, {required TextStyle normalStyle}) {
    return Text.rich(
      TextSpan(
        children: FriendSearchUtil.buildHighlightedSpans(
          text: text,
          keyword: _searchQuery,
          normalStyle: normalStyle,
          highlightedStyle: normalStyle.copyWith(
            color: JadeGlassPalette.of(context).accentIcon,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  String _avatarGlyph(Friend friend) {
    final trimmed = friend.name.trim();
    if (trimmed.isEmpty) return '';
    final rune = trimmed.runes.first;
    return String.fromCharCode(rune).toUpperCase();
  }

  Widget _buildFriendAvatar(
    Friend friend, {
    required double radius,
    required _FriendsPalette palette,
    int suiteId = 0,
    int frameStyle = 0,
  }) {
    final isDefault = UserAvatar.isDefault(friend.avatar);
    final glyph = _avatarGlyph(friend);
    final gradIndex = friend.userName.hashCode.abs() % 4;
    final lightPalettes = const <List<Color>>[
      [Color(0xFFD9F7E9), Color(0xFFBBEFD7)],
      [Color(0xFFD6F4F0), Color(0xFFB5E9E2)],
      [Color(0xFFE0F7DF), Color(0xFFC2EEBF)],
      [Color(0xFFDDF5EC), Color(0xFFC0EAD9)],
    ];
    final darkPalettes = const <List<Color>>[
      [Color(0xFF1A3A2E), Color(0xFF132A21)],
      [Color(0xFF163835), Color(0xFF112826)],
      [Color(0xFF1D3A26), Color(0xFF142A1C)],
      [Color(0xFF19372E), Color(0xFF122721)],
    ];
    final hasSuite = suiteId > 0 || frameStyle > 0;
    // Keep outer avatar silhouette balanced across plain, online-ring, and
    // suite-framed rows so every row shares an identical 58x58 avatar slot.
    final effectiveRadius = hasSuite ? (radius - 2.5).clamp(18.0, radius) : radius;
    final spec = hasSuite
        ? ShopSkin.suiteSpec(suiteId > 0 ? suiteId : frameStyle)
        : null;
    final colors = spec != null
        ? [
            Color.lerp(
              spec.accent(palette.isDark),
              palette.isDark ? Colors.black : Colors.white,
              palette.isDark ? 0.52 : 0.72,
            )!,
            Color.lerp(
              palette.isDark ? spec.accentEndDark : spec.accentEndLight,
              palette.isDark ? Colors.black : Colors.white,
              palette.isDark ? 0.45 : 0.62,
            )!,
          ]
        : (palette.isDark
              ? darkPalettes[gradIndex]
              : lightPalettes[gradIndex]);

    final core = isDefault
        ? Container(
            width: effectiveRadius * 2,
            height: effectiveRadius * 2,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: colors,
              ),
              border: Border.all(
                color: spec != null
                    ? spec.accent(palette.isDark).withValues(alpha: 0.30)
                    : (palette.isDark
                          ? const Color(0x336EE7B7)
                          : const Color(0x2E10B981)),
                width: 0.8,
              ),
            ),
            alignment: Alignment.center,
            child: glyph.isEmpty
                ? Icon(
                    Icons.person_rounded,
                    size: effectiveRadius * 1.12,
                    color: spec != null
                        ? (palette.isDark
                              ? spec.highlight
                              : spec.accent(false))
                        : (palette.isDark
                              ? const Color(0xFF6EE7B7)
                              : const Color(0xFF0F766E)),
                  )
                : CustomPaint(
                    size: Size.square(effectiveRadius * 2),
                    painter: _AvatarGlyphPainter(
                      glyph: glyph,
                      color: spec != null
                          ? (palette.isDark
                                ? spec.highlight
                                : Color.lerp(
                                    spec.accent(false),
                                    Colors.black,
                                    0.32,
                                  )!)
                          : (palette.isDark
                                ? const Color(0xFFD1FAE5)
                                : const Color(0xFF065F46)),
                      fontSize: effectiveRadius * 0.72,
                    ),
                  ),
          )
        : UserAvatar(imageUrl: friend.avatar, radius: effectiveRadius);

    final framed = hasSuite
        ? FriendSuiteAvatarFrame(
            suiteId: suiteId,
            frameStyle: frameStyle,
            cutoutColor: palette.cardBg,
            pulse: _activeSuitePulse,
            child: core,
          )
        : friend.isOnline
        ? Container(
            padding: const EdgeInsets.all(2),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF10B981),
                  Color(0xFF34D399),
                  Color(0xFF86EFAC),
                ],
              ),
            ),
            child: Container(
              padding: const EdgeInsets.all(1.5),
              decoration: BoxDecoration(
                color: palette.cardBg,
                shape: BoxShape.circle,
              ),
              child: core,
            ),
          )
        : core;

    const slotSize = 58.0;
    return SizedBox(
      key: ValueKey('friend_avatar_slot_${friend.userName}'),
      width: slotSize,
      height: slotSize,
      child: Center(
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            framed,
            if (friend.isOnline)
              Positioned(
                bottom: hasSuite ? -1 : 0,
                right: -1,
                child: Container(
                  width: 11,
                  height: 11,
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981),
                    shape: BoxShape.circle,
                    border: Border.all(color: palette.cardBg, width: 2),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _openDirectChat(Friend friend) {
    if (friend.userName.isEmpty) return;
    Navigator.pushNamed(context, '/chatDialog', arguments: friend.userName);
  }

  Widget _buildFriendTile(
    Friend friend, {
    required bool isSearching,
    required _FriendsPalette palette,
  }) {
    final hasDistinctNickname =
        friend.nickName.isNotEmpty &&
        friend.nickName.trim() != friend.name.trim();
    final look = _outfitOf(friend.userName);
    final suiteId = PeerOutfitCache.primarySuiteOf(look);
    final frameStyle = (look != null && look.length >= 4 && look[3] > 0)
        ? look[3]
        : suiteId;
    final hasSuite = suiteId > 0;
    final spec = hasSuite ? ShopSkin.suiteSpec(suiteId) : null;
    final suiteAccent = spec?.accent(palette.isDark);
    final suiteEnd = spec == null
        ? null
        : (palette.isDark ? spec.accentEndDark : spec.accentEndLight);
    final borderW = AndroidDisplayPolish.hairlineBorderWidth();
    final cardDecoration = hasSuite
        ? BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [
                Color.alphaBlend(
                  suiteAccent!.withValues(alpha: palette.isDark ? 0.14 : 0.08),
                  palette.glassCardBg,
                ),
                Color.alphaBlend(
                  suiteEnd!.withValues(alpha: palette.isDark ? 0.10 : 0.06),
                  palette.glassCardBg,
                ),
              ],
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: suiteAccent.withValues(
                alpha: palette.isDark ? 0.36 : 0.28,
              ),
              width: borderW,
            ),
            boxShadow: [
              BoxShadow(
                color: AndroidDisplayPolish.softenShadow(
                  suiteAccent.withValues(alpha: palette.isDark ? 0.18 : 0.12),
                ),
                blurRadius: 16,
                offset: const Offset(0, 5),
              ),
            ],
          )
        : BoxDecoration(
            color: palette.glassCardBg,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: palette.glassCardBorder, width: borderW),
            boxShadow: [
              BoxShadow(
                color: AndroidDisplayPolish.softenShadow(palette.glassShadow),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          );

    return Container(
      key: hasSuite ? ValueKey('friend_suite_card_${friend.userName}') : null,
      decoration: cardDecoration,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(17.5),
        child: Stack(
          children: [
            if (hasSuite)
              Positioned.fill(
                child: IgnorePointer(
                  child: FriendSuiteRowFxOverlay(
                    suiteId: suiteId,
                    seed: friend.userName.hashCode,
                    isDark: palette.isDark,
                    pulse: _activeSuitePulse,
                  ),
                ),
              ),
            Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => _openFriendDetail(friend),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 76),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    child: Row(
                      children: [
                        _buildFriendAvatar(
                          friend,
                          radius: 24,
                          palette: palette,
                          suiteId: suiteId,
                          frameStyle: frameStyle,
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          key: ValueKey('friend_text_col_${friend.userName}'),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: isSearching
                                        ? _buildHighlightedText(
                                            friend.name,
                                            normalStyle: TextStyle(
                                              color: hasSuite
                                                  ? suiteAccent
                                                  : palette.textPrimary,
                                              fontSize: 16,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          )
                                        : hasSuite
                                        ? FriendSuiteNameText(
                                            name: friend.name,
                                            suiteId: suiteId,
                                            isDark: palette.isDark,
                                          )
                                        : Text(
                                            friend.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: palette.textPrimary,
                                              fontSize: 16,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                  ),
                                  if (hasSuite) ...[
                                    const SizedBox(width: 5),
                                    Flexible(
                                      child: FriendSuiteBadgePill(
                                        suiteId: suiteId,
                                        isDark: palette.isDark,
                                      ),
                                    ),
                                  ],
                                  if (friend.isOnline) ...[
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6.5,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: palette.onlineChipBg,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        '在线',
                                        style: TextStyle(
                                          color: palette.onlineChipFg,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          height: 1.1,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 5),
                              if (isSearching && hasDistinctNickname)
                                Row(
                                  children: [
                                    Text(
                                      '昵称：',
                                      style: TextStyle(
                                        color: palette.textSecondary,
                                        fontSize: 13,
                                      ),
                                    ),
                                    Expanded(
                                      child: _buildHighlightedText(
                                        friend.nickName,
                                        normalStyle: TextStyle(
                                          color: palette.textSecondary,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                  ],
                                )
                              else
                                Text(
                                  friend.signature.trim().isEmpty
                                      ? '这个人很安静，暂时没有个性签名'
                                      : friend.signature,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: hasSuite
                                        ? Color.lerp(
                                            palette.textSecondary,
                                            suiteAccent,
                                            palette.isDark ? 0.28 : 0.24,
                                          )
                                        : palette.textSecondary,
                                    fontSize: 13,
                                    fontWeight: hasSuite
                                        ? FontWeight.w500
                                        : FontWeight.normal,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Tooltip(
                          message: '发消息',
                          child: Material(
                            color: hasSuite
                                ? suiteAccent!.withValues(
                                    alpha: palette.isDark ? 0.22 : 0.12,
                                  )
                                : palette.chatBtnBg,
                            shape: const CircleBorder(),
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: () => _openDirectChat(friend),
                              child: SizedBox(
                                width: 38,
                                height: 38,
                                child: Center(
                                  child: ShopSkin.of(context).suite != 0
                                      ? ShopThemedIcon(
                                          kind: ShopThemedIconKind.chat,
                                          fallback:
                                              Icons.chat_bubble_outline_rounded,
                                          color: hasSuite
                                              ? suiteAccent!
                                              : palette.accentIcon,
                                          size: 20,
                                        )
                                      : CustomPaint(
                                          size: const Size.square(19),
                                          painter: _SoftChatBubblePainter(
                                            color: hasSuite
                                                ? suiteAccent!
                                                : palette.accentIcon,
                                          ),
                                        ),
                                ),
                              ),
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
      ),
    );
  }

  Future<void> _openFriendRequests() async {
    final navigator = Navigator.of(context);
    await _markFriendRequestEventsSeen();
    if (!mounted) return;
    navigator
        .pushNamed('/friendAddManagerPage', arguments: _pendingRequests)
        .then((_) {
          if (!mounted) return;
          unawaited(_refreshFriends());
        });
  }

  void _openGroupList() {
    Navigator.pushNamed(context, '/groupChatListPage');
  }

  Widget _buildHeader(_FriendsPalette palette) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Center(
        child: Text(
          '好友',
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: 17.5,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.4,
          ),
        ),
      ),
    );
  }

  Widget _buildSearchBar(_FriendsPalette palette) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 14),
      child: Container(
        height: 42,
        decoration: BoxDecoration(
          color: palette.glassCardBg,
          borderRadius: BorderRadius.circular(21),
          border: Border.all(color: palette.glassCardBorder, width: 1),
          boxShadow: [
            BoxShadow(
              color: palette.glassShadow,
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: TextField(
          controller: _searchController,
          onChanged: (value) => setState(() => _searchQuery = value),
          onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
          onSubmitted: (_) => FocusManager.instance.primaryFocus?.unfocus(),
          textInputAction: TextInputAction.search,
          textAlignVertical: TextAlignVertical.center,
          style: TextStyle(color: palette.textPrimary, fontSize: 14),
          decoration: InputDecoration(
            hintText: '搜索好友昵称或备注',
            hintStyle: TextStyle(color: palette.textSecondary, fontSize: 13.5),
            isCollapsed: true,
            filled: false,
            prefixIcon: Icon(
              Icons.search_rounded,
              color: palette.textSecondary,
              size: 19,
            ),
            prefixIconConstraints: const BoxConstraints(
              minWidth: 42,
              minHeight: 42,
            ),
            suffixIcon: _searchQuery.isEmpty
                ? null
                : IconButton(
                    tooltip: '清除',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.cancel_rounded,
                      color: palette.textSecondary,
                      size: 18,
                    ),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _searchQuery = '');
                    },
                  ),
            suffixIconConstraints: const BoxConstraints(
              minWidth: 38,
              minHeight: 42,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(21),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(21),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(21),
              borderSide: BorderSide(
                color: palette.accentIcon,
                width: 1.2,
              ),
            ),
            contentPadding: const EdgeInsets.only(right: 14),
          ),
        ),
      ),
    );
  }

  Widget _buildBentoShortcuts(_FriendsPalette palette) {
    final hasRequests = _friendRequestCount > 0;
    return Padding(
      key: const ValueKey('friends_shortcut_card'),
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 14),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 7,
              child: Container(
                constraints: const BoxConstraints(minHeight: 114),
                decoration: BoxDecoration(
                  color: palette.glassCardBg,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: hasRequests
                        ? palette.noticeActiveBorder
                        : palette.glassCardBorder,
                    width: 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: palette.glassShadow,
                      blurRadius: 22,
                      offset: const Offset(0, 7),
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
                          width: 104,
                          height: 104,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                              colors: [
                                palette.accentIcon.withValues(
                                  alpha: palette.isDark ? 0.22 : 0.16,
                                ),
                                palette.accentIcon.withValues(alpha: 0),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(22),
                        onTap: _openFriendRequests,
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Container(
                                    width: 36,
                                    height: 36,
                                    decoration: BoxDecoration(
                                      color: palette.iconTileBg,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    alignment: Alignment.center,
                                    child: ShopThemedIcon(
                                      kind: ShopThemedIconKind.newFriend,
                                      fallback: hasRequests
                                          ? Icons.notifications_active_rounded
                                          : Icons.notifications_none_rounded,
                                      color: palette.accentIcon,
                                      size: 21,
                                    ),
                                  ),
                                  if (hasRequests) ...[
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.danger,
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                        child: Text(
                                          _friendRequestCount > 99
                                              ? '99+ 新申请'
                                              : '$_friendRequestCount 新申请',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 12),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '新的朋友',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: palette.textPrimary,
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    hasRequests ? '轻点查看验证消息' : '暂无新的好友申请',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: hasRequests
                                          ? palette.onlineChipFg
                                          : palette.textSecondary,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 5,
              child: Column(
                children: [
                  Expanded(
                    child: _buildBentoMiniCard(
                      palette: palette,
                      icon: Icons.person_add_alt_1_rounded,
                      themedIcon: ShopThemedIconKind.addFriend,
                      iconBg: palette.tealTileBg,
                      iconColor: palette.tealIcon,
                      label: '添加好友',
                      onTap: _showFindFriend,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: _buildBentoMiniCard(
                      palette: palette,
                      icon: Icons.groups_rounded,
                      themedIcon: ShopThemedIconKind.groups,
                      iconBg: palette.jadeTileBg,
                      iconColor: palette.jadeIcon,
                      label: '我的群聊',
                      onTap: _openGroupList,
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

  Widget _buildBentoMiniCard({
    required _FriendsPalette palette,
    required IconData icon,
    ShopThemedIconKind? themedIcon,
    required Color iconBg,
    required Color iconColor,
    required String label,
    required VoidCallback onTap,
  }) {
    return Container(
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
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: iconBg,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  alignment: Alignment.center,
                  child: themedIcon != null
                      ? ShopThemedIcon(
                          kind: themedIcon,
                          fallback: icon,
                          color: iconColor,
                          size: 19,
                        )
                      : Icon(icon, color: iconColor, size: 18),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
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

  String? _lastHapticInitial;

  void _jumpToInitial(String initial) {
    if (!_friendScrollController.hasClients) return;
    if (_lastHapticInitial != initial) {
      _lastHapticInitial = initial;
      HapticFeedback.selectionClick();
    }
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    void moveTo(double target) {
      if (disableAnimations) {
        _friendScrollController.jumpTo(target);
      } else {
        _friendScrollController.animateTo(
          target,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
      }
    }

    if (initial == '↑') {
      moveTo(0);
      return;
    }

    final index = _filteredFriends.indexWhere((friend) {
      return FriendSortUtil.initial(
            displayName: friend.name,
            userName: friend.userName,
          ) ==
          initial;
    });
    if (index < 0) return;
    final target = (index * 81.0)
        .clamp(0.0, _friendScrollController.position.maxScrollExtent)
        .toDouble();
    moveTo(target);
  }

  void _handleIndexDrag(double localY, double totalHeight) {
    if (totalHeight <= 0) return;
    final raw = (localY / totalHeight * _alphabetIndex.length).floor();
    final idx = raw.clamp(0, _alphabetIndex.length - 1);
    _jumpToInitial(_alphabetIndex[idx]);
  }

  Widget _buildAlphabetIndex(_FriendsPalette palette) {
    return Positioned(
      key: const ValueKey('friends_alphabet_index'),
      top: 6,
      right: 2,
      bottom: MediaQuery.paddingOf(context).bottom + 14,
      child: LayoutBuilder(
        builder: (context, constraints) {
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragUpdate: (details) =>
                _handleIndexDrag(details.localPosition.dy, constraints.maxHeight),
            child: SizedBox(
              width: 16,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: _alphabetIndex.map((letter) {
                  final isTop = letter == '↑';
                  return Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _jumpToInitial(letter),
                      child: SizedBox(
                        width: 16,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            letter,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: isTop
                                  ? palette.accentIcon
                                  : palette.textSecondary.withValues(alpha: 0.78),
                              fontSize: 9,
                              fontWeight: FontWeight.w600,
                              height: 1,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildEmptyState({
    required bool searching,
    required _FriendsPalette palette,
  }) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 12),
      children: [
        SizedBox(
          height: 280,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: palette.iconTileBg,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  searching
                      ? Icons.person_search_rounded
                      : Icons.people_outline_rounded,
                  size: 30,
                  color: palette.accentIcon,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                searching ? '没有找到匹配的好友' : '暂时还没有好友',
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFriendList(
    List<Friend> filtered, {
    required bool searching,
    required _FriendsPalette palette,
  }) {
    if (filtered.isEmpty) {
      return RefreshIndicator(
        color: palette.accentIcon,
        onRefresh: _refreshFriends,
        child: _buildEmptyState(searching: searching, palette: palette),
      );
    }

    return Stack(
      children: [
        RefreshIndicator(
          color: palette.accentIcon,
          onRefresh: _refreshFriends,
          child: ListView.separated(
            controller: _friendScrollController,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              10,
              4,
              searching ? 10 : 20,
              MediaQuery.paddingOf(context).bottom + 18,
            ),
            itemCount: filtered.length,
            separatorBuilder: (context, index) => const SizedBox(height: 9),
            itemBuilder: (context, index) => _buildFriendTile(
              filtered[index],
              isSearching: searching,
              palette: palette,
            ),
          ),
        ),
        if (!searching) _buildAlphabetIndex(palette),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final palette = _FriendsPalette.of(context);
    final jadePalette = JadeGlassPalette.of(context);
    final searching = _searchQuery.trim().isNotEmpty;
    final filtered = _filteredFriends;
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
                _buildHeader(palette),
                _buildSearchBar(palette),
                if (!searching) _buildBentoShortcuts(palette),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    14,
                    0,
                    searching ? 14 : 22,
                    6,
                  ),
                  child: Row(
                    children: [
                      Text(
                        searching ? '搜索结果' : '通讯录',
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${filtered.length}',
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const Spacer(),
                      if (!searching)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 6.5,
                              height: 6.5,
                              decoration: const BoxDecoration(
                                color: Color(0xFF10B981),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              '在线优先',
                              style: TextStyle(
                                color: palette.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: KeyedSubtree(
                    key: const ValueKey('friends_list_surface'),
                    child: _buildFriendList(
                      filtered,
                      searching: searching,
                      palette: palette,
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
}

class _SoftChatBubblePainter extends CustomPainter {
  const _SoftChatBubblePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.85 * s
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
  bool shouldRepaint(_SoftChatBubblePainter oldDelegate) =>
      oldDelegate.color != color;
}

class _AvatarGlyphPainter extends CustomPainter {
  const _AvatarGlyphPainter({
    required this.glyph,
    required this.color,
    required this.fontSize,
  });

  final String glyph;
  final Color color;
  final double fontSize;

  @override
  void paint(Canvas canvas, Size size) {
    final painter = TextPainter(
      text: TextSpan(
        text: glyph,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final offset = Offset(
      (size.width - painter.width) / 2,
      (size.height - painter.height) / 2,
    );
    painter.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(_AvatarGlyphPainter oldDelegate) =>
      oldDelegate.glyph != glyph ||
      oldDelegate.color != color ||
      oldDelegate.fontSize != fontSize;
}

class _FriendsPalette {
  const _FriendsPalette({
    required this.isDark,
    required this.pageBg,
    required this.cardBg,
    required this.glassCardBg,
    required this.glassCardBorder,
    required this.glassShadow,
    required this.ambientGlowLeft,
    required this.ambientGlowRight,
    required this.textPrimary,
    required this.textSecondary,
    required this.accentIcon,
    required this.iconTileBg,
    required this.tealTileBg,
    required this.tealIcon,
    required this.jadeTileBg,
    required this.jadeIcon,
    required this.chatBtnBg,
    required this.noticeActiveBorder,
    required this.onlineChipBg,
    required this.onlineChipFg,
    required this.indexTrackBg,
  });

  final bool isDark;
  final Color pageBg;
  final Color cardBg;
  final Color glassCardBg;
  final Color glassCardBorder;
  final Color glassShadow;
  final Color ambientGlowLeft;
  final Color ambientGlowRight;
  final Color textPrimary;
  final Color textSecondary;
  final Color accentIcon;
  final Color iconTileBg;
  final Color tealTileBg;
  final Color tealIcon;
  final Color jadeTileBg;
  final Color jadeIcon;
  final Color chatBtnBg;
  final Color noticeActiveBorder;
  final Color onlineChipBg;
  final Color onlineChipFg;
  final Color indexTrackBg;

  factory _FriendsPalette.of(BuildContext context) {
    if (ShopSkin.of(context).suite != 0) {
      final p = JadeGlassPalette.of(context);
      return _FriendsPalette(
        isDark: p.isDark,
        pageBg: p.pageBg,
        glassCardBg: p.glassCardBg,
        glassCardBorder: p.glassCardBorder,
        glassShadow: p.glassShadow,
        ambientGlowLeft: p.ambientGlowLeft,
        ambientGlowRight: p.ambientGlowRight,
        textPrimary: p.textPrimary,
        textSecondary: p.textSecondary,
        accentIcon: p.accentIcon,
        iconTileBg: p.emeraldTileBg,
        cardBg: p.glassCardBg,
        tealTileBg: p.tealTileBg,
        tealIcon: p.tealIcon,
        jadeTileBg: p.jadeTileBg,
        jadeIcon: p.jadeIcon,
        chatBtnBg: p.softChipBg,
        noticeActiveBorder: p.accentIcon.withValues(alpha: .48),
        onlineChipBg: p.softChipBg,
        onlineChipFg: p.accentIcon,
        indexTrackBg: p.softChipBg,
      );
    }
    if (context.isDarkMode) {
      return const _FriendsPalette(
        isDark: true,
        pageBg: Color(0xFF0B1210),
        cardBg: Color(0xFF16231E),
        glassCardBg: Color(0xC2182520),
        glassCardBorder: Color(0x266EE7B7),
        glassShadow: Color(0x3D000000),
        ambientGlowLeft: Color(0x3810B981),
        ambientGlowRight: Color(0x242DD4BF),
        textPrimary: Color(0xFFEDF8F3),
        textSecondary: Color(0xFF89A599),
        accentIcon: Color(0xFF34D399),
        iconTileBg: Color(0x3334D399),
        tealTileBg: Color(0x332DD4BF),
        tealIcon: Color(0xFF5EEAD4),
        jadeTileBg: Color(0x334ADE80),
        jadeIcon: Color(0xFF86EFAC),
        chatBtnBg: Color(0x2610B981),
        noticeActiveBorder: Color(0x5C34D399),
        onlineChipBg: Color(0x2910B981),
        onlineChipFg: Color(0xFF6EE7B7),
        indexTrackBg: Color(0x14FFFFFF),
      );
    }
    return const _FriendsPalette(
      isDark: false,
      pageBg: Color(0xFFF3F8F6),
      cardBg: Color(0xFFFFFFFF),
      glassCardBg: Color(0xB8FFFFFF),
      glassCardBorder: Color(0xFFFFFFFF),
      glassShadow: Color(0x120F4C36),
      ambientGlowLeft: Color(0x4D6EE7B7),
      ambientGlowRight: Color(0x4099F6E4),
      textPrimary: Color(0xFF11241D),
      textSecondary: Color(0xFF677D74),
      accentIcon: Color(0xFF059669),
      iconTileBg: Color(0x2410B981),
      tealTileBg: Color(0x2414B8A6),
      tealIcon: Color(0xFF0D9488),
      jadeTileBg: Color(0x2422C55E),
      jadeIcon: Color(0xFF15803D),
      chatBtnBg: Color(0xFFECFDF5),
      noticeActiveBorder: Color(0x5910B981),
      onlineChipBg: Color(0xFFE6F9F0),
      onlineChipFg: Color(0xFF059669),
      indexTrackBg: Color(0x0D0F4C36),
    );
  }
}

// 好友数据模型
class Friend {
  final String userName;
  final String remark;
  final String name;
  final String nickName;
  final String avatar;
  final String previousAvatar;
  final String signature;
  final String time;
  final bool isOnline;

  Friend({
    required this.userName,
    required this.remark,
    required this.name,
    required this.nickName,
    required this.avatar,
    required this.previousAvatar,
    required this.signature,
    required this.time,
    required this.isOnline,
  });

  Friend copyWith({bool? isOnline, String? remark, String? name}) {
    return Friend(
      userName: userName,
      remark: remark ?? this.remark,
      name: name ?? this.name,
      nickName: nickName,
      avatar: avatar,
      previousAvatar: previousAvatar,
      signature: signature,
      time: time,
      isOnline: isOnline ?? this.isOnline,
    );
  }
}

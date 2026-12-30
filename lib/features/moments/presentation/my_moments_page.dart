import "package:flutter_base/features/plans/plans.dart";
import 'package:flutter_base/core/network/media_capacity.dart';
import 'dart:async';
import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../../shared/widgets/app_modal.dart';
import '../../../shared/widgets/jade_glass_effects.dart';
import '../../../shared/widgets/jade_glass_scaffold.dart';
import '../../star_shop/shop.dart';
import '../../star_shop/skin.dart';
import '../../star_shop/space_theme_fx.dart';
import '../../star_shop/themed_icons.dart';
import '../../spark/spark_model.dart';
import '../../spark/spark_store.dart';
import '../../spark/spark_widgets.dart';
import '../../../app/theme/app_theme_context.dart';
import '../../../core/cache/app_image_cache.dart';
import '../../../shared/widgets/photo_preview.dart';
import '../../../shared/widgets/user_avatar.dart';
import '../../user_space/presentation/space_cover.dart';
import '../../../core/media/video_media.dart';
import '../../../core/media/chat_media_saver.dart';
import '../../../model/userInfoModel.dart';
import '../../../utils/gloabl.dart';
import '../../../shared/widgets/fullscreen_image_viewer.dart';
import '../../../shared/widgets/app_video_player.dart';
import '../../../shared/widgets/app_selectable_text.dart';
import '../../../shared/pages/app_text_editor_page.dart';
import '../../nearby/data/merchant_reviews_repository.dart';
import '../../nearby/presentation/merchant_reviews_page.dart';
import '../../user_space/data/space_cover_uploader.dart';
import '../../user_space/data/user_space_repository.dart';
import '../../user_space/domain/user_space.dart';
import '../../user_space/presentation/space_message_management_page.dart';
import '../../user_space/presentation/space_content_actions.dart';
import '../data/moments_repository.dart';
import '../data/server_moments_repository.dart';
import '../domain/moment.dart';
import '../application/moment_notification_center.dart';
import 'moment_composer_page.dart';

class MyMomentsPage extends StatefulWidget {
  const MyMomentsPage({
    super.key,
    this.repository,
    this.userId,
    this.displayName,
    this.avatarUrl,
    this.allowPublishing = true,
    this.pageTitle,
    this.visibilityFilter,
    this.gender,
    this.region,
    this.signature,
    this.spaceRepository,
    this.coverUploader,
    this.reviewsRepository,
    this.notificationCenter,
  });

  final MomentsRepository? repository;
  final String? userId;
  final String? displayName;
  final String? avatarUrl;
  final bool allowPublishing;
  final String? pageTitle;
  final MomentVisibility? visibilityFilter;
  final String? gender;
  final String? region;
  final String? signature;
  final UserSpaceRepository? spaceRepository;
  final SpaceCoverUploader? coverUploader;
  final MerchantReviewsRepository? reviewsRepository;
  final MomentNotificationCenter? notificationCenter;

  @override
  State<MyMomentsPage> createState() => _MyMomentsPageState();
}

class _MyMomentsPageState extends State<MyMomentsPage> {
  final ScrollController _scrollController = ScrollController();
  late final MomentsRepository _repository;
  late final String _userId;
  late final String _displayName;
  late final String _avatarUrl;
  late final bool _isOwner;
  late final UserSpaceRepository _spaceRepository;
  late final SpaceCoverUploader _coverUploader;
  late final MomentNotificationCenter _notificationCenter;
  List<Moment> _moments = const [];
  UserSpaceData? _space;
  final Set<String> _deletingMomentIds = {};
  final _deletingComments = <String>{};
  StreamSubscription<(String, String)>? _commentRemovals;
  late final String _viewerId;
  int _spaceRequest = 0;
  int _momentsRequest = 0;
  String? _olderCursor;
  bool _loadingOlder = false;
  bool _isLoading = true;
  bool _isLoadingSpace = true;
  bool _isUpdatingCover = false;
  SparkRealtimeEvent? _spaceSparkFx;
  bool _playedDualEntrance = false;

  @override
  void initState() {
    super.initState();
    final global = GlobalUtil();
    _repository = widget.repository ?? ServerMomentsRepository.instance;
    _userId = widget.userId ?? global.userName ?? '';
    _displayName =
        widget.displayName ??
        global.userInfoModel.nickName ??
        (_userId.isEmpty ? '我' : _userId);
    _avatarUrl = widget.avatarUrl ?? _buildCurrentAvatarUrl(global);
    _isOwner = widget.allowPublishing;
    _spaceRepository =
        widget.spaceRepository ??
        (_repository is LocalMomentsRepository
            ? InMemoryUserSpaceRepository(
                currentUserName: _isOwner
                    ? _userId
                    : (global.userName ?? 'viewer'),
                initialData: UserSpaceData(
                  ownerUserName: _userId,
                  isOwner: _isOwner,
                ),
              )
            : ServerUserSpaceRepository());
    _viewerId = _spaceRepository.currentUserName;
    if (_repository is ServerMomentsRepository) {
      _commentRemovals = _repository.commentRemovals.listen(
        (ids) => _removeComment(ids.$1, ids.$2),
      );
    }
    if (_isOwner && _spaceRepository is ServerUserSpaceRepository) {
      final cover = _spaceRepository.cachedOwnCover(_userId);
      if (cover.isNotEmpty) {
        _space = UserSpaceData(
          ownerUserName: _userId,
          isOwner: true,
          coverImageUrl: cover,
        );
      }
    }
    _coverUploader = widget.coverUploader ?? ServerSpaceCoverUploader();
    _notificationCenter =
        widget.notificationCenter ?? MomentNotificationCenter.instance;
    _notificationCenter.addListener(_handleNotificationChanged);
    if (_isOwner) unawaited(_notificationCenter.initialize());
    if (!_isOwner && _userId.isNotEmpty) {
      unawaited(_initFriendSpark());
    }
    _loadSpace();
    _loadMoments();
  }

  Future<void> _initFriendSpark() async {
    SparkStore.instance.ensureListening();
    final cached = SparkStore.instance.of(_userId);
    if (cached != null && cached.unlocksDualSpaceEntrance && !_playedDualEntrance) {
      _playedDualEntrance = true;
      if (mounted) {
        setState(() {
          _spaceSparkFx = SparkRealtimeEvent(
            kind: 'dualEntrance',
            peer: _userId,
            spark: cached,
          );
        });
      }
    }
    final latest = await SparkStore.instance.fetchDetail(_userId);
    if (!mounted || latest == null) return;
    if (latest.unlocksDualSpaceEntrance && !_playedDualEntrance) {
      _playedDualEntrance = true;
      setState(() {
        _spaceSparkFx = SparkRealtimeEvent(
          kind: 'dualEntrance',
          peer: _userId,
          spark: latest,
        );
      });
    }
  }

  Future<void> _stokeFriendSpace() async {
    final (ok, already, message) = await SparkStore.instance.stokeSpace(_userId);
    if (!mounted) return;
    final spark = SparkStore.instance.of(_userId);
    if (ok && spark != null) {
      setState(() {
        _spaceSparkFx = SparkRealtimeEvent(
          kind: 'stoke',
          peer: _userId,
          spark: spark,
        );
      });
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: Duration(milliseconds: already ? 1800 : 2200),
        ),
      );
  }

  void _handleNotificationChanged() {
    if (mounted) setState(() {});
  }

  Widget _buildNotificationAction(JadeGlassPalette palette, int activeSuite) {
    final spec = ShopSkin.suiteSpec(activeSuite);
    return Tooltip(
      message: '动态互动',
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: activeSuite > 0
              ? spec.deep.withValues(alpha: 0.44)
              : Colors.black.withValues(alpha: 0.30),
          shape: BoxShape.circle,
          border: Border.all(
            color: activeSuite > 0
                ? spec.highlight.withValues(alpha: 0.56)
                : Colors.white.withValues(alpha: 0.32),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: (activeSuite > 0 ? spec.accentLight : Colors.black)
                  .withValues(alpha: 0.22),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          child: InkWell(
            key: const ValueKey('moment_notifications_button'),
            customBorder: const CircleBorder(),
            onTap: () => Navigator.pushNamed(context, '/momentNotifications'),
            child: Center(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  const Icon(
                    Icons.notifications_none_rounded,
                    size: 19,
                    color: Colors.white,
                  ),
                  if (_notificationCenter.hasUnread)
                    Positioned(
                      right: -1,
                      top: -1,
                      child: Container(
                        key: const ValueKey('moment_notifications_appbar_dot'),
                        width: 9,
                        height: 9,
                        decoration: const BoxDecoration(
                          color: Color(0xFFFF3B30),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _buildCurrentAvatarUrl(GlobalUtil global) {
    final avatarName = global.userInfoModel.avatar ?? '';
    if (_userId.isEmpty || avatarName.isEmpty) return '';
    try {
      return global.getImageURL(_userId, avatarName);
    } catch (_) {
      return '';
    }
  }

  Future<void> _loadMoments() async {
    final request = ++_momentsRequest;
    var received = false;
    if (_moments.isEmpty && _repository is CachedMomentsReader) {
      // A slow local snapshot must not delay the network request or replace
      // fresher results if it finishes last.
      unawaited(() async {
        try {
          final cached = await (_repository as CachedMomentsReader)
              .loadCachedMoments(_userId);
          if (!mounted ||
              received ||
              request != _momentsRequest ||
              cached.isEmpty) {
            return;
          }
          setState(() {
            _moments = _filterMoments(cached);
            _isLoading = false;
          });
        } catch (_) {
          // Cache is optional. The request below reports any network error.
        }
      }());
    }
    try {
      final loadedMoments = widget.allowPublishing
          ? await _repository.fetchOwnMoments(_userId)
          : await _repository.fetchUserMoments(_userId);
      if (!mounted || request != _momentsRequest) return;
      received = true;
      setState(() {
        _olderCursor =
            _isOwner &&
                _repository is ServerMomentsRepository &&
                loadedMoments.length >= 50
            ? loadedMoments.last.id
            : null;
        _moments = _filterMoments(loadedMoments);
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted || request != _momentsRequest) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('加载动态失败：$error'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _loadOlder() async {
    final before = _olderCursor;
    final revision = _momentsRequest;
    if (before == null ||
        _loadingOlder ||
        _repository is! ServerMomentsRepository) {
      return;
    }
    setState(() => _loadingOlder = true);
    try {
      final items = await _repository.earlierOwnMoments(_userId, before);
      if (!mounted || revision != _momentsRequest) return;
      final seen = _moments.map((m) => m.id).toSet();
      _moments = [
        ..._moments,
        ..._filterMoments(items).where((m) => seen.add(m.id)),
      ];
      _olderCursor = items.length == 50 && items.last.id != before
          ? items.last.id
          : null;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('加载动态失败，请重试')));
      }
    } finally {
      if (mounted) setState(() => _loadingOlder = false);
    }
  }

  List<Moment> _filterMoments(Iterable<Moment> moments) {
    return widget.visibilityFilter == null
        ? List<Moment>.of(moments)
        : moments
              .where((moment) => moment.visibility == widget.visibilityFilter)
              .toList(growable: false);
  }

  Future<void> _loadSpace() async {
    final request = ++_spaceRequest;
    try {
      final space = await _spaceRepository.fetchSpace(_userId);
      if (!mounted || request != _spaceRequest) return;
      setState(() {
        _space = space;
        _isLoadingSpace = false;
      });
    } catch (_) {
      if (!mounted || request != _spaceRequest) return;
      setState(() {
        _space ??= UserSpaceData(ownerUserName: _userId, isOwner: _isOwner);
        _isLoadingSpace = false;
      });
    }
  }

  Future<void> _changeCover() async {
    if (!_isOwner || _isUpdatingCover) return;
    final hasCustomCover = (_space?.coverImageUrl ?? '').trim().isNotEmpty;
    if (hasCustomCover) {
      final choice = await showAppSheet<String>(
        context: context,
        builder: (ctx) {
          final p = JadeGlassPalette.of(ctx);
          return AppSheet(
            title: const Text('更换空间背景'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: Icon(Icons.photo_library_outlined, color: p.accentIcon),
                  title: const Text('从相册选择高清照片'),
                  subtitle: const Text('自动适配横图/竖图比例，高清不拉伸'),
                  onTap: () => Navigator.pop(ctx, 'gallery'),
                ),
                ListTile(
                  leading: Icon(Icons.auto_awesome_outlined, color: p.accentIcon),
                  title: const Text('恢复当前主题套装超清壁纸'),
                  subtitle: const Text('使用当前穿戴套装的 2K 超清竖屏背景'),
                  onTap: () => Navigator.pop(ctx, 'reset'),
                ),
              ],
            ),
          );
        },
      );
      if (!mounted || choice == null) return;
      if (choice == 'reset') {
        setState(() => _isUpdatingCover = true);
        try {
          final coverUrl = await _spaceRepository.updateCover('');
          if (!mounted) return;
          setState(() {
            _space =
                (_space ?? UserSpaceData(ownerUserName: _userId, isOwner: true))
                    .copyWith(coverImageUrl: coverUrl);
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('已恢复为当前主题套装超清壁纸'),
              duration: Duration(seconds: 2),
            ),
          );
        } catch (error) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(uploadFailure(error, '恢复壁纸失败：$error'))),
          );
        } finally {
          if (mounted) setState(() => _isUpdatingCover = false);
        }
        return;
      }
    }
    final image = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 92,
      maxWidth: 2400,
      maxHeight: 2800,
    );
    if (image == null || !mounted) return;
    setState(() => _isUpdatingCover = true);
    try {
      final uploaded = await _coverUploader.upload(
        ownerUserName: _userId,
        localPath: image.path,
      );
      final coverUrl = await _spaceRepository.updateCover(uploaded);
      if (!mounted) return;
      setState(() {
        _space =
            (_space ?? UserSpaceData(ownerUserName: _userId, isOwner: true))
                .copyWith(coverImageUrl: coverUrl);
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(uploadFailure(error, '更换封面失败：$error'))));
    } finally {
      if (mounted) setState(() => _isUpdatingCover = false);
    }
  }

  Future<void> _leaveMessage() async {
    if (_isOwner) return;
    final content = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => AppTextEditorPage(
          title: '给$_displayName留言',
          initialValue: '',
          hintText: '写下你想说的话…',
          maxLength: 200,
          maxLines: 6,
          allowEmpty: false,
          emptyMessage: '请输入留言内容',
          saveText: '发表',
          fieldKey: const Key('space_message_editor_field'),
          saveButtonKey: const Key('publish_space_message_button'),
        ),
      ),
    );
    if (content == null || content.trim().isEmpty) return;
    try {
      final message = await _spaceRepository.addMessage(
        targetUserName: _userId,
        content: content,
      );
      if (!mounted) return;
      final current =
          _space ?? UserSpaceData(ownerUserName: _userId, isOwner: false);
      setState(() {
        _space = current.copyWith(messages: [message, ...current.messages]);
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('留言已发表')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('发表留言失败：$error')));
    }
  }

  Future<void> _manageMessages() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => SpaceMessageManagementPage(
          repository: _spaceRepository,
          ownerUserName: _userId,
          initialMessages: _space?.messages ?? const [],
          onDeleted: (id) {
            if (!mounted || _space == null) return;
            _spaceRequest++;
            setState(
              () => _space = _space!.copyWith(
                messages: _space!.messages
                    .where((item) => item.id != id)
                    .toList(),
              ),
            );
          },
        ),
      ),
    );
  }

  void _openReviews() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MerchantReviewsPage(
          repository: widget.reviewsRepository,
          userId: _userId,
          pageTitle: _isOwner ? '我的点评' : '$_displayName的点评',
        ),
      ),
    );
  }

  void _scrollToMoments() {
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(
      430,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _notificationCenter.removeListener(_handleNotificationChanged);
    _commentRemovals?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _openComposer() async {
    final published = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => MomentComposerPage(
          repository: _repository,
          authorId: _userId,
          authorName: _displayName,
          authorAvatarUrl: _avatarUrl,
        ),
      ),
    );
    if (published == true) await _loadMoments();
  }

  Future<void> _toggleLike(Moment moment) async {
    try {
      final updated = await _repository.toggleLike(
        momentId: moment.id,
        userId: _viewerId,
      );
      _replaceMoment(updated);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('点赞失败：$error'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _openCommentComposer(Moment moment) async {
    var commentDraft = '';
    final content = await showAppSheet<String>(
      context: context,
      builder: (context) => AppSheet(
        title: const Text('发表评论'),
        content: TextFormField(
          key: const Key('moment_comment_field'),
          autofocus: true,
          minLines: 1,
          maxLines: 4,
          maxLength: 200,
          onChanged: (value) => commentDraft = value,
          decoration: InputDecoration(
            hintText: '评论这条动态……',
            filled: true,
            fillColor: context.appSearchBackground,
            counterText: '',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(20),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        actions: [
          AppModalAction(
            onPressed: () {
              final value = commentDraft.trim();
              if (value.isNotEmpty) Navigator.pop(context, value);
            },
            child: const Text('发送'),
          ),
        ],
      ),
    );
    if (content == null || content.isEmpty) return;
    try {
      final updated = await _repository.addComment(
        momentId: moment.id,
        userId: _viewerId,
        displayName: _viewerId == _userId
            ? _displayName
            : (GlobalUtil().userInfoModel.nickName ?? _viewerId),
        content: content,
      );
      _replaceMoment(updated);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('评论失败：$error'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  void _replaceMoment(Moment updated) {
    if (!mounted) return;
    setState(() {
      _moments = _moments
          .map((moment) => moment.id == updated.id ? updated : moment)
          .toList();
    });
  }

  void _removeComment(String momentId, String commentId) {
    if (!mounted) return;
    final index = _moments.indexWhere((m) => m.id == momentId);
    if (index < 0) return;
    final current = _moments[index];
    final next = current.withoutComment(commentId);
    if (!identical(next, current)) _replaceMoment(next);
  }

  Future<void> _deleteComment(Moment moment, MomentComment comment) async {
    if (!moment.canDeleteComment(_viewerId, comment) ||
        !_deletingComments.add(comment.id)) {
      return;
    }
    try {
      final confirmed = await confirmSpaceDeletion(
        context,
        kind: '评论',
        author: comment.displayName,
        content: comment.content,
      );
      if (!mounted ||
          !confirmed ||
          _spaceRepository.currentUserName != _viewerId) {
        return;
      }
      await _repository.deleteComment(
        momentId: moment.id,
        commentId: comment.id,
        userId: _viewerId,
      );
      _removeComment(moment.id, comment.id);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('评论已删除')));
      }
    } catch (error) {
      if (!mounted) return;
      final unavailable = error is MomentsApiException && error.code == 103;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(unavailable ? '评论已不存在或无权删除，请刷新后重试' : '评论删除失败，请稍后重试'),
        ),
      );
    } finally {
      _deletingComments.remove(comment.id);
    }
  }

  Future<void> _deleteMoment(Moment moment) async {
    if (_deletingMomentIds.contains(moment.id)) return;
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppDialog(
        title: const Text('删除这条动态？'),
        content: const Text('动态、点赞、评论和媒体记录都会被删除，此操作无法撤销。'),
        actions: [
          AppModalAction(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          AppModalAction(
            destructive: true,
            key: const Key('confirm_delete_moment_button'),
            onPressed: () => Navigator.pop(dialogContext, true),

            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _deletingMomentIds.add(moment.id));
    try {
      await _repository.deleteMoment(momentId: moment.id, userId: _userId);
      if (!mounted) return;
      setState(() {
        _moments = _moments
            .where((item) => item.id != moment.id)
            .toList(growable: false);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('动态已删除'), duration: Duration(seconds: 2)),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('删除动态失败：$error'),
          duration: const Duration(seconds: 2),
        ),
      );
    } finally {
      if (mounted) setState(() => _deletingMomentIds.remove(moment.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return PeerSpaceThemeHost(
      targetUserName: _userId,
      isOwner: _isOwner,
      ownerDisplayName: _displayName,
      builder: (context, effectiveLook, replayEntrance) {
        final palette = JadeGlassPalette.of(context);
        final skin = ShopSkin.of(context);
        final frameStyle = effectiveLook.length > 3 ? effectiveLook[3] : 0;
        final activeSuite = skin.suite;
        final coverImageUrl = _space?.coverImageUrl ?? '';
        final pageTitle =
            widget.pageTitle ?? (_isOwner ? '我的空间' : '$_displayName的空间');
        final topPadding = MediaQuery.paddingOf(context).top;
        final isDark = Theme.of(context).brightness == Brightness.dark;

        return Scaffold(
          backgroundColor: isDark ? skin.spec.darkBg : skin.spec.lightBg,
          body: Stack(
            fit: StackFit.expand,
            children: [
              // Layer 0: Full-bleed persistent suite / cover backdrop with subtle
              // scroll parallax so starships, butterflies, and UHD artwork shine
              // continuously behind the translucent stage and moment stream.
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _scrollController,
                  builder: (context, child) {
                    final offset = _scrollController.positions.length == 1
                        ? _scrollController.offset
                        : 0.0;
                    final stretch = offset < 0
                        ? (1 + (-offset / 420)).clamp(1.0, 1.16)
                        : 1.0;
                    final parallaxY = offset > 0
                        ? (-offset * 0.07).clamp(-36.0, 0.0)
                        : 0.0;
                    return Transform.translate(
                      offset: Offset(0, parallaxY),
                      child: Transform.scale(scale: stretch, child: child),
                    );
                  },
                  child: SpaceCover(
                    imageUrl: coverImageUrl,
                    loading: _isLoadingSpace,
                    alignment: Alignment.center,
                    fullScreenAdaptive: true,
                  ),
                ),
              ),
              // Gentle readability gradient that keeps the top Theater Stage crisp
              // while softly misting the lower scrolling feed.
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const [0.0, 0.24, 0.56, 1.0],
                        colors: [
                          Colors.black.withValues(alpha: 0.22),
                          Colors.transparent,
                          (isDark ? skin.spec.darkBg : skin.spec.lightBg)
                              .withValues(alpha: isDark ? 0.34 : 0.26),
                          (isDark ? skin.spec.darkBg : skin.spec.lightBg)
                              .withValues(alpha: isDark ? 0.64 : 0.52),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // Layer 1: Scrollable Theater Stage + Floating Dome Card + Translucent Feed
              RefreshIndicator(
                edgeOffset: topPadding + 56,
                color: palette.accentIcon,
                onRefresh: () async {
                  await Future.wait([_loadMoments(), _loadSpace()]);
                },
                child: CustomScrollView(
                  controller: _scrollController,
                  physics: const BouncingScrollPhysics(
                    parent: AlwaysScrollableScrollPhysics(),
                  ),
                  slivers: [
                    SliverToBoxAdapter(
                      child: _SpaceStageHeader(
                        topPadding: topPadding,
                        userId: _userId,
                        displayName: _displayName,
                        avatarUrl: _avatarUrl,
                        momentCount: _moments.length,
                        isOwner: _isOwner,
                        frameStyle: frameStyle,
                        activeSuite: activeSuite,
                        onReplayFx: replayEntrance,
                        sparkBanner: _isOwner
                            ? null
                            : ListenableBuilder(
                                listenable: SparkStore.instance,
                                builder: (ctx, _) {
                                  final spark = SparkStore.instance.of(_userId);
                                  if (spark == null || !spark.unlocksSpaceBadge) {
                                    return const SizedBox.shrink();
                                  }
                                  return Padding(
                                    padding: const EdgeInsets.only(top: 10),
                                    child: SparkSpaceBondBanner(
                                      spark: spark,
                                      onStoke: _stokeFriendSpace,
                                    ),
                                  );
                                },
                              ),
                        gender:
                            widget.gender ??
                            (_isOwner
                                ? userGenderLabel(
                                    GlobalUtil().userInfoModel.gender,
                                  )
                                : null),
                        region:
                            widget.region ??
                            (_isOwner
                                ? GlobalUtil().userInfoModel.region
                                : null),
                        signature:
                            widget.signature ??
                            (_isOwner
                                ? GlobalUtil().userInfoModel.signature
                                : null),
                        coverImageUrl: coverImageUrl,
                        messages: _space?.messages ?? const [],
                        loadingSpace: _isLoadingSpace,
                        onLeaveMessage: _leaveMessage,
                        onManageMessages: _manageMessages,
                        onOpenMoments: _scrollToMoments,
                        onOpenReviews: _openReviews,
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 18, 14, 4),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: BackdropFilter(
                                filter: ImageFilter.blur(
                                  sigmaX: 12,
                                  sigmaY: 12,
                                ),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 13,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: activeSuite > 0
                                        ? skin.spec.deep.withValues(alpha: 0.46)
                                        : Colors.black.withValues(alpha: 0.34),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: (activeSuite > 0
                                              ? skin.spec.highlight
                                              : Colors.white)
                                          .withValues(alpha: 0.42),
                                      width: 0.9,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (activeSuite > 0) ...[
                                        Charm(activeSuite, size: 14),
                                        const SizedBox(width: 6),
                                      ] else ...[
                                        const Icon(
                                          Icons.auto_awesome_rounded,
                                          size: 14,
                                          color: Color(0xFFA7F3D0),
                                        ),
                                        const SizedBox(width: 5),
                                      ],
                                      Text(
                                        _isOwner ? '我的动态' : '他的动态',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 0.2,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4.5,
                              ),
                              decoration: BoxDecoration(
                                color: (isDark
                                        ? skin.spec.darkBg
                                        : Colors.white)
                                    .withValues(alpha: isDark ? 0.62 : 0.78),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: (activeSuite > 0
                                          ? skin.spec.highlight
                                          : palette.glassCardBorder)
                                      .withValues(alpha: 0.60),
                                  width: 0.9,
                                ),
                              ),
                              child: Text(
                                '${_moments.length} 条',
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
                    if (_isLoading)
                      const SliverToBoxAdapter(
                        child: JadeCardListSkeleton(itemCount: 3),
                      )
                    else if (_moments.isEmpty && _olderCursor == null)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: _EmptyMoments(
                          allowCreate: widget.allowPublishing,
                          onCreate: _openComposer,
                          activeSuite: activeSuite,
                        ),
                      )
                    else
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(
                          12,
                          10,
                          12,
                          MediaQuery.paddingOf(context).bottom + 98,
                        ),
                        sliver: SliverList.separated(
                          itemCount:
                              _moments.length + (_olderCursor == null ? 0 : 1),
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 12),
                          itemBuilder: (context, index) {
                            if (index == _moments.length) {
                              return Center(
                                child: _SpaceThemedActionButton(
                                  suite: activeSuite,
                                  primary: false,
                                  icon: Icons.expand_more_rounded,
                                  label: _loadingOlder ? '加载中…' : '查看更早动态',
                                  onTap: _loadingOlder ? null : _loadOlder,
                                ),
                              );
                            }
                            final moment = _moments[index];
                            return JadeStaggeredEntrance(
                              index: index,
                              child: _MomentCard(
                                key: ValueKey('moment-card-${moment.id}'),
                                moment: moment,
                                viewer: _viewerId,
                                activeSuite: activeSuite,
                                onDeleteComment: (comment) =>
                                    _deleteComment(moment, comment),
                                onLike: () => _toggleLike(moment),
                                onComment: () => _openCommentComposer(moment),
                                onDelete: widget.allowPublishing
                                    ? () => _deleteMoment(moment)
                                    : null,
                                isDeleting: _deletingMomentIds.contains(
                                  moment.id,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),

              // Layer 2: Floating Scroll-Reactive Glass Top Navigation Bar
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: _SpaceFloatingTopBar(
                  scrollController: _scrollController,
                  title: pageTitle,
                  activeSuite: activeSuite,
                  isOwner: _isOwner,
                  updatingCover: _isUpdatingCover,
                  onChangeCover: _changeCover,
                  notificationButton: _isOwner
                      ? _buildNotificationAction(palette, activeSuite)
                      : null,
                ),
              ),

              // Layer 3: Suite-Bespoke Floating Publish CTA
              if (widget.allowPublishing)
                Positioned(
                  right: 16,
                  bottom: MediaQuery.paddingOf(context).bottom + 18,
                  child: _SpaceThemedActionButton(
                    key: const Key('moment_publish_fab'),
                    suite: activeSuite,
                    primary: true,
                    large: true,
                    icon: Icons.add_rounded,
                    themedIconKind: ShopThemedIconKind.plus,
                    label: '发动态',
                    onTap: _openComposer,
                  ),
                ),

              // Layer 4: High-Level Dual Spark Space Entrance & Stoking Overlay
              if (_spaceSparkFx != null)
                Positioned.fill(
                  child: SparkCelebrationOverlay(
                    event: _spaceSparkFx!,
                    peerInitial: _displayName.isNotEmpty
                        ? String.fromCharCode(_displayName.runes.first)
                        : '友',
                    onCompleted: () {
                      if (mounted) setState(() => _spaceSparkFx = null);
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _SpaceFloatingTopBar extends StatelessWidget {
  const _SpaceFloatingTopBar({
    required this.scrollController,
    required this.title,
    required this.activeSuite,
    required this.isOwner,
    required this.updatingCover,
    required this.onChangeCover,
    this.notificationButton,
  });

  final ScrollController scrollController;
  final String title;
  final int activeSuite;
  final bool isOwner;
  final bool updatingCover;
  final VoidCallback onChangeCover;
  final Widget? notificationButton;

  @override
  Widget build(BuildContext context) {
    final spec = ShopSkin.suiteSpec(activeSuite);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final topPad = MediaQuery.paddingOf(context).top;

    return AnimatedBuilder(
      animation: scrollController,
      builder: (context, child) {
        final offset = scrollController.positions.length == 1
            ? scrollController.offset
            : 0.0;
        final t = ((offset - 40) / 140).clamp(0.0, 1.0);
        return Container(
          padding: EdgeInsets.fromLTRB(12, topPad + 6, 12, 8),
          decoration: BoxDecoration(
            color: (isDark ? spec.darkBg : spec.deep).withValues(
              alpha: t * (isDark ? 0.78 : 0.42),
            ),
            border: t > 0.2
                ? Border(
                    bottom: BorderSide(
                      color: (activeSuite > 0 ? spec.highlight : Colors.white)
                          .withValues(alpha: 0.18 * t),
                      width: 0.6,
                    ),
                  )
                : null,
          ),
          child: child,
        );
      },
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: activeSuite > 0
                  ? spec.deep.withValues(alpha: 0.44)
                  : Colors.black.withValues(alpha: 0.30),
              shape: BoxShape.circle,
              border: Border.all(
                color: (activeSuite > 0 ? spec.highlight : Colors.white)
                    .withValues(alpha: 0.45),
                width: 1,
              ),
            ),
            child: Material(
              color: Colors.transparent,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => Navigator.of(context).maybePop(),
                child: const Icon(
                  Icons.arrow_back_ios_new_rounded,
                  size: 17,
                  color: Colors.white,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Center(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: activeSuite > 0
                          ? spec.deep.withValues(alpha: 0.44)
                          : Colors.black.withValues(alpha: 0.30),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: (activeSuite > 0 ? spec.highlight : Colors.white)
                            .withValues(alpha: 0.42),
                        width: 0.9,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (activeSuite > 0) ...[
                          Charm(activeSuite, size: 13),
                          const SizedBox(width: 6),
                        ],
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (isOwner) ...[
            _SpaceThemedActionButton(
              key: const Key('change_space_cover_button'),
              suite: activeSuite,
              primary: false,
              darkBackdrop: true,
              compact: true,
              icon: updatingCover
                  ? Icons.hourglass_top_rounded
                  : Icons.photo_camera_outlined,
              label: updatingCover ? '上传中' : '更换封面',
              onTap: updatingCover ? null : onChangeCover,
            ),
            if (notificationButton != null) ...[
              const SizedBox(width: 6),
              notificationButton!,
            ],
          ] else
            const SizedBox(width: 36),
        ],
      ),
    );
  }
}

class _SpaceStageHeader extends StatelessWidget {
  const _SpaceStageHeader({
    required this.topPadding,
    required this.userId,
    required this.displayName,
    required this.avatarUrl,
    required this.momentCount,
    required this.isOwner,
    required this.coverImageUrl,
    required this.messages,
    required this.loadingSpace,
    required this.onLeaveMessage,
    required this.onManageMessages,
    required this.onOpenMoments,
    required this.onOpenReviews,
    this.frameStyle = 0,
    this.activeSuite = 0,
    this.onReplayFx,
    this.gender,
    this.region,
    this.signature,
    this.sparkBanner,
  });

  final double topPadding;
  final String userId;
  final String displayName;
  final String avatarUrl;
  final int momentCount;
  final bool isOwner;
  final int frameStyle;
  final int activeSuite;
  final VoidCallback? onReplayFx;
  final String coverImageUrl;
  final List<SpaceGuestbookMessage> messages;
  final bool loadingSpace;
  final VoidCallback onLeaveMessage;
  final VoidCallback onManageMessages;
  final VoidCallback onOpenMoments;
  final VoidCallback onOpenReviews;
  final String? gender;
  final String? region;
  final String? signature;
  final Widget? sparkBanner;

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final skin = ShopSkin.of(context);
    final spec = skin.spec;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final profileParts = <String>[
      if ((gender ?? '').trim().isNotEmpty) gender!.trim(),
      if ((region ?? '').trim().isNotEmpty) region!.trim(),
    ];
    final suiteName = activeSuite > 0 ? ShopCatalog.nameOf(activeSuite) : '';

    return Column(
      children: [
        // Grand Open Theater Stage Window: shows full-bleed suite artwork,
        // cruising starships/butterflies/whale, and drifting guestbook danmaku.
        SizedBox(
          height: topPadding + 206,
          width: double.infinity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (coverImageUrl.trim().isNotEmpty)
                GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: () => showFullscreenPhoto(
                    context,
                    coverImageUrl,
                    thumbnailSide: 960,
                  ),
                ),
              if (!loadingSpace)
                Positioned(
                  left: 0,
                  right: 0,
                  top: topPadding + 52,
                  bottom: 36,
                  child: _SpaceDanmaku(messages: messages.take(5).toList()),
                ),
            ],
          ),
        ),

        // Center-Stage Floating Dome Showcase Card with Overlapping Hero Avatar
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.topCenter,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                  child: CustomPaint(
                    painter: _SpaceStageCardOrnamentPainter(
                      suite: activeSuite,
                      spec: spec,
                      isDark: isDark,
                    ),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(16, 48, 16, 16),
                      decoration: BoxDecoration(
                        color: (isDark ? spec.darkBg : Colors.white).withValues(
                          alpha: isDark ? 0.68 : 0.78,
                        ),
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(
                          color: (activeSuite > 0
                                  ? spec.highlight
                                  : Colors.white)
                              .withValues(alpha: isDark ? 0.42 : 0.84),
                          width: 1.2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: (activeSuite > 0
                                    ? spec.accentLight
                                    : Colors.black)
                                .withValues(alpha: isDark ? 0.26 : 0.14),
                            blurRadius: 24,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          Text(
                            displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontSize: 21,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.2,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 6,
                            runSpacing: 5,
                            children: [
                              if (activeSuite > 0)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        spec.accentLight.withValues(
                                          alpha: isDark ? 0.30 : 0.16,
                                        ),
                                        spec.accentEndLight.withValues(
                                          alpha: isDark ? 0.26 : 0.14,
                                        ),
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: spec.accentLight.withValues(
                                        alpha: 0.34,
                                      ),
                                      width: 0.85,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Charm(activeSuite, size: 12),
                                      const SizedBox(width: 4),
                                      Text(
                                        '$suiteName · ${spec.badgeLabel}',
                                        style: TextStyle(
                                          color: isDark
                                              ? spec.highlight
                                              : spec.accentLight,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              Text(
                                '账号：$userId',
                                style: TextStyle(
                                  color: palette.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                              for (final part in profileParts)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: palette.softChipBg,
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: palette.softChipBorder,
                                      width: 0.8,
                                    ),
                                  ),
                                  child: Text(
                                    part,
                                    style: TextStyle(
                                      color: palette.accentIcon,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          if ((signature ?? '').trim().isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(
                              signature!.trim(),
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: palette.textSecondary,
                                fontSize: 13,
                                height: 1.4,
                              ),
                            ),
                          ],
                          if (sparkBanner != null) sparkBanner!,
                          const SizedBox(height: 14),

                          // Suite-Bespoke Primary Action Dock
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              if (isOwner)
                                _SpaceThemedActionButton(
                                  key: const Key(
                                    'manage_space_messages_button',
                                  ),
                                  suite: activeSuite,
                                  primary: true,
                                  icon: Icons.tune_rounded,
                                  label: messages.isEmpty
                                      ? '管理留言'
                                      : '管理留言 · ${messages.length}',
                                  onTap: onManageMessages,
                                )
                              else
                                _SpaceThemedActionButton(
                                  key: const Key('leave_space_message_button'),
                                  suite: activeSuite,
                                  primary: true,
                                  icon: Icons.chat_bubble_outline_rounded,
                                  label: '留言',
                                  onTap: onLeaveMessage,
                                ),
                              if (!isOwner && messages.isNotEmpty)
                                _SpaceThemedActionButton(
                                  key: const Key('view_space_messages_button'),
                                  suite: activeSuite,
                                  primary: false,
                                  icon: Icons.forum_outlined,
                                  label: '留言板 · ${messages.length}',
                                  onTap: onManageMessages,
                                ),
                              if (activeSuite > 0 && onReplayFx != null)
                                _SpaceThemedActionButton(
                                  suite: activeSuite,
                                  primary: false,
                                  icon: Icons.auto_awesome_rounded,
                                  label: '空间特效',
                                  onTap: onReplayFx,
                                ),
                            ],
                          ),

                          const SizedBox(height: 14),
                          // Dual Suite-Tinted Feature Dock (Moments & Reviews)
                          Row(
                            children: [
                              Expanded(
                                child: _SpaceShortcut(
                                  key: const Key('space_moments_shortcut'),
                                  suite: activeSuite,
                                  icon: Icons.photo_library_outlined,
                                  themedIconKind: ShopThemedIconKind.space,
                                  iconBg: palette.emeraldTileBg,
                                  iconColor: palette.accentIcon,
                                  title: isOwner ? '我的动态' : '他的动态',
                                  subtitle: '$momentCount 条动态',
                                  onTap: onOpenMoments,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _SpaceShortcut(
                                  key: const Key('space_reviews_shortcut'),
                                  suite: activeSuite,
                                  icon: Icons.storefront_outlined,
                                  themedIconKind: ShopThemedIconKind.shop,
                                  iconBg: palette.tealTileBg,
                                  iconColor: palette.tealIcon,
                                  title: isOwner ? '我的点评' : '他的点评',
                                  subtitle: '查看收藏与点评',
                                  onTap: onOpenReviews,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // Floating Centered Hero Avatar with Luminous Suite Aura
              Positioned(
                top: -42,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: (isDark ? spec.darkBg : Colors.white).withValues(
                      alpha: 0.72,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: (activeSuite > 0
                                ? spec.accentLight
                                : palette.accentIcon)
                            .withValues(alpha: 0.36),
                        blurRadius: 20,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                  child: DressedAvatar(
                    style: frameStyle,
                    child: _MomentAvatar(
                      avatarUrl: avatarUrl,
                      displayName: displayName,
                      radius: 38,
                      borderWidth: 2.5,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SpaceDanmaku extends StatelessWidget {
  const _SpaceDanmaku({required this.messages});

  final List<SpaceGuestbookMessage> messages;

  @override
  Widget build(BuildContext context) {
    if (messages.isEmpty) return const SizedBox.shrink();
    return IgnorePointer(
      child: Stack(
        children: [
          for (var index = 0; index < messages.length; index++)
            Positioned(
              left: 0,
              right: 0,
              top: 4 + (index % 3) * 38,
              height: 34,
              child: _DanmakuLane(
                key: ValueKey('space-danmaku-${messages[index].id}'),
                text:
                    '${messages[index].authorNickName}: ${messages[index].content}',
                delay: Duration(milliseconds: index * 850),
              ),
            ),
        ],
      ),
    );
  }
}

class _DanmakuLane extends StatefulWidget {
  const _DanmakuLane({super.key, required this.text, required this.delay});

  final String text;
  final Duration delay;

  @override
  State<_DanmakuLane> createState() => _DanmakuLaneState();
}

class _DanmakuLaneState extends State<_DanmakuLane>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: Duration(seconds: 8 + (widget.text.length / 8).round()),
    );
    Future<void>.delayed(widget.delay, () {
      if (mounted) _controller.repeat();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final estimatedWidth = (widget.text.characters.length * 15 + 34)
            .clamp(120, 360)
            .toDouble();
        return ClipRect(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              final x =
                  constraints.maxWidth -
                  (_controller.value * (constraints.maxWidth + estimatedWidth));
              return Transform.translate(offset: Offset(x, 0), child: child);
            },
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 360),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.42),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.22),
                    width: 0.8,
                  ),
                ),
                child: Text(
                  widget.text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Suite-bespoke action button used across the Space page (Manage/Leave Message,
/// Guestbook, Replay FX, Change Cover, Publish FAB, Load Older).
/// Each theme suite renders its own geometry, glowing gradient, rim, and vector
/// filigree ornament (holographic brackets for Space, lace+heart for Maiden,
/// leaves+fireflies for Forest, sakura petals, ocean bubbles, cosmic orbit, etc.).
class _SpaceThemedActionButton extends StatelessWidget {
  const _SpaceThemedActionButton({
    super.key,
    required this.suite,
    required this.icon,
    required this.label,
    required this.onTap,
    this.primary = false,
    this.compact = false,
    this.large = false,
    this.darkBackdrop = false,
    this.themedIconKind,
  });

  final int suite;
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool primary;
  final bool compact;
  final bool large;
  final bool darkBackdrop;
  final ShopThemedIconKind? themedIconKind;

  @override
  Widget build(BuildContext context) {
    final spec = ShopSkin.suiteSpec(suite);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pack = suite == 0 ? 0 : spec.iconPack;
    // Sci-fi Quantum Orbit (#4) uses crisp angled tech pill corners; others rounded.
    final radius = pack == 4
        ? (large ? 16.0 : 12.0)
        : (large ? 26.0 : 999.0);

    final primaryColors = suite == 0
        ? const [Color(0xFF07C160), Color(0xFF10B981)]
        : pack == 7
        ? const [Color(0xFFD9468F), Color(0xFF8B5CF6), Color(0xFF38BDF8)]
        : [spec.accentLight, spec.accentEndLight];

    final bgColor = primary
        ? null
        : darkBackdrop
        ? (suite > 0 ? spec.deep : Colors.black).withValues(alpha: 0.44)
        : (isDark ? spec.darkBg : Colors.white).withValues(
            alpha: isDark ? 0.56 : 0.72,
          );

    final borderColor = primary
        ? (suite > 0 ? spec.highlight : Colors.white).withValues(
            alpha: pack == 4 ? 0.88 : 0.58,
          )
        : darkBackdrop
        ? (suite > 0 ? spec.highlight : Colors.white).withValues(alpha: 0.50)
        : (suite > 0 ? spec.accentLight : const Color(0xFF10B981)).withValues(
            alpha: isDark ? 0.44 : 0.28,
          );

    final fgColor = primary || darkBackdrop
        ? Colors.white
        : (isDark
              ? (suite > 0 ? spec.highlight : const Color(0xFF6EE7B7))
              : (suite > 0 ? spec.accentLight : const Color(0xFF0E7A56)));

    final pad = large
        ? const EdgeInsets.symmetric(horizontal: 19, vertical: 13)
        : compact
        ? const EdgeInsets.symmetric(horizontal: 10, vertical: 6.5)
        : const EdgeInsets.symmetric(horizontal: 14, vertical: 8.5);

    final iconSz = large ? 20.0 : (compact ? 14.5 : 16.0);
    final fontSz = large ? 15.0 : (compact ? 11.5 : 13.0);

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: primary
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: primaryColors,
              )
            : null,
        color: bgColor,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: borderColor,
          width: primary && pack == 4 ? 1.3 : 1.0,
        ),
        boxShadow: primary
            ? [
                BoxShadow(
                  color: primaryColors.first.withValues(
                    alpha: pack == 4 ? 0.44 : 0.30,
                  ),
                  blurRadius: large ? 18 : 13,
                  offset: const Offset(0, 5),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: CustomPaint(
          painter: suite > 0
              ? _SpaceButtonOrnamentPainter(
                  pack: pack,
                  spec: spec,
                  primary: primary,
                  darkBackdrop: darkBackdrop,
                )
              : null,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(radius),
              child: Padding(
                padding: pad,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (themedIconKind != null && suite > 0)
                      ShopThemedIcon(
                        kind: themedIconKind!,
                        fallback: icon,
                        size: iconSz,
                        color: fgColor,
                      )
                    else
                      Icon(icon, size: iconSz, color: fgColor),
                    SizedBox(width: compact ? 4.5 : 6),
                    Text(
                      label,
                      style: TextStyle(
                        color: fgColor,
                        fontSize: fontSz,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.15,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SpaceButtonOrnamentPainter extends CustomPainter {
  const _SpaceButtonOrnamentPainter({
    required this.pack,
    required this.spec,
    required this.primary,
    required this.darkBackdrop,
  });

  final int pack;
  final ShopSuiteSpec spec;
  final bool primary;
  final bool darkBackdrop;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final ink = primary || darkBackdrop ? Colors.white : spec.accentLight;
    final hi = primary || darkBackdrop ? spec.highlight : spec.accentEndLight;

    // Subtle specular sheen across top third.
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, size.height * 0.45),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: primary ? 0.24 : 0.14),
            Colors.transparent,
          ],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height * 0.45)),
    );

    switch (pack) {
      case 1: // 浅海鲸歌：珍珠泡泡 + 柔和浪纹
        canvas.drawCircle(
          Offset(size.width - 10, size.height * 0.34),
          3.4,
          Paint()
            ..color = ink.withValues(alpha: 0.42)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.0,
        );
        canvas.drawCircle(
          Offset(size.width - 17, size.height * 0.68),
          1.7,
          Paint()..color = hi.withValues(alpha: 0.55),
        );
      case 2: // 星环漫游：斜向星轨弧 + 鎏金星芒
        final arc = Path()
          ..moveTo(4, size.height * 0.88)
          ..quadraticBezierTo(
            size.width * 0.55,
            size.height * 0.15,
            size.width - 4,
            size.height * 0.24,
          );
        canvas.drawPath(
          arc,
          Paint()
            ..color = hi.withValues(alpha: 0.36)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.0,
        );
        _drawTinyStar(
          canvas,
          Offset(size.width - 10, 8),
          3.2,
          Paint()..color = const Color(0xFFFDE68A).withValues(alpha: 0.78),
        );
      case 3: // 樱糖云梦：飘落樱瓣剪影
        canvas.save();
        canvas.translate(size.width - 11, size.height * 0.32);
        canvas.rotate(0.45);
        final p = Path()
          ..moveTo(0, -4)
          ..cubicTo(3.5, -2, 3.2, 2, 0, 4)
          ..cubicTo(-3.2, 2, -3.5, -2, 0, -4)
          ..close();
        canvas.drawPath(p, Paint()..color = ink.withValues(alpha: 0.38));
        canvas.restore();
      case 4: // 苍穹跃迁：硬核量子四角瞄准括号 + 细扫描线
        final p = Paint()
          ..color = const Color(0xFF7DF9FF).withValues(alpha: 0.85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.25
          ..strokeCap = StrokeCap.round;
        const m = 4.0;
        const l = 7.0;
        // Top-left & bottom-right holographic brackets.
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
      case 5: // 星海晨曦：太阳帆斜翼光带 + 鎏金星点
        final sail = Path()
          ..moveTo(size.width - 22, 0)
          ..lineTo(size.width - 6, 0)
          ..lineTo(size.width - 16, size.height)
          ..lineTo(size.width - 26, size.height)
          ..close();
        canvas.drawPath(
          sail,
          Paint()..color = const Color(0xFFFDE68A).withValues(alpha: 0.22),
        );
        _drawTinyStar(
          canvas,
          Offset(size.width - 10, 9),
          3.0,
          Paint()..color = const Color(0xFFFDE68A).withValues(alpha: 0.82),
        );
      case 6: // 夏森幽语：嫩绿叶片 + 暖黄萤火
        canvas.save();
        canvas.translate(size.width - 11, size.height * 0.35);
        canvas.rotate(0.5);
        final leaf = Path()
          ..moveTo(0, -4.5)
          ..cubicTo(3.8, -1.5, 3.2, 2.5, 0, 4.5)
          ..cubicTo(-3.2, 2.5, -3.8, -1.5, 0, -4.5)
          ..close();
        canvas.drawPath(leaf, Paint()..color = hi.withValues(alpha: 0.45));
        canvas.restore();
        canvas.drawCircle(
          Offset(10, size.height - 7),
          2.0,
          Paint()..color = const Color(0xFFFEF9C3).withValues(alpha: 0.85),
        );
      case 7: // 初夏绮梦：蕾丝波浪花边 + 玫瑰小心心 + 晨金星芒
        final lace = Path()..moveTo(8, size.height - 2.5);
        for (double x = 8; x < size.width - 10; x += 9) {
          lace.quadraticBezierTo(
            x + 4.5,
            size.height - 6.0,
            (x + 9).clamp(8.0, size.width - 8),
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
        _drawTinyStar(
          canvas,
          Offset(size.width - 10, 8),
          3.1,
          Paint()..color = const Color(0xFFFDE68A).withValues(alpha: 0.88),
        );
      default:
        break;
    }
  }

  @override
  bool shouldRepaint(_SpaceButtonOrnamentPainter old) =>
      old.pack != pack ||
      old.primary != primary ||
      old.darkBackdrop != darkBackdrop;
}

class _SpaceStageCardOrnamentPainter extends CustomPainter {
  const _SpaceStageCardOrnamentPainter({
    required this.suite,
    required this.spec,
    required this.isDark,
  });

  final int suite;
  final ShopSuiteSpec spec;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    if (suite <= 0 || size.isEmpty) return;
    final pack = spec.iconPack;
    final accent = isDark ? spec.highlight : spec.accentLight;

    // Subtle top luminous crown highlight under the floating avatar.
    final crownGlow = Rect.fromCenter(
      center: Offset(size.width / 2, 0),
      width: size.width * 0.56,
      height: 54,
    );
    canvas.drawOval(
      crownGlow,
      Paint()
        ..shader = RadialGradient(
          colors: [
            accent.withValues(alpha: isDark ? 0.22 : 0.14),
            Colors.transparent,
          ],
        ).createShader(crownGlow),
    );

    if (pack == 4) {
      // Sci-fi tech brackets in top-left & top-right corners of the Stage Card.
      final p = Paint()
        ..color = const Color(0xFF38E8FF).withValues(alpha: 0.65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(const Offset(16, 26), const Offset(16, 16), p);
      canvas.drawLine(const Offset(16, 16), const Offset(28, 16), p);
      canvas.drawLine(
        Offset(size.width - 16, 26),
        Offset(size.width - 16, 16),
        p,
      );
      canvas.drawLine(
        Offset(size.width - 16, 16),
        Offset(size.width - 28, 16),
        p,
      );
    } else if (pack == 7) {
      // Youthful maiden pearl dots & sparkling twin stars on top corners.
      for (int i = 0; i < 4; i++) {
        canvas.drawCircle(
          Offset(20.0 + i * 8.0, 16.0),
          1.4,
          Paint()..color = const Color(0xFFFDE68A).withValues(alpha: 0.72),
        );
        canvas.drawCircle(
          Offset(size.width - 20.0 - i * 8.0, 16.0),
          1.4,
          Paint()..color = const Color(0xFF7DD3FC).withValues(alpha: 0.72),
        );
      }
      _drawTinyStar(
        canvas,
        Offset(size.width - 22, 32),
        4.2,
        Paint()..color = const Color(0xFFFDE68A).withValues(alpha: 0.75),
      );
    } else if (pack == 2 || pack == 5) {
      // Delicate orbital arc across the upper backdrop of the Stage Card.
      final arc = Path()
        ..moveTo(14, 48)
        ..quadraticBezierTo(size.width * 0.5, 4, size.width - 14, 38);
      canvas.drawPath(
        arc,
        Paint()
          ..color = accent.withValues(alpha: 0.24)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    } else {
      // Soft twin sparkles on left/right upper corners.
      _drawTinyStar(
        canvas,
        const Offset(24, 24),
        3.8,
        Paint()..color = accent.withValues(alpha: 0.42),
      );
      _drawTinyStar(
        canvas,
        Offset(size.width - 24, 24),
        3.2,
        Paint()..color = spec.highlight.withValues(alpha: 0.52),
      );
    }
  }

  @override
  bool shouldRepaint(_SpaceStageCardOrnamentPainter old) =>
      old.suite != suite || old.isDark != isDark;
}

void _drawTinyStar(Canvas canvas, Offset c, double r, Paint paint) {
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

class _SpaceShortcut extends StatelessWidget {
  const _SpaceShortcut({
    super.key,
    this.suite = 0,
    required this.icon,
    this.themedIconKind,
    required this.iconBg,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final int suite;
  final IconData icon;
  final ShopThemedIconKind? themedIconKind;
  final Color iconBg;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final spec = ShopSkin.suiteSpec(suite);
    final pack = suite == 0 ? 0 : spec.iconPack;
    final radius = pack == 4 ? 13.0 : 17.0;
    return Material(
      color: palette.softChipBg,
      borderRadius: BorderRadius.circular(radius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(
              color: suite > 0
                  ? spec.accentLight.withValues(alpha: 0.22)
                  : palette.softChipBorder,
              width: 1,
            ),
          ),
          child: Row(
            children: [
              JadeGlassIconBox(
                icon: icon,
                themedIcon: themedIconKind,
                background: iconBg,
                color: iconColor,
                size: 36,
                iconSize: 19,
                radius: pack == 4 ? 10 : 12,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 1.5),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 11.5,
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

class _EmptyMoments extends StatelessWidget {
  const _EmptyMoments({
    required this.allowCreate,
    required this.onCreate,
    this.activeSuite = 0,
  });

  final bool allowCreate;
  final VoidCallback onCreate;
  final int activeSuite;

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return Center(
      key: const Key('moments_empty_state'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 88),
        child: JadeGlassCard(
          radius: 26,
          padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 26),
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
                child: Icon(
                  Icons.photo_library_outlined,
                  color: palette.accentIcon,
                  size: 30,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                allowCreate ? '还没有发布过动态' : '暂无可见动态',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 16.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                allowCreate ? '记录生活片段，在这里回看自己的每一刻' : '对方还没有发布你可以查看的动态',
                textAlign: TextAlign.center,
                style: TextStyle(color: palette.textSecondary, fontSize: 13),
              ),
              if (allowCreate) ...[
                const SizedBox(height: 18),
                _SpaceThemedActionButton(
                  suite: activeSuite,
                  primary: true,
                  icon: Icons.edit_outlined,
                  label: '发布第一条动态',
                  onTap: onCreate,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _MomentCard extends StatelessWidget {
  final String viewer;
  final ValueChanged<MomentComment> onDeleteComment;
  const _MomentCard({
    super.key,
    required this.viewer,
    required this.onDeleteComment,
    required this.moment,
    required this.onLike,
    required this.onComment,
    this.activeSuite = 0,
    this.onDelete,
    this.isDeleting = false,
  });

  final Moment moment;
  final int activeSuite;
  final VoidCallback onLike;
  final VoidCallback onComment;
  final VoidCallback? onDelete;
  final bool isDeleting;

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final spec = ShopSkin.suiteSpec(activeSuite);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ClipRRect(
      key: ValueKey('moment-${moment.id}'),
      borderRadius: BorderRadius.circular(22),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          padding: const EdgeInsets.fromLTRB(15, 14, 15, 12),
          decoration: BoxDecoration(
            color: (isDark ? spec.darkBg : Colors.white).withValues(
              alpha: isDark ? 0.66 : 0.84,
            ),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: (activeSuite > 0 ? spec.highlight : Colors.white)
                  .withValues(alpha: isDark ? 0.28 : 0.82),
              width: 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: (activeSuite > 0 ? spec.accentLight : Colors.black)
                    .withValues(alpha: isDark ? 0.16 : 0.08),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _MomentAvatar(
                avatarUrl: moment.authorAvatarUrl,
                displayName: moment.authorName,
                radius: 21,
                borderWidth: 1.5,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Author header row aligned with indented content column
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            moment.authorName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        _VisibilityBadge(visibility: moment.visibility),
                        if (onDelete != null)
                          AppMenuButton<String>(
                            key: ValueKey('moment-menu-${moment.id}'),
                            enabled: !isDeleting,
                            tooltip: '动态操作',
                            child: SizedBox(
                              width: 32,
                              height: 28,
                              child: Center(
                                child: isDeleting
                                    ? SizedBox.square(
                                        dimension: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: palette.accentIcon,
                                        ),
                                      )
                                    : Icon(
                                        Icons.more_horiz_rounded,
                                        size: 20,
                                        color: palette.textSecondary,
                                      ),
                              ),
                            ),
                            onSelected: (value) {
                              if (value == 'delete') onDelete?.call();
                            },
                            items: (sheet) => [
                              ListTile(
                                leading: Icon(
                                  Icons.delete_outline,
                                  color: Theme.of(sheet).colorScheme.error,
                                ),
                                title: Text(
                                  '删除动态',
                                  style: TextStyle(
                                    color: Theme.of(sheet).colorScheme.error,
                                  ),
                                ),
                                onTap: () => Navigator.pop(sheet, 'delete'),
                              ),
                            ],
                          ),
                      ],
                    ),
                    // Double-tap-to-like wraps body text + media tightly
                    JadeDoubleTapHeartOverlay(
                      onDoubleTapLike: () {
                        if (!moment.isLiked) onLike();
                      },
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (moment.content.isNotEmpty) ...[
                            const SizedBox(height: 5),
                            if (isPlanCard(moment.content))
                              PlanCard(moment.content)
                            else
                              AppSelectableText(
                                moment.content,
                                style: TextStyle(
                                  color: palette.textPrimary,
                                  fontSize: 15.5,
                                  height: 1.52,
                                ),
                              ),
                          ],
                          if (moment.mediaPaths.isNotEmpty) ...[
                            SizedBox(height: moment.content.isNotEmpty ? 9 : 7),
                            _MomentMediaGrid(
                              paths: moment.mediaPaths,
                              thumbnails: moment.mediaThumbnails,
                              localPaths: moment.localMediaPaths,
                              localThumbnailPaths: moment.localThumbnailPaths,
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    // Footer meta (time + optional location) & compact pill actions
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            (moment.location?.isNotEmpty ?? false)
                                ? '${_formatMomentTime(moment.createdAt)} · ${moment.location!}'
                                : _formatMomentTime(moment.createdAt),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: palette.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: moment.isLiked
                                ? const Color(0xFFFF4D6D).withValues(
                                    alpha: isDark ? 0.20 : 0.11,
                                  )
                                : palette.softChipBg,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: JadeLikeBurstButton(
                            key: ValueKey('like-${moment.id}'),
                            liked: moment.isLiked,
                            count: moment.likeCount,
                            zeroText: '点赞',
                            icon: Icons.favorite_rounded,
                            outlineIcon: Icons.favorite_border_rounded,
                            activeColor: const Color(0xFFFF4D6D),
                            iconSize: 16,
                            onTap: onLike,
                          ),
                        ),
                        const SizedBox(width: 7),
                        InkWell(
                          key: ValueKey('comment-${moment.id}'),
                          onTap: onComment,
                          borderRadius: BorderRadius.circular(999),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: palette.softChipBg,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.chat_bubble_outline_rounded,
                                  size: 15,
                                  color: palette.textSecondary,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  moment.comments.isEmpty
                                      ? '评论'
                                      : '${moment.comments.length}',
                                  style: TextStyle(
                                    color: palette.textSecondary,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (moment.comments.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _CommentsPreview(
                        moment: moment,
                        viewer: viewer,
                        onDelete: onDeleteComment,
                      ),
                    ],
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

class _MomentAvatar extends StatelessWidget {
  const _MomentAvatar({
    required this.avatarUrl,
    required this.displayName,
    required this.radius,
    this.borderWidth = 0,
  });

  final String avatarUrl;
  final String displayName;
  final double radius;
  final double borderWidth;

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return Container(
      padding: EdgeInsets.all(borderWidth),
      decoration: BoxDecoration(
        color: palette.glassCardBg,
        shape: BoxShape.circle,
        border: Border.all(
          color: borderWidth > 2
              ? palette.accentIcon.withValues(alpha: 0.40)
              : palette.glassCardBorder,
          width: 1,
        ),
      ),
      child: Semantics(
        label: displayName,
        image: true,
        child: UserAvatar(imageUrl: avatarUrl, radius: radius),
      ),
    );
  }
}

class _MomentMediaGrid extends StatelessWidget {
  const _MomentMediaGrid({
    required this.paths,
    required this.thumbnails,
    required this.localPaths,
    required this.localThumbnailPaths,
  });

  final List<String> paths;
  final Map<String, String> thumbnails;
  final Map<String, String> localPaths;
  final Map<String, String> localThumbnailPaths;

  bool _isRemote(String path) =>
      path.startsWith('http://') || path.startsWith('https://');

  String? _existingLocal(Map<String, String> values, String remoteUrl) {
    final path = values[remoteUrl];
    if (path == null || path.isEmpty) return null;
    final file = File(path);
    return file.existsSync() && file.lengthSync() > 0 ? path : null;
  }

  String _fileName(String path) {
    final uri = Uri.tryParse(path);
    final candidate =
        uri?.queryParameters['imageName'] ??
        uri?.queryParameters['videoName'] ??
        (uri?.pathSegments.isNotEmpty == true ? uri!.pathSegments.last : path);
    return candidate.trim().isEmpty
        ? (isVideoPath(path) ? 'moment_video.mp4' : 'moment_image.jpg')
        : candidate;
  }

  Future<void> _save(BuildContext context, String path) async {
    try {
      if (isVideoPath(path)) {
        final localPath = _existingLocal(localPaths, path);
        await const ChatMediaSaver().saveVideo(
          source: path,
          fileName: _fileName(path),
          localPath: localPath ?? (_isRemote(path) ? null : path),
        );
      } else {
        await const ChatMediaSaver().saveImage(
          source: _existingLocal(localPaths, path) ?? path,
          fileName: _fileName(path),
        );
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isVideoPath(path) ? '视频已保存到系统相册' : '照片已保存到系统相册'),
          ),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('保存失败，请检查相册权限')));
      }
    }
  }

  Future<void> _showSaveMenu(BuildContext context, String path) async {
    final save = await showAppMenu<bool>(
      context: context,
      title: '媒体操作',
      items: (context) => [
        ListTile(
          key: const Key('save_moment_media'),
          leading: const Icon(Icons.download_rounded),
          title: const Text('保存到本地'),
          onTap: () => Navigator.pop(context, true),
        ),
      ],
    );
    if (save == true && context.mounted) await _save(context, path);
  }

  @override
  Widget build(BuildContext context) {
    final count = paths.length.clamp(1, 9);
    final columns = count == 1 ? 1 : (count == 2 || count == 4 ? 2 : 3);
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = count == 1
            ? (constraints.maxWidth * 0.80).clamp(0.0, 236.0)
            : constraints.maxWidth;
        final radius = count == 1 ? 13.0 : 10.0;
        return Align(
          alignment: Alignment.centerLeft,
          child: SizedBox(
            width: maxWidth,
            child: GridView.builder(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                crossAxisSpacing: 5,
                mainAxisSpacing: 5,
              ),
              itemCount: count,
              itemBuilder: (context, index) {
                final path = paths[index];
                if (isVideoPath(path)) {
                  final localPath = _existingLocal(localPaths, path);
                  final localThumbnailPath = _existingLocal(
                    localThumbnailPaths,
                    path,
                  );
                  return AppVideoPreview(
                    key: ValueKey('moment_video_$index'),
                    source: localPath ?? path,
                    isLocal: localPath != null || !_isRemote(path),
                    width: double.infinity,
                    height: double.infinity,
                    fileName: _fileName(path),
                    coverSource: localThumbnailPath ?? thumbnails[path],
                    coverIsLocal: localThumbnailPath != null,
                    autoCacheRemote: localPath == null && _isRemote(path),
                    onLongPress: () => _showSaveMenu(context, path),
                  );
                }
                final local = _isRemote(path)
                    ? _existingLocal(localPaths, path)
                    : path;
                final original = local == null
                    ? AppImageCache.provider(path)
                    : FileImage(File(local));
                return GestureDetector(
                  key: ValueKey('moment_image_$index'),
                  onTap: () => local == null
                      ? showFullscreenPhoto(
                          context,
                          path,
                          thumbnailSide: 320,
                          onSave: () => _save(context, path),
                        )
                      : showFullscreenImage(
                          context,
                          imageProvider: original,
                          onSave: () => _save(context, path),
                        ),
                  onLongPress: () => _showSaveMenu(context, path),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(radius),
                    child: PhotoPreview(
                      image: original,
                      thumbnailSide: 320,
                      maxDecodeSide: columns == 3
                          ? 512
                          : columns == 2
                          ? 768
                          : 1280,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => ColoredBox(
                        color: context.appSearchBackground,
                        child: const Icon(Icons.broken_image_outlined),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _VisibilityBadge extends StatelessWidget {
  const _VisibilityBadge({required this.visibility});

  final MomentVisibility visibility;

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final label = switch (visibility) {
      MomentVisibility.public => '公开',
      MomentVisibility.friendsOnly => '好友',
      MomentVisibility.private => '私密',
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: palette.softChipBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.softChipBorder, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.visibility_outlined,
            size: 12,
            color: palette.accentIcon,
          ),
          const SizedBox(width: 3),
          Text(
            label,
            style: TextStyle(
              color: palette.accentIcon,
              fontSize: 10.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _CommentsPreview extends StatefulWidget {
  const _CommentsPreview({
    required this.moment,
    required this.viewer,
    required this.onDelete,
  });
  final Moment moment;
  final String viewer;
  final ValueChanged<MomentComment> onDelete;
  @override
  State<_CommentsPreview> createState() => _CommentsPreviewState();
}

class _CommentsPreviewState extends State<_CommentsPreview> {
  int _limit = 3;
  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final comments = widget.moment.comments;
    return Material(
      color: palette.softChipBg,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final comment in comments.take(_limit)) _row(context, comment),
            if (comments.length > 3)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  key: ValueKey('expand-comments-${widget.moment.id}'),
                  style: TextButton.styleFrom(
                    foregroundColor: palette.accentIcon,
                  ),
                  onPressed: () => setState(
                    () => _limit = _limit >= comments.length ? 3 : _limit + 20,
                  ),
                  child: Text(
                    _limit >= comments.length
                        ? '收起评论'
                        : comments.length <= 23
                        ? '查看全部 ${comments.length} 条评论'
                        : '查看更多评论（共 ${comments.length} 条）',
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, MomentComment comment) {
    final canDelete = widget.moment.canDeleteComment(widget.viewer, comment);
    final span = TextSpan(
      style: TextStyle(
        fontSize: 14,
        height: 1.5,
        color: context.appTextPrimary,
      ),
      children: [
        TextSpan(
          text: '${comment.displayName}：',
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: context.isDarkMode
                ? const Color(0xff8ddbb5)
                : const Color(0xff34694f),
          ),
        ),
        TextSpan(text: comment.content),
      ],
    );
    return InkWell(
      key: ValueKey('moment-comment-${comment.id}'),
      borderRadius: BorderRadius.circular(8),
      onLongPress: canDelete ? () => widget.onDelete(comment) : null,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: canDelete ? Text.rich(span) : SelectableText.rich(span),
            ),
          ),
          if (canDelete)
            IconButton(
              key: ValueKey('comment-actions-${comment.id}'),
              tooltip: '评论操作',
              constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
              padding: EdgeInsets.zero,
              icon: Icon(
                Icons.more_horiz_rounded,
                size: 19,
                color: context.appTextSecondary,
              ),
              onPressed: () => widget.onDelete(comment),
            ),
        ],
      ),
    );
  }
}

String _formatMomentTime(DateTime time) {
  final now = DateTime.now();
  final difference = now.difference(time);
  if (difference.inMinutes < 1) return '刚刚';
  if (difference.inHours < 1) return '${difference.inMinutes} 分钟前';
  if (difference.inDays < 1) return '${difference.inHours} 小时前';
  if (time.year == now.year) return DateFormat('MM月dd日 HH:mm').format(time);
  return DateFormat('yyyy年MM月dd日').format(time);
}

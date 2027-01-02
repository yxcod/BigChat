import 'package:flutter_base/core/network/media_capacity.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../../shared/widgets/app_modal.dart';
import '../../../shared/widgets/jade_glass_effects.dart';
import '../../../shared/widgets/jade_glass_scaffold.dart';
import '../../../app/theme/app_colors.dart';
import '../../../core/cache/app_image_cache.dart';
import '../../../shared/widgets/photo_preview.dart';
import '../../../shared/widgets/fullscreen_image_viewer.dart';
import '../../../utils/gloabl.dart';
import '../../../utils/storageUtil.dart';
import '../data/merchant_review_image_uploader.dart';
import '../data/merchant_reviews_repository.dart';
import '../domain/merchant_review.dart';
import '../domain/nearby_merchant.dart';
import 'merchant_category_placeholder.dart';
import 'merchant_review_comments_page.dart';
import 'nearby_merchant_detail_page.dart';

class MerchantReviewsPage extends StatefulWidget {
  const MerchantReviewsPage({
    super.key,
    this.repository,
    this.userId,
    this.pageTitle,
    this.allowRemoval,
    this.merchantImageProviderBuilder,
  });

  final MerchantReviewsRepository? repository;
  final String? userId;
  final String? pageTitle;
  final bool? allowRemoval;
  final ImageProvider Function(MerchantReviewImage image)?
  merchantImageProviderBuilder;

  @override
  State<MerchantReviewsPage> createState() => _MerchantReviewsPageState();
}

class _MerchantReviewsPageState extends State<MerchantReviewsPage> {
  static const _filters = ['全部', '美食', '玩乐', '景点', '咖啡', '购物'];

  late final MerchantReviewsRepository _repository;
  final TextEditingController _searchController = TextEditingController();
  List<MerchantReview> _reviews = const [];
  String _selectedFilter = '全部';
  bool _loading = true;
  bool _searching = false;
  final Set<String> _uploadingMerchantIds = <String>{};
  late final bool _canRemove;
  late final MerchantReviewImageUploader _imageUploader;

  @override
  void initState() {
    super.initState();
    _repository =
        widget.repository ?? MerchantReviewsRepository(ownerId: widget.userId);
    _imageUploader = ServerMerchantReviewImageUploader();
    final currentUserId = StorageUtil.getUserId();
    _canRemove =
        widget.allowRemoval ??
        (widget.userId == null || widget.userId == currentUserId);
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final reviews = await _repository.load();
    if (!mounted) return;
    setState(() {
      _reviews = reviews;
      _loading = false;
    });
  }

  List<MerchantReview> get _visibleReviews {
    final categoryFiltered = _selectedFilter == '全部'
        ? _reviews
        : _reviews
              .where(
                (review) =>
                    _merchantCategory(review.merchant) == _selectedFilter,
              )
              .toList(growable: false);
    final query = _searchController.text.trim().toLowerCase();
    final filtered = query.isEmpty
        ? categoryFiltered
        : categoryFiltered.where((review) {
            final merchant = review.merchant;
            return merchant.name.toLowerCase().contains(query) ||
                merchant.category.toLowerCase().contains(query) ||
                merchant.address.toLowerCase().contains(query);
          });
    return sortMerchantReviews(filtered);
  }

  Future<void> _toggleReaction(
    MerchantReview review,
    MerchantReviewReaction reaction,
  ) async {
    await _repository.setReaction(review.merchant.id, reaction);
    await _load();
  }

  Future<void> _openComments(MerchantReview review) async {
    await Navigator.of(context).push<MerchantReview>(
      MaterialPageRoute(
        builder: (_) =>
            MerchantReviewCommentsPage(review: review, repository: _repository),
      ),
    );
    await _load();
  }

  Future<void> _removeReview(MerchantReview review) async {
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppDialog(
        title: const Text('移除已收录商家'),
        content: Text('确定将“${review.merchant.name}”从点评系统中移除吗？相关点赞、踩和评论也会一并删除。'),
        actions: [
          AppModalAction(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          AppModalAction(
            destructive: true,
            key: const ValueKey('confirm_remove_merchant_review'),
            onPressed: () => Navigator.pop(dialogContext, true),

            child: const Text('移除'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _repository.removeMerchant(review.merchant.id);
      if (!mounted) return;
      setState(() {
        _reviews = _reviews
            .where((item) => item.merchant.id != review.merchant.id)
            .toList(growable: false);
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('已移除该商家')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('移除失败：$error')));
    }
  }

  Future<void> _uploadMerchantImages(MerchantReview review) async {
    if (_uploadingMerchantIds.contains(review.merchant.id)) return;
    final replaceExisting = review.uploadedImages.length >= 4;
    final remaining = replaceExisting ? 4 : 4 - review.uploadedImages.length;
    final picked = await ImagePicker().pickMultiImage(
      imageQuality: 85,
      maxWidth: 2048,
      maxHeight: 2048,
    );
    if (!mounted || picked.isEmpty) return;
    final userId = GlobalUtil().userName?.trim() ?? '';
    if (userId.isEmpty) return;
    setState(() => _uploadingMerchantIds.add(review.merchant.id));
    try {
      final imageNames = replaceExisting
          ? <String>[]
          : review.uploadedImages.map((item) => item.imageName).toList();
      for (final image in picked.take(remaining)) {
        imageNames.add(
          await _imageUploader.upload(authorId: userId, localPath: image.path),
        );
      }
      await _repository.setMerchantImages(review.merchant.id, imageNames);
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('商家图片已更新')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(uploadFailure(error, '图片上传失败：$error'))));
    } finally {
      if (mounted) {
        setState(() => _uploadingMerchantIds.remove(review.merchant.id));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return JadeGlassPageScaffold(
      title: widget.pageTitle ?? '我的点评',
      trailing: Tooltip(
        message: _searching ? '关闭搜索' : '搜索',
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: _searching ? palette.emeraldTileBg : palette.glassCardBg,
            shape: BoxShape.circle,
            border: Border.all(
              color: _searching
                  ? palette.softChipBorder
                  : palette.glassCardBorder,
              width: 1,
            ),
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
              key: const ValueKey('merchant_reviews_search_action'),
              customBorder: const CircleBorder(),
              onTap: () {
                setState(() {
                  if (_searching) _searchController.clear();
                  _searching = !_searching;
                });
              },
              child: Center(
                child: Icon(
                  _searching ? Icons.close_rounded : Icons.search_rounded,
                  size: 19,
                  color: _searching ? palette.accentIcon : palette.textPrimary,
                ),
              ),
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          if (_searching) _buildSearchBar(palette),
          _buildFilters(palette),
          Expanded(child: _buildBody(palette)),
        ],
      ),
    );
  }

  Widget _buildSearchBar(JadeGlassPalette palette) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
      child: Container(
        height: 44,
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
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Row(
          children: [
            Icon(Icons.search_rounded, size: 19, color: palette.accentIcon),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                key: const ValueKey('merchant_reviews_search_field'),
                controller: _searchController,
                autofocus: true,
                textInputAction: TextInputAction.search,
                style: TextStyle(color: palette.textPrimary, fontSize: 14.5),
                decoration: InputDecoration(
                  hintText: '搜索商家名称、分类或地址',
                  hintStyle: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 14,
                  ),
                  isCollapsed: true,
                  border: InputBorder.none,
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            if (_searchController.text.isNotEmpty)
              GestureDetector(
                onTap: () {
                  _searchController.clear();
                  setState(() {});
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
    );
  }

  Widget _buildFilters(JadeGlassPalette palette) {
    final count = _visibleReviews.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
      child: Column(
        children: [
          SizedBox(
            height: 38,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _filters.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final filter = _filters[index];
                final selected = filter == _selectedFilter;
                final grad = jadePrimaryGradientColors(context);
                return DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: selected
                        ? LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: grad,
                          )
                        : null,
                    color: selected ? null : palette.glassCardBg,
                    borderRadius: BorderRadius.circular(19),
                    border: selected
                        ? null
                        : Border.all(color: palette.glassCardBorder, width: 1),
                    boxShadow: [
                      BoxShadow(
                        color: selected
                            ? grad.first.withValues(alpha: 0.28)
                            : palette.glassShadow,
                        blurRadius: selected ? 10 : 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(19),
                    child: InkWell(
                      key: ValueKey('merchant_review_filter_$filter'),
                      borderRadius: BorderRadius.circular(19),
                      onTap: () {
                        if (_selectedFilter != filter) {
                          HapticFeedback.selectionClick();
                          setState(() => _selectedFilter = filter);
                        }
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 15,
                          vertical: 8,
                        ),
                        child: Center(
                          child: Text(
                            filter,
                            style: TextStyle(
                              color: selected
                                  ? Colors.white
                                  : palette.textPrimary,
                              fontSize: 13.5,
                              fontWeight: selected
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Row(
              children: [
                if (!_loading)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: palette.emeraldTileBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '共 $count 家',
                      style: TextStyle(
                        color: palette.accentIcon,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                const Spacer(),
                Icon(
                  Icons.auto_awesome_rounded,
                  size: 13,
                  color: palette.accentIcon,
                ),
                const SizedBox(width: 4),
                Text(
                  '按口碑排序',
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(JadeGlassPalette palette) {
    if (_loading) {
      return const JadeCardListSkeleton(itemCount: 3);
    }
    final reviews = _visibleReviews;
    if (reviews.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: JadeGlassCard(
            radius: 24,
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 30),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                JadeGlassIconBox(
                  icon: Icons.rate_review_outlined,
                  background: palette.emeraldTileBg,
                  color: palette.accentIcon,
                  size: 56,
                  radius: 18,
                  iconSize: 28,
                ),
                const SizedBox(height: 14),
                Text(
                  _selectedFilter == '全部' ? '还没有商家，去附近添加点评吧' : '该分类下还没有商家',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 14,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return RefreshIndicator(
      color: palette.accentIcon,
      onRefresh: _load,
      child: ListView.separated(
        key: const ValueKey('merchant_reviews_list'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          14,
          6,
          14,
          MediaQuery.paddingOf(context).bottom + 28,
        ),
        itemCount: reviews.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final review = reviews[index];
          return JadeStaggeredEntrance(
            index: index,
            child: JadePressScale(
              child: _ReviewMerchantCard(
                review: review,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => NearbyMerchantDetailPage(
                      merchant: review.merchant,
                      uploadedImages: review.uploadedImages,
                      uploadedImageProviderBuilder:
                          widget.merchantImageProviderBuilder,
                    ),
                  ),
                ),
                onLike: () =>
                    _toggleReaction(review, MerchantReviewReaction.like),
                onDislike: () =>
                    _toggleReaction(review, MerchantReviewReaction.dislike),
                onComment: () => _openComments(review),
                onUploadImages: _canRemove
                    ? () => _uploadMerchantImages(review)
                    : null,
                uploadingImages: _uploadingMerchantIds.contains(
                  review.merchant.id,
                ),
                merchantImageProviderBuilder:
                    widget.merchantImageProviderBuilder,
                onRemove: _canRemove ? () => _removeReview(review) : null,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ReviewMerchantCard extends StatelessWidget {
  const _ReviewMerchantCard({
    required this.review,
    required this.onTap,
    required this.onLike,
    required this.onDislike,
    required this.onComment,
    this.onUploadImages,
    this.uploadingImages = false,
    this.merchantImageProviderBuilder,
    this.onRemove,
  });

  final MerchantReview review;
  final VoidCallback onTap;
  final VoidCallback onLike;
  final VoidCallback onDislike;
  final VoidCallback onComment;
  final VoidCallback? onUploadImages;
  final bool uploadingImages;
  final ImageProvider Function(MerchantReviewImage image)?
  merchantImageProviderBuilder;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final merchant = review.merchant;
    final liked = review.reaction == MerchantReviewReaction.like;
    final disliked = review.reaction == MerchantReviewReaction.dislike;
    return JadeGlassCard(
      key: ValueKey('merchant-review-${merchant.id}'),
      radius: 22,
      child: Column(
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 12, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _ReviewMerchantImage(
                      merchant: merchant,
                      borderColor: palette.glassCardBorder,
                    ),
                    const SizedBox(width: 13),
                    Expanded(
                      child: SizedBox(
                        height: 94,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    merchant.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: palette.textPrimary,
                                      fontSize: 16.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                _CategoryBadge(
                                  label: _merchantCategory(merchant),
                                ),
                                if (onRemove == null)
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    color: palette.textSecondary,
                                    size: 20,
                                  )
                                else
                                  AppMenuButton<String>(
                                    key: ValueKey(
                                      'merchant_review_menu_${merchant.id}',
                                    ),
                                    tooltip: '更多操作',
                                    child: SizedBox(
                                      width: 28,
                                      height: 24,
                                      child: Icon(
                                        Icons.more_horiz_rounded,
                                        color: palette.textSecondary,
                                        size: 20,
                                      ),
                                    ),
                                    onSelected: (value) {
                                      if (value == 'upload') {
                                        onUploadImages?.call();
                                      }
                                      if (value == 'remove') onRemove?.call();
                                    },
                                    items: (sheet) => [
                                      if (onUploadImages != null)
                                        ListTile(
                                          enabled: !uploadingImages,
                                          leading: uploadingImages
                                              ? const SizedBox.square(
                                                  dimension: 20,
                                                  child:
                                                      CircularProgressIndicator(
                                                        strokeWidth: 2,
                                                      ),
                                                )
                                              : const Icon(
                                                  Icons
                                                      .add_photo_alternate_outlined,
                                                ),
                                          title: Text(
                                            uploadingImages
                                                ? '正在上传'
                                                : review
                                                          .uploadedImages
                                                          .length >=
                                                      4
                                                ? '更换商家图片'
                                                : '上传商家图片',
                                          ),
                                          onTap: uploadingImages
                                              ? null
                                              : () => Navigator.pop(
                                                  sheet,
                                                  'upload',
                                                ),
                                        ),
                                      ListTile(
                                        leading: const Icon(
                                          Icons.remove_circle_outline,
                                          color: AppColors.danger,
                                        ),
                                        title: const Text(
                                          '移除收录',
                                          style: TextStyle(
                                            color: AppColors.danger,
                                          ),
                                        ),
                                        onTap: () =>
                                            Navigator.pop(sheet, 'remove'),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                            const SizedBox(height: 7),
                            Text(
                              _merchantSubtitle(merchant),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: palette.accentIcon,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const Spacer(),
                            Row(
                              children: [
                                Icon(
                                  Icons.location_on_outlined,
                                  size: 13.5,
                                  color: palette.textSecondary,
                                ),
                                const SizedBox(width: 3),
                                Expanded(
                                  child: Text(
                                    merchant.address.isEmpty
                                        ? '暂无详细地址'
                                        : merchant.address,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: palette.textSecondary,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (review.uploadedImages.isNotEmpty)
            _MerchantUploadedImageCarousel(
              key: ValueKey('merchant_review_gallery_${merchant.id}'),
              images: review.uploadedImages,
              imageProviderBuilder: merchantImageProviderBuilder,
            ),
          Divider(
            height: 1,
            indent: 14,
            endIndent: 14,
            color: palette.divider,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
            child: Row(
              children: [
                Expanded(
                  child: JadeLikeBurstButton(
                    key: ValueKey('merchant_review_like_${merchant.id}'),
                    liked: liked,
                    count: review.likes,
                    prefix: '赞 ',
                    icon: Icons.thumb_up_rounded,
                    outlineIcon: Icons.thumb_up_outlined,
                    activeColor: palette.accentIcon,
                    inactiveColor: AppColors.primary,
                    activeBackground: palette.emeraldTileBg,
                    iconSize: 17,
                    padding: const EdgeInsets.symmetric(
                      vertical: 9,
                      horizontal: 6,
                    ),
                    burstColors: const [
                      Color(0xFF07C160),
                      Color(0xFF34D399),
                      Color(0xFFF59E0B),
                      Color(0xFF2DD4BF),
                    ],
                    onTap: onLike,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: JadeDislikeShakeButton(
                    key: ValueKey('merchant_review_dislike_${merchant.id}'),
                    disliked: disliked,
                    count: review.dislikes,
                    prefix: '踩 ',
                    activeColor: AppColors.danger,
                    activeBackground: palette.dangerTileBg,
                    onTap: onDislike,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _ReviewMetricButton(
                    key: ValueKey('merchant_review_comment_${merchant.id}'),
                    icon: Icons.chat_bubble_outline_rounded,
                    label: '评论 ${review.comments.length}',
                    iconColor: palette.tealIcon,
                    textColor: palette.textSecondary,
                    background: Colors.transparent,
                    active: false,
                    onTap: onComment,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ReviewMerchantImage extends StatelessWidget {
  const _ReviewMerchantImage({
    required this.merchant,
    required this.borderColor,
  });

  final NearbyMerchant merchant;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 94,
      height: 94,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: MerchantImageView(merchant: merchant),
    );
  }
}

class _MerchantUploadedImageCarousel extends StatefulWidget {
  const _MerchantUploadedImageCarousel({
    super.key,
    required this.images,
    this.imageProviderBuilder,
  });

  final List<MerchantReviewImage> images;
  final ImageProvider Function(MerchantReviewImage image)? imageProviderBuilder;

  @override
  State<_MerchantUploadedImageCarousel> createState() =>
      _MerchantUploadedImageCarouselState();
}

class _MerchantUploadedImageCarouselState
    extends State<_MerchantUploadedImageCarousel> {
  late final PageController _pageController;
  Timer? _timer;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(viewportFraction: 0.92);
    _startTimer();
  }

  @override
  void didUpdateWidget(covariant _MerchantUploadedImageCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.images.length != widget.images.length) {
      _page = 0;
      if (_pageController.hasClients) _pageController.jumpToPage(0);
      _startTimer();
    }
  }

  void _startTimer() {
    _timer?.cancel();
    if (widget.images.length < 2) return;
    _timer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!mounted || !_pageController.hasClients) return;
      final next = (_page + 1) % widget.images.length;
      _pageController.animateToPage(
        next,
        duration: const Duration(milliseconds: 360),
        curve: Curves.easeInOut,
      );
    });
  }

  ImageProvider<Object> _provider(MerchantReviewImage image) {
    final builder = widget.imageProviderBuilder;
    if (builder != null) return builder(image);
    return AppImageCache.provider(
      GlobalUtil().getImageURL(image.ownerId, image.imageName),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        children: [
          SizedBox(
            height: 180,
            child: PageView.builder(
              controller: _pageController,
              itemCount: widget.images.length,
              onPageChanged: (value) => setState(() => _page = value),
              itemBuilder: (context, index) {
                final image = widget.images[index];
                final provider = _provider(image);
                final heroTag =
                    'merchant-review-${image.ownerId}-${image.imageName}';
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: GestureDetector(
                    key: ValueKey('merchant_review_gallery_image_$index'),
                    onTap: () => showFullscreenImage(
                      context,
                      imageProvider: provider,
                      heroTag: heroTag,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Hero(
                        tag: heroTag,
                        child: PhotoPreview(
                          image: provider,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Container(
                            color: palette.slateTileBg,
                            alignment: Alignment.center,
                            child: Icon(
                              Icons.broken_image_outlined,
                              color: palette.textSecondary,
                              size: 36,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          if (widget.images.length > 1) ...[
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                widget.images.length,
                (index) => AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: index == _page ? 16 : 6,
                  height: 6,
                  margin: const EdgeInsets.symmetric(horizontal: 2.5),
                  decoration: BoxDecoration(
                    color: index == _page ? AppColors.primary : palette.divider,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CategoryBadge extends StatelessWidget {
  const _CategoryBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return Container(
      margin: const EdgeInsets.only(right: 2),
      padding: const EdgeInsets.symmetric(horizontal: 8.5, vertical: 3.5),
      decoration: BoxDecoration(
        color: palette.emeraldTileBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.softChipBorder, width: 0.8),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: palette.accentIcon,
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _ReviewMetricButton extends StatelessWidget {
  const _ReviewMetricButton({
    super.key,
    required this.icon,
    required this.label,
    required this.iconColor,
    required this.textColor,
    required this.background,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color iconColor;
  final Color textColor;
  final Color background;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 17, color: iconColor),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: textColor,
                    fontSize: 12.5,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w500,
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

String _merchantCategory(NearbyMerchant merchant) {
  final value = '${merchant.category} ${merchant.name}';
  if (value.contains('咖啡')) return '咖啡';
  if (value.contains('景点') ||
      value.contains('公园') ||
      value.contains('旅游') ||
      value.contains('博物馆')) {
    return '景点';
  }
  if (value.contains('娱乐') ||
      value.contains('游乐') ||
      value.contains('电影') ||
      value.contains('KTV') ||
      value.contains('电玩')) {
    return '玩乐';
  }
  if (value.contains('购物') || value.contains('商场') || value.contains('超市')) {
    return '购物';
  }
  return '美食';
}

String _merchantSubtitle(NearbyMerchant merchant) {
  final category = merchant.category.trim().isEmpty
      ? _merchantCategory(merchant)
      : merchant.category.split(RegExp(r'[;,/]')).first.trim();
  final meters = merchant.distanceMeters;
  if (meters == null) return category;
  final distance = meters < 1000
      ? '${meters}m'
      : '${(meters / 1000).toStringAsFixed(1)}km';
  return '$category · $distance';
}

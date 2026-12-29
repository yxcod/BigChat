import 'dart:async';

import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../shared/widgets/jade_glass_effects.dart';
import '../../../shared/widgets/jade_glass_scaffold.dart';
import '../data/merchant_reviews_repository.dart';
import '../data/nearby_merchants_repository.dart';
import '../domain/nearby_merchant.dart';
import 'merchant_category_placeholder.dart';
import 'merchant_reviews_page.dart';
import 'nearby_merchant_detail_page.dart';

typedef NearbyMerchantsLoader =
    Future<NearbyMerchantsResult> Function(String query);

class NearbyMerchantsPage extends StatefulWidget {
  const NearbyMerchantsPage({super.key, this.loader, this.reviewsRepository});

  final NearbyMerchantsLoader? loader;
  final MerchantReviewsRepository? reviewsRepository;

  @override
  State<NearbyMerchantsPage> createState() => _NearbyMerchantsPageState();
}

class _NearbyMerchantsPageState extends State<NearbyMerchantsPage> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  Timer? _debounce;
  NearbyMerchantsResult? _result;
  Object? _error;
  bool _loading = true;
  int _requestSerial = 0;
  late final MerchantReviewsRepository _reviewsRepository;
  Set<String> _reviewedMerchantIds = const {};

  @override
  void initState() {
    super.initState();
    _reviewsRepository =
        widget.reviewsRepository ?? MerchantReviewsRepository();
    _load();
    _loadReviewedMerchantIds();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  Future<void> _load([String? query]) async {
    final serial = ++_requestSerial;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await (widget.loader ?? _defaultLoader)(
        query ?? _searchController.text,
      );
      if (!mounted || serial != _requestSerial) return;
      setState(() {
        _result = result;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || serial != _requestSerial) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<NearbyMerchantsResult> _defaultLoader(String query) {
    return NearbyMerchantsRepository().search(query: query);
  }

  Future<void> _loadReviewedMerchantIds() async {
    final reviews = await _reviewsRepository.load();
    if (!mounted) return;
    setState(() {
      _reviewedMerchantIds = reviews.map((item) => item.merchant.id).toSet();
    });
  }

  Future<void> _openReviews() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MerchantReviewsPage(repository: _reviewsRepository),
      ),
    );
    await _loadReviewedMerchantIds();
  }

  Future<void> _addToReviews(NearbyMerchant merchant) async {
    if (_reviewedMerchantIds.contains(merchant.id)) return;
    await _reviewsRepository.addMerchant(merchant);
    if (!mounted) return;
    setState(() {
      _reviewedMerchantIds = {..._reviewedMerchantIds, merchant.id};
    });
    await _openReviews();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 420), () => _load(value));
    setState(() {});
  }

  void _clearSearch() {
    _debounce?.cancel();
    _searchController.clear();
    _searchFocusNode.unfocus();
    _load('');
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return GestureDetector(
      onTap: _searchFocusNode.unfocus,
      child: JadeGlassPageScaffold(
        title: '附近',
        trailing: Material(
          color: palette.emeraldTileBg,
          shape: StadiumBorder(
            side: BorderSide(color: palette.softChipBorder, width: 0.9),
          ),
          child: InkWell(
            key: const ValueKey('nearby_reviews_entry'),
            customBorder: const StadiumBorder(),
            onTap: _openReviews,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Text(
                '点评',
                style: TextStyle(
                  color: palette.accentIcon,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
        body: Column(
          children: [
            _buildSearchArea(palette),
            Expanded(child: _buildBody(palette)),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchArea(JadeGlassPalette palette) {
    final city = _result?.currentCity;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          JadeGlassCard(
            radius: 21,
            child: SizedBox(
              height: 42,
              child: TextField(
                key: const ValueKey('nearby_merchant_search_field'),
                controller: _searchController,
                focusNode: _searchFocusNode,
                onChanged: _onQueryChanged,
                onSubmitted: _load,
                textInputAction: TextInputAction.search,
                textAlignVertical: TextAlignVertical.center,
                style: TextStyle(color: palette.textPrimary, fontSize: 14),
                decoration: InputDecoration(
                  hintText: '搜索附近商家',
                  hintStyle: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 13.5,
                  ),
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
                  suffixIcon: _searchController.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: '清空',
                          onPressed: _clearSearch,
                          icon: Icon(
                            Icons.cancel_rounded,
                            color: palette.textSecondary,
                            size: 18,
                          ),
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
                    borderSide: const BorderSide(
                      color: Color(0xFF10B981),
                      width: 1.2,
                    ),
                  ),
                  contentPadding: const EdgeInsets.only(right: 14),
                ),
              ),
            ),
          ),
          if (city != null && city.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: palette.softChipBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: palette.softChipBorder, width: 0.8),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.near_me_outlined,
                    color: palette.accentIcon,
                    size: 15.5,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '$city · 5公里内',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: _loading ? null : () => _load(),
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.refresh_rounded,
                            color: palette.accentIcon,
                            size: 14,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            '刷新位置',
                            style: TextStyle(
                              color: palette.accentIcon,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBody(JadeGlassPalette palette) {
    if (_loading && _result == null) {
      return const JadeCardListSkeleton(itemCount: 4);
    }
    if (_error != null && _result == null) {
      return _NearbyErrorState(error: _error!, onRetry: _load);
    }
    final merchants = _result?.merchants ?? const <NearbyMerchant>[];
    if (merchants.isEmpty) {
      return RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(height: MediaQuery.sizeOf(context).height * 0.16),
            Center(
              child: Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: palette.emeraldTileBg,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.storefront_outlined,
                  size: 30,
                  color: palette.accentIcon,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Center(
              child: Text(
                _searchController.text.trim().isEmpty
                    ? '附近暂时没有可展示的商家'
                    : '没有找到相关商家',
                style: TextStyle(color: palette.textSecondary, fontSize: 14),
              ),
            ),
          ],
        ),
      );
    }
    return Stack(
      children: [
        RefreshIndicator(
          color: AppColors.primary,
          onRefresh: _load,
          child: ListView.separated(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              12,
              4,
              12,
              MediaQuery.paddingOf(context).bottom + 24,
            ),
            itemCount: merchants.length,
            separatorBuilder: (_, _) => const SizedBox(height: 9),
            itemBuilder: (context, index) {
              final merchant = merchants[index];
              final alreadyAdded = _reviewedMerchantIds.contains(merchant.id);
              return _MerchantReviewSwipeCell(
                alreadyAdded: alreadyAdded,
                onReview: () => _addToReviews(merchant),
                child: _MerchantCard(
                  merchant: merchant,
                  alreadyAdded: alreadyAdded,
                  palette: palette,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) =>
                          NearbyMerchantDetailPage(merchant: merchant),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        if (_loading)
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(
              minHeight: 2,
              color: AppColors.primary,
            ),
          ),
      ],
    );
  }
}

class _MerchantReviewSwipeCell extends StatefulWidget {
  const _MerchantReviewSwipeCell({
    required this.child,
    required this.alreadyAdded,
    required this.onReview,
  });

  final Widget child;
  final bool alreadyAdded;
  final VoidCallback onReview;

  @override
  State<_MerchantReviewSwipeCell> createState() =>
      _MerchantReviewSwipeCellState();
}

class _MerchantReviewSwipeCellState extends State<_MerchantReviewSwipeCell>
    with SingleTickerProviderStateMixin {
  static const double _actionExtent = 72;
  late final AnimationController _controller;
  late Animation<double> _animation;
  double _offset = 0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
    )..addListener(() => setState(() => _offset = _animation.value));
    _animation = const AlwaysStoppedAnimation(0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _animateTo(double target) {
    _controller.stop();
    _animation = Tween<double>(
      begin: _offset,
      end: target,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
    _controller.forward(from: 0);
  }

  void _onDragUpdate(DragUpdateDetails details) {
    _controller.stop();
    setState(() {
      _offset = (_offset + details.delta.dx).clamp(0.0, _actionExtent);
    });
  }

  void _onDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    final shouldOpen = velocity > 250
        ? true
        : velocity < -250
        ? false
        : _offset >= _actionExtent * 0.42;
    _animateTo(shouldOpen ? _actionExtent : 0);
  }

  void _handleReview() {
    if (widget.alreadyAdded) return;
    _animateTo(0);
    widget.onReview();
  }

  @override
  Widget build(BuildContext context) {
    final open = _offset > 1;
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Stack(
        children: [
          if (open)
            Positioned.fill(
              child: Align(
                alignment: Alignment.centerLeft,
                child: SizedBox(
                  width: _actionExtent,
                  child: Material(
                    color: widget.alreadyAdded
                        ? const Color(0xFFAEB3B8)
                        : AppColors.primary,
                    child: InkWell(
                      key: ValueKey(
                        widget.alreadyAdded
                            ? 'nearby_review_added_action'
                            : 'nearby_review_action',
                      ),
                      onTap: widget.alreadyAdded ? null : _handleReview,
                      child: Center(
                        child: Text(
                          widget.alreadyAdded ? '已点评' : '点评',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          Transform.translate(
            offset: Offset(_offset, 0),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragUpdate: _onDragUpdate,
              onHorizontalDragEnd: _onDragEnd,
              onTap: open ? () => _animateTo(0) : null,
              child: AbsorbPointer(absorbing: open, child: widget.child),
            ),
          ),
        ],
      ),
    );
  }
}

class _MerchantCard extends StatelessWidget {
  const _MerchantCard({
    required this.merchant,
    required this.alreadyAdded,
    required this.palette,
    required this.onTap,
  });

  final NearbyMerchant merchant;
  final bool alreadyAdded;
  final JadeGlassPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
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
        key: ValueKey('nearby-merchant-${merchant.id}'),
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _MerchantImage(merchant: merchant),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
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
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (merchant.distanceMeters != null) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: palette.emeraldTileBg,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                _formatDistance(merchant.distanceMeters!),
                                style: TextStyle(
                                  color: palette.accentIcon,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          Icon(
                            Icons.location_on_outlined,
                            color: palette.textSecondary,
                            size: 14,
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
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 7),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (merchant.rating != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: palette.isDark
                                    ? const Color(0x2EF59E0B)
                                    : const Color(0xFFFFF8EB),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.star_rounded,
                                    color: Color(0xFFFFB547),
                                    size: 13.5,
                                  ),
                                  const SizedBox(width: 2),
                                  Text(
                                    merchant.rating!.toStringAsFixed(1),
                                    style: TextStyle(
                                      color: palette.isDark
                                          ? const Color(0xFFFCD34D)
                                          : const Color(0xFFD97706),
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: palette.slateTileBg,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              merchant.category.isEmpty
                                  ? '附近商家'
                                  : merchant.category,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: palette.textSecondary,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          if (alreadyAdded)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: palette.isDark
                                    ? const Color(0x2EF59E0B)
                                    : const Color(0xFFFFFBEB),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '已点评',
                                style: TextStyle(
                                  color: palette.isDark
                                      ? const Color(0xFFFDE68A)
                                      : const Color(0xFFB45309),
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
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
    );
  }

  String _formatDistance(int meters) {
    if (meters < 1000) return '${meters}m';
    return '${(meters / 1000).toStringAsFixed(1)}km';
  }
}

class _MerchantImage extends StatelessWidget {
  const _MerchantImage({required this.merchant});

  final NearbyMerchant merchant;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        width: 72,
        height: 72,
        child: MerchantImageView(merchant: merchant),
      ),
    );
  }
}

class _NearbyErrorState extends StatelessWidget {
  const _NearbyErrorState({required this.error, required this.onRetry});

  final Object error;
  final Future<void> Function([String? query]) onRetry;

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final raw = error.toString().replaceFirst('Exception: ', '').trim();
    final isLocationError = raw.contains('位置') || raw.contains('定位');
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: JadeGlassCard(
          radius: 22,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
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
                child: Icon(
                  isLocationError
                      ? Icons.location_off_outlined
                      : Icons.store_mall_directory_outlined,
                  size: 28,
                  color: palette.accentIcon,
                ),
              ),
              const SizedBox(height: 13),
              Text(
                raw.isEmpty ? '附近商家加载失败' : raw,
                textAlign: TextAlign.center,
                style: TextStyle(color: palette.textSecondary, fontSize: 13.5),
              ),
              const SizedBox(height: 16),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: palette.accentIcon,
                  side: BorderSide(color: palette.accentIcon),
                  shape: const StadiumBorder(),
                ),
                onPressed: () => onRetry(),
                child: const Text('重新加载'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

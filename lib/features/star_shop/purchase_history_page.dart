import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../shared/widgets/jade_glass_scaffold.dart';
import '../../shared/widgets/star_shell.dart';
import '../chat_effects/data/effect_pack_manager.dart';
import '../chat_effects/domain/chat_effect_sticker.dart';
import '../points/points_api.dart';
import 'shop.dart';
import 'skin.dart';

Future<void> openStarShopHistory(
  BuildContext context, {
  required ShopSnapshot initialShop,
  required PointRequest api,
  required String owner,
  ValueChanged<ShopSnapshot>? onUpdated,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => StarShopHistoryPage(
      initialShop: initialShop,
      api: api,
      owner: owner,
      onUpdated: onUpdated,
    ),
  ),
);

enum _HistoryFilter { all, bundles, singles, effects }

/// Standalone, suite-themed Purchase History page for the Star Shell Mall.
class StarShopHistoryPage extends StatefulWidget {
  const StarShopHistoryPage({
    super.key,
    required this.initialShop,
    required this.api,
    required this.owner,
    this.onUpdated,
  });

  final ShopSnapshot initialShop;
  final PointRequest api;
  final String owner;
  final ValueChanged<ShopSnapshot>? onUpdated;

  @override
  State<StarShopHistoryPage> createState() => _StarShopHistoryPageState();
}

class _StarShopHistoryPageState extends State<StarShopHistoryPage> {
  late ShopSnapshot _shop = widget.initialShop;
  _HistoryFilter _filter = _HistoryFilter.all;
  bool _refreshing = false;

  Future<void> _refresh() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    try {
      final data = await widget.api({'op': 'shop', 'account': widget.owner});
      final next = ShopSnapshot(data);
      Wardrobe.accept(widget.owner, next);
      if (!mounted) return;
      setState(() => _shop = next);
      widget.onUpdated?.call(next);
    } catch (e) {
      if (!mounted) return;
      final message = e is PointsError ? e.message : '刷新购买记录失败，请稍后重试';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  int _intField(PointData row, String key, {int fallback = 0}) {
    final raw = row[key];
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw) ?? fallback;
    return fallback;
  }

  bool _isEffectOrder(PointData order) =>
      order['kind'] == 'effect' || order.containsKey('effectId');

  bool _isBundleOrder(PointData order) =>
      !_isEffectOrder(order) && _intField(order, 'part') == 0;

  List<PointData> get _allOrders {
    final merged = <PointData>[..._shop.orders, ..._shop.effectOrders];
    merged.sort((a, b) => _intField(b, 'at').compareTo(_intField(a, 'at')));
    return merged;
  }

  List<PointData> get _filteredOrders {
    final orders = _allOrders;
    return switch (_filter) {
      _HistoryFilter.all => orders,
      _HistoryFilter.bundles => orders.where(_isBundleOrder).toList(),
      _HistoryFilter.singles =>
        orders.where((o) => !_isEffectOrder(o) && !_isBundleOrder(o)).toList(),
      _HistoryFilter.effects => orders.where(_isEffectOrder).toList(),
    };
  }

  int get _totalSpent => _allOrders.fold<int>(
    0,
    (sum, o) => sum + _intField(o, 'amount'),
  );

  int get _ownedFullSuites =>
      _shop.suites.where((s) => s.unlockedMask == 31).length;

  Future<void> _copyReceiptId(String idText) async {
    await Clipboard.setData(ClipboardData(text: idText));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('已复制流水编号 #$idText'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final skin = ShopSkin.of(context);
    final spec = skin.spec;
    final allOrders = _allOrders;
    final visibleOrders = _filteredOrders;
    final bundleCount = allOrders.where(_isBundleOrder).length;
    final effectCount = allOrders.where(_isEffectOrder).length;
    final singleCount = allOrders.length - bundleCount - effectCount;

    return JadeGlassPageScaffold(
      title: '购买记录',
      trailing: Tooltip(
        message: '刷新记录',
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
              onTap: _refreshing ? null : _refresh,
              child: _refreshing
                  ? Padding(
                      padding: const EdgeInsets.all(9),
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: palette.accentIcon,
                      ),
                    )
                  : Icon(
                      Icons.refresh_rounded,
                      size: 18,
                      color: palette.textPrimary,
                    ),
            ),
          ),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        color: palette.accentIcon,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            _HistorySummaryCard(
              spec: spec,
              palette: palette,
              totalSpent: _totalSpent,
              orderCount: allOrders.length,
              balance: _shop.balance,
              ownedFullSuites: _ownedFullSuites,
            ),
            const SizedBox(height: 14),
            _HistoryFilterBar(
              current: _filter,
              allCount: allOrders.length,
              bundleCount: bundleCount,
              singleCount: singleCount,
              effectCount: effectCount,
              palette: palette,
              spec: spec,
              onChanged: (next) => setState(() => _filter = next),
            ),
            const SizedBox(height: 14),
            if (visibleOrders.isEmpty)
              _EmptyHistoryCard(
                palette: palette,
                spec: spec,
                filtered: _filter != _HistoryFilter.all && allOrders.isNotEmpty,
                onAction: () {
                  if (_filter != _HistoryFilter.all && allOrders.isNotEmpty) {
                    setState(() => _filter = _HistoryFilter.all);
                  } else {
                    Navigator.of(context).maybePop();
                  }
                },
              )
            else
              for (int i = 0; i < visibleOrders.length; i++) ...[
                if (i > 0) const SizedBox(height: 11),
                _PurchaseOrderCard(
                  order: visibleOrders[i],
                  palette: palette,
                  onCopyId: _copyReceiptId,
                ),
              ],
          ],
        ),
      ),
    );
  }
}

class _HistorySummaryCard extends StatelessWidget {
  const _HistorySummaryCard({
    required this.spec,
    required this.palette,
    required this.totalSpent,
    required this.orderCount,
    required this.balance,
    required this.ownedFullSuites,
  });

  final ShopSuiteSpec spec;
  final JadeGlassPalette palette;
  final int totalSpent;
  final int orderCount;
  final int balance;
  final int ownedFullSuites;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(22);
    return Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: spec.balanceGradient,
        ),
        border: Border.all(
          color: spec.highlight.withValues(alpha: 0.42),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: spec.balanceGradient.first.withValues(
              alpha: palette.isDark ? 0.45 : 0.24,
            ),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            right: -24,
            top: -28,
            child: IgnorePointer(
              child: Container(
                width: 130,
                height: 130,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      spec.highlight.withValues(alpha: 0.34),
                      spec.highlight.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Text(
                      '商城累计消费',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.22),
                          width: 0.8,
                        ),
                      ),
                      child: Text(
                        '共 $orderCount 笔订单',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const StarShell(size: 24),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        pointsText(totalSpent),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                          height: 1.1,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Text(
                        '枚星贝',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  height: 1,
                  color: Colors.white.withValues(alpha: 0.16),
                ),
                const SizedBox(height: 11),
                Row(
                  children: [
                    Expanded(
                      child: _SummaryMetric(
                        label: '当前可用星贝',
                        value: '${pointsText(balance)} 枚',
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 24,
                      color: Colors.white.withValues(alpha: 0.18),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _SummaryMetric(
                        label: '已集齐完整套装',
                        value: '$ownedFullSuites 套',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 11.5,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _HistoryFilterBar extends StatelessWidget {
  const _HistoryFilterBar({
    required this.current,
    required this.allCount,
    required this.bundleCount,
    required this.singleCount,
    required this.effectCount,
    required this.palette,
    required this.spec,
    required this.onChanged,
  });

  final _HistoryFilter current;
  final int allCount;
  final int bundleCount;
  final int singleCount;
  final int effectCount;
  final JadeGlassPalette palette;
  final ShopSuiteSpec spec;
  final ValueChanged<_HistoryFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    final tabs = [
      (_HistoryFilter.all, '全部', allCount),
      (_HistoryFilter.bundles, '完整套装', bundleCount),
      (_HistoryFilter.singles, '单件装扮', singleCount),
      (_HistoryFilter.effects, '特效表情', effectCount),
    ];
    final grad = palette.isDark
        ? [
            Color.lerp(spec.accentLight, spec.accentDark, 0.25)!,
            Color.lerp(spec.accentEndLight, spec.accentEndDark, 0.22)!,
          ]
        : [spec.accentLight, spec.accentEndLight];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final (filter, label, count) in tabs) ...[
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(18),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => onChanged(filter),
                  borderRadius: BorderRadius.circular(18),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      gradient: current == filter
                          ? LinearGradient(colors: grad)
                          : null,
                      color: current == filter ? null : palette.glassCardBg,
                      border: Border.all(
                        color: current == filter
                            ? spec.highlight.withValues(alpha: 0.45)
                            : palette.glassCardBorder,
                        width: 1,
                      ),
                    ),
                    child: Text(
                      '$label ($count)',
                      style: TextStyle(
                        color: current == filter
                            ? Colors.white
                            : palette.textSecondary,
                        fontSize: 13,
                        fontWeight: current == filter
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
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

class _PurchaseOrderCard extends StatelessWidget {
  const _PurchaseOrderCard({
    required this.order,
    required this.palette,
    required this.onCopyId,
  });

  final PointData order;
  final JadeGlassPalette palette;
  final ValueChanged<String> onCopyId;

  int _intField(String key, {int fallback = 0}) {
    final raw = order[key];
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw) ?? fallback;
    return fallback;
  }

  @override
  Widget build(BuildContext context) {
    final isEffect =
        order['kind'] == 'effect' || order.containsKey('effectId');
    final effectId = '${order['effectId'] ?? ''}'.trim();
    final bundleGroup = '${order['bundleGroup'] ?? ''}'.trim();
    final effectSticker = ChatEffectSticker.byId(effectId);

    final suite = _intField('suite');
    final part = _intField('part'); // 0 = full suite, 1..5 = slots[part-1]
    final amount = _intField('amount');
    final after = _intField('after');
    final idText = '${order['id'] ?? ''}';
    final rawNote = '${order['note'] ?? ''}'.trim();

    final isBundle = isEffect ? bundleGroup.isNotEmpty : part == 0;
    final slotIndex = part - 1;
    final categoryLabel = isEffect
        ? (bundleGroup.isNotEmpty ? '特效礼盒' : '特效表情')
        : isBundle
        ? '主题套装'
        : (slotIndex >= 0 && slotIndex < slots.length
            ? slots[slotIndex]
            : '装扮单件');
    final suiteLabel = isEffect
        ? (bundleGroup == 'funny'
            ? '恶搞整蛊'
            : bundleGroup == 'epic'
            ? '史诗浪漫'
            : (effectSticker?.badge ?? ''))
        : (suite > 0 ? ShopCatalog.nameOf(suite) : '');
    final title = rawNote.isNotEmpty
        ? rawNote
        : isEffect
        ? (effectSticker?.title ?? '全屏特效表情')
        : suite > 0
        ? (isBundle
            ? '$suiteLabel · 完整套装'
            : '$suiteLabel · ${ShopCatalog.pieceNameOf(suite, slotIndex.clamp(0, 4))}')
        : '星贝商城商品';

    final itemSpec = ShopSkin.suiteSpec(suite);
    final tagColor = isEffect
        ? (effectSticker?.primaryColor ??
            (bundleGroup == 'funny'
                ? const Color(0xFFF97316)
                : const Color(0xFFF59E0B)))
        : suite > 0
        ? itemSpec.accent(palette.isDark)
        : palette.accentIcon;

    return JadeGlassCard(
      radius: 20,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              isEffect
                  ? _EffectOrderThumbnail(
                      sticker: effectSticker,
                      bundleGroup: bundleGroup,
                    )
                  : _OrderItemThumbnail(
                      suite: suite,
                      part: part,
                      isDark: palette.isDark,
                    ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              height: 1.3,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '−${pointsText(amount)}',
                                  style: TextStyle(
                                    color: palette.accentIcon,
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                const StarShell(size: 14),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '余额 ${pointsText(after)}',
                              style: TextStyle(
                                color: palette.textSecondary,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        _MiniTag(
                          label: categoryLabel,
                          color: tagColor,
                          filled: isBundle,
                          isDark: palette.isDark,
                        ),
                        if (!isBundle && suiteLabel.isNotEmpty)
                          _MiniTag(
                            label: suiteLabel,
                            color: palette.textSecondary,
                            filled: false,
                            isDark: palette.isDark,
                          ),
                        _MiniTag(
                          label: '永久拥有',
                          color: palette.accentIcon,
                          filled: false,
                          isDark: palette.isDark,
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    Row(
                      children: [
                        Icon(
                          Icons.schedule_rounded,
                          size: 13,
                          color: palette.textSecondary,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            pointsTime(order['at']),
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
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(height: 0.8, color: palette.divider),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: idText.isEmpty ? null : () => onCopyId(idText),
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            '流水编号 #$idText',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: palette.textSecondary,
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                        if (idText.isNotEmpty) ...[
                          const SizedBox(width: 4),
                          Icon(
                            Icons.copy_rounded,
                            size: 12.5,
                            color: palette.textSecondary,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.verified_rounded,
                    size: 13.5,
                    color: palette.accentIcon,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    '已生效',
                    style: TextStyle(
                      color: palette.accentIcon,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  const _MiniTag({
    required this.label,
    required this.color,
    required this.filled,
    required this.isDark,
  });

  final String label;
  final Color color;
  final bool filled;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: filled ? (isDark ? 0.24 : 0.14) : 0.10),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: color.withValues(alpha: filled ? 0.36 : 0.20),
          width: 0.7,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10.5,
          fontWeight: filled ? FontWeight.w600 : FontWeight.w500,
        ),
      ),
    );
  }
}

/// Visual thumbnail preview of the exact purchased item:
/// - Full suite (part == 0): HD theme wallpaper + "整套" jewel badge
/// - Palette (part == 1): Overlapping dual theme swatch rings
/// - Wallpaper (part == 2): HD wallpaper thumbnail + landscape badge
/// - Bubble (part == 3): Miniature live [StyledBubble] preview
/// - Avatar frame (part == 4): Miniature live [DressedAvatar] preview
/// - Tap effect (part == 5): Glowing suite sparkle emblem
class _EffectOrderThumbnail extends StatelessWidget {
  const _EffectOrderThumbnail({
    required this.sticker,
    required this.bundleGroup,
  });

  final ChatEffectSticker? sticker;
  final String bundleGroup;

  @override
  Widget build(BuildContext context) {
    final c1 = sticker?.primaryColor ??
        (bundleGroup == 'funny'
            ? const Color(0xFFF97316)
            : const Color(0xFFF59E0B));
    final c2 = sticker?.secondaryColor ??
        (bundleGroup == 'funny'
            ? const Color(0xFFEC4899)
            : const Color(0xFF10B981));
    final emoji = sticker?.emoji ?? (bundleGroup == 'funny' ? '🤪' : '✨');
    return Container(
      width: 60,
      height: 60,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [c1, c2],
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: c1.withValues(alpha: 0.28),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Builder(
        builder: (_) {
          final packThumb = sticker != null
              ? EffectPackManager.instance.thumbFile(sticker!.id)
              : null;
          if (packThumb != null) {
            return Padding(
              padding: const EdgeInsets.all(6),
              child: Image.file(
                packThumb,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) =>
                    Text(emoji, style: const TextStyle(fontSize: 28)),
              ),
            );
          }
          if (sticker?.assetPath != null) {
            return Padding(
              padding: const EdgeInsets.all(6),
              child: Image.asset(
                sticker!.assetPath!,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) =>
                    Text(emoji, style: const TextStyle(fontSize: 28)),
              ),
            );
          }
          return Text(emoji, style: const TextStyle(fontSize: 28));
        },
      ),
    );
  }
}

class _OrderItemThumbnail extends StatelessWidget {
  const _OrderItemThumbnail({
    required this.suite,
    required this.part,
    required this.isDark,
  });

  final int suite;
  final int part;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final spec = ShopSkin.suiteSpec(suite);
    final accent = spec.accent(isDark);
    const size = 60.0;

    Widget inner;
    if (suite <= 0) {
      inner = DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              spec.lightBg,
              spec.highlight.withValues(alpha: 0.35),
            ],
          ),
        ),
        child: const Center(child: StarShell(size: 28)),
      );
    } else if (part == 0 || part == 2) {
      inner = Stack(
        fit: StackFit.expand,
        children: [
          Image(
            image: wallImageProvider(suite),
            fit: BoxFit.cover,
            filterQuality: FilterQuality.high,
            alignment: const Alignment(0, -0.55),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.transparent,
                  spec.deep.withValues(alpha: 0.62),
                ],
                stops: const [0.48, 1.0],
              ),
            ),
          ),
          Positioned(
            right: 4,
            bottom: 4,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
              decoration: BoxDecoration(
                color: spec.accentLight.withValues(alpha: 0.90),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                part == 0 ? '整套' : '壁纸',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      );
    } else if (part == 1) {
      // Palette dual-circle swatch
      inner = DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? [spec.darkBg, spec.deep]
                : [spec.lightBg, spec.highlight.withValues(alpha: 0.36)],
          ),
        ),
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: spec.accentLight,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.8),
                  boxShadow: [
                    BoxShadow(
                      color: spec.accentLight.withValues(alpha: 0.35),
                      blurRadius: 6,
                    ),
                  ],
                ),
              ),
              Transform.translate(
                offset: const Offset(-6, 0),
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: spec.highlight,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 1.8),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    } else if (part == 3) {
      // Real mini chat bubble preview
      inner = DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? [spec.darkBg, spec.deep]
                : [spec.lightBg, spec.highlight.withValues(alpha: 0.32)],
          ),
        ),
        child: Center(
          child: FittedBox(
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: StyledBubble(
                style: suite,
                child: const Text('你好'),
              ),
            ),
          ),
        ),
      );
    } else if (part == 4) {
      // Real mini avatar frame preview
      inner = DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? [spec.darkBg, spec.deep]
                : [spec.lightBg, spec.highlight.withValues(alpha: 0.32)],
          ),
        ),
        child: Center(
          child: DressedAvatar(
            style: suite,
            child: const CircleAvatar(
              radius: 17,
              backgroundImage: AssetImage('assets/images/star_shop/girl.webp'),
            ),
          ),
        ),
      );
    } else {
      // Tap effect / future item preview
      inner = DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.center,
            radius: 0.85,
            colors: [
              spec.highlight.withValues(alpha: isDark ? 0.34 : 0.45),
              isDark ? spec.darkBg : spec.lightBg,
            ],
          ),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Icon(
              Icons.auto_awesome_rounded,
              color: accent,
              size: 26,
            ),
            Positioned(
              top: 10,
              right: 11,
              child: Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                  color: spec.highlight,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      key: ValueKey('order_thumb_${suite}_$part'),
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: spec.highlight.withValues(alpha: isDark ? 0.40 : 0.65),
          width: 1.1,
        ),
        boxShadow: [
          BoxShadow(
            color: spec.accentLight.withValues(alpha: isDark ? 0.24 : 0.14),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: inner,
    );
  }
}

class _EmptyHistoryCard extends StatelessWidget {
  const _EmptyHistoryCard({
    required this.palette,
    required this.spec,
    required this.filtered,
    required this.onAction,
  });

  final JadeGlassPalette palette;
  final ShopSuiteSpec spec;
  final bool filtered;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final grad = palette.isDark
        ? [
            Color.lerp(spec.accentLight, spec.accentDark, 0.25)!,
            Color.lerp(spec.accentEndLight, spec.accentEndDark, 0.22)!,
          ]
        : [spec.accentLight, spec.accentEndLight];
    return JadeGlassCard(
      radius: 22,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 34),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  spec.accent(palette.isDark).withValues(alpha: 0.20),
                  spec.highlight.withValues(alpha: 0.30),
                ],
              ),
              border: Border.all(
                color: palette.softChipBorder,
                width: 1,
              ),
            ),
            alignment: Alignment.center,
            child: const StarShell(size: 30),
          ),
          const SizedBox(height: 14),
          Text(
            filtered ? '该分类下暂无购买记录' : '暂无购买记录',
            style: TextStyle(
              color: palette.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            filtered
                ? '切换「全部」可查看你的所有商城订单'
                : '在星贝商城解锁心仪主题或单件装扮后，订单与物品缩略图将自动收录于此',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: palette.textSecondary,
              fontSize: 13,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 18),
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: LinearGradient(colors: grad),
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                onTap: onAction,
                borderRadius: BorderRadius.circular(18),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 10,
                  ),
                  child: Text(
                    filtered ? '查看全部记录' : '去逛逛商城',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

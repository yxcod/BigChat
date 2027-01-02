import '../../shared/widgets/star_shell.dart';
import 'package:flutter/material.dart';
import '../../app/theme/app_colors.dart';
import '../../shared/widgets/app_modal.dart';
import '../../shared/widgets/jade_glass_scaffold.dart';
import '../star_shop/skin.dart';
import 'balance_card.dart';
import 'point_gift.dart';
import 'points_api.dart';

String _walletTitle(PointData e) =>
    e['kind'] == 'tip' ? (e['delta'] > 0 ? '收到广场打赏' : '送出广场打赏') : entryTitle(e);
String _walletState(PointData e) =>
    e['kind'] == 'tip' && e['delta'] < 0 ? '已送达' : entryState(e);

class PointsTile extends StatelessWidget {
  const PointsTile({super.key});
  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final skin = ShopSkin.of(context);
    final spec = skin.spec;
    final isDark = palette.isDark;
    final radius = BorderRadius.circular(18);
    return Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: const [0, 0.58, 1],
          colors: skin.suite != 0
              ? [
                  spec.accent(isDark).withValues(alpha: isDark ? 0.24 : 0.14),
                  palette.glassCardBg,
                  spec.highlight.withValues(alpha: isDark ? 0.14 : 0.24),
                ]
              : isDark
              ? const [Color(0x3310B981), Color(0xD1182520), Color(0x1FF59E0B)]
              : const [Color(0xEBECFDF5), Color(0xEBFFFFFF), Color(0x85FEF9C3)],
        ),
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
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 5,
          ),
          leading: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: palette.emeraldTileBg,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: palette.softChipBorder, width: 0.8),
            ),
            alignment: Alignment.center,
            child: const StarShell(size: 31),
          ),
          horizontalTitleGap: 12,
          minLeadingWidth: 40,
          title: Text(
            '我的星贝',
            style: TextStyle(
              color: palette.textPrimary,
              fontSize: 15.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          trailing: Icon(
            Icons.chevron_right_rounded,
            color: palette.textSecondary,
            size: 21,
          ),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const PointsPage()),
          ),
        ),
      ),
    );
  }
}

class PointsPage extends StatefulWidget {
  const PointsPage({
    super.key,
    this.api = requestPoints,
    this.full = false,
    this.initialFilter = '',
    this.masked = false,
  });
  final PointRequest api;
  final bool full, masked;
  final String initialFilter;
  @override
  State<PointsPage> createState() => _PointsPageState();
}

class _PointsPageState extends State<PointsPage> {
  late String filter = widget.initialFilter;
  late bool hidden = widget.masked;
  bool get pending => filter == 'pending';
  bool loading = true, more = false;
  int generation = 0;
  int? balance, waiting;
  String? error;
  final entries = <PointData>[];
  @override
  void initState() {
    super.initState();
    fetch();
  }

  Future<void> fetch({bool append = false}) async {
    final serial = ++generation;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final reply = await widget.api({
        'op': 'list',
        'filter': filter,
        if (append) 'before': entries.last['id'],
      });
      if (!mounted || serial != generation) return;
      setState(() {
        if (!append) {
          entries.clear();
          balance = reply['balance'];
          waiting = reply['pending'];
        }
        entries.addAll(
          (reply['rows'] as List).map((row) => PointData.from(row)),
        );
        more = reply['more'] == true;
        loading = false;
      });
    } catch (e) {
      if (mounted && serial == generation) {
        setState(() {
          loading = false;
          error = e is PointsError ? e.message : '暂时无法读取星贝，请稍后重试';
        });
      }
    }
  }

  Future<void> open(String which) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PointsPage(
          api: widget.api,
          full: true,
          initialFilter: which,
          masked: hidden,
        ),
      ),
    );
    if (mounted) await fetch();
  }

  Future<void> detail(PointData entry) async {
    if (hidden) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('请先点击眼睛图标显示星贝')));
      return;
    }
    if (pending) {
      await showPointGift(context, entry['gift'], api: widget.api);
      if (mounted) await fetch();
      return;
    }
    await showAppSheet<void>(
      context: context,
      builder: (ctx) {
        final p = JadeGlassPalette.of(ctx);
        final positive = (entry['delta'] as num) > 0;
        final deltaColor = positive ? p.accentIcon : p.textPrimary;
        final rows = <(String, String)>[
          ('状态', _walletState(entry)),
          ('变动后余额', pointsText(entry['after'])),
          ('发生时间', pointsTime(entry['at'])),
          if ((entry['groupName'] ?? '') != '') ('群聊', '${entry['groupName']}'),
          if ((entry['gift'] ?? '') != '') ('赠礼编号', '${entry['gift']}'),
          ('流水编号', '${entry['id']}'),
          if (entry['note'] != '') ('备注', '${entry['note']}'),
        ];
        return AppSheet(
          title: Text(_walletTitle(entry)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: p.softChipBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: p.softChipBorder, width: 0.9),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '星贝变动',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      '${positive ? '+' : ''}${pointsText(entry['delta'])} 枚星贝',
                      style: TextStyle(
                        fontSize: 22,
                        color: deltaColor,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              for (int i = 0; i < rows.length; i++) ...[
                if (i > 0) Divider(height: 1, color: p.divider),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        rows[i].$1,
                        style: TextStyle(color: p.textSecondary, fontSize: 13),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          rows[i].$2,
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          actions: [
            if ((entry['gift'] ?? '') != '')
              AppModalAction(
                onPressed: () =>
                    showPointGift(ctx, entry['gift'], api: widget.api),
                child: const Text('领取详情'),
              ),
            AppModalAction(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('完成'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final green = palette.accentIcon;
    final rows = widget.full ? entries.length : entries.take(6).length;
    return JadeGlassPageScaffold(
      title: pending
          ? '待领取'
          : widget.full
          ? '全部明细'
          : '我的星贝',
      trailing: widget.full
          ? Tooltip(
              message: hidden ? '显示明细数量' : '隐藏明细数量',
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
                    onTap: () => setState(() => hidden = !hidden),
                    child: Icon(
                      hidden
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 19,
                      color: palette.textPrimary,
                    ),
                  ),
                ),
              ),
            )
          : null,
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          color: AppColors.primary,
          onRefresh: fetch,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              if (!widget.full)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
                  sliver: SliverToBoxAdapter(
                    child: BalanceCard(
                      balance: balance,
                      pending: waiting,
                      hidden: hidden,
                      toggle: () => setState(() => hidden = !hidden),
                      details: () => open(filter),
                      inbox: () => open('pending'),
                    ),
                  ),
                ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
                sliver: DecoratedSliver(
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
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  sliver: SliverMainAxisGroup(
                    slivers: [
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 12, 6),
                          child: pending
                              ? Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  child: Text(
                                    '这里只统计收到的私聊赠礼。请在群聊中领取星贝福袋。',
                                    style: TextStyle(
                                      color: palette.textSecondary,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                )
                              : Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      widget.full ? '星贝记录' : '近期明细',
                                      style: TextStyle(
                                        color: palette.textPrimary,
                                        fontSize: 17.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Wrap(
                                      spacing: 4,
                                      children: [
                                        for (final option in {
                                          '': '全部',
                                          'in': '获得',
                                          'out': '消耗',
                                        }.entries)
                                          TextButton(
                                            style: TextButton.styleFrom(
                                              backgroundColor:
                                                  filter == option.key
                                                  ? palette.emeraldTileBg
                                                  : Colors.transparent,
                                              foregroundColor:
                                                  filter == option.key
                                                  ? green
                                                  : palette.textSecondary,
                                              minimumSize: const Size(44, 36),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 10,
                                                  ),
                                              shape: const StadiumBorder(),
                                            ),
                                            onPressed: () {
                                              if (filter == option.key) return;
                                              setState(() {
                                                filter = option.key;
                                                entries.clear();
                                                more = false;
                                              });
                                              fetch();
                                            },
                                            child: Text(
                                              option.value,
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: filter == option.key
                                                    ? FontWeight.w700
                                                    : FontWeight.w500,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                        ),
                      ),
                      SliverList.builder(
                        itemCount: rows,
                        itemBuilder: (ctx, i) {
                          final e = entries[i];
                          final official =
                              e['kind'] == 'grant' || e['kind'] == 'deduct';
                          final bag =
                              e['mode'] == 'equal' || e['mode'] == 'random';
                          final tint = official
                              ? const Color(0xffb77510)
                              : bag
                              ? const Color(0xffd4512a)
                              : green;
                          final value = e['delta'] as int;
                          final amount = hidden
                              ? '••••'
                              : '${value > 0 && !pending ? '+' : ''}${pointsText(value)}';
                          return Column(
                            children: [
                              if (i > 0)
                                Divider(
                                  indent: 16,
                                  endIndent: 16,
                                  height: 1,
                                  color: palette.divider,
                                ),
                              Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  onTap: () => detail(e),
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      14,
                                      14,
                                      10,
                                      14,
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 38,
                                          height: 38,
                                          decoration: BoxDecoration(
                                            color: tint.withValues(alpha: .13),
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                          ),
                                          child: Icon(
                                            e['kind'] == 'tip'
                                                ? Icons.redeem_rounded
                                                : e['kind'] == 'shop'
                                                ? Icons.shopping_bag_outlined
                                                : official
                                                ? Icons.verified_outlined
                                                : bag
                                                ? Icons.card_giftcard_rounded
                                                : Icons.near_me_outlined,
                                            size: 19,
                                            color: tint,
                                          ),
                                        ),
                                        const SizedBox(width: 11),
                                        Expanded(
                                          flex: 5,
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                _walletTitle(e),
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: palette.textPrimary,
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                '${entryTime(e['at'])} · ${_walletState(e)}',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  height: 1.4,
                                                  color: palette.textSecondary,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Flexible(
                                          flex: 3,
                                          child: Align(
                                            alignment: Alignment.centerRight,
                                            child: FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Text(
                                                amount,
                                                style: TextStyle(
                                                  fontSize: 18,
                                                  fontWeight: FontWeight.w700,
                                                  color: value > 0 && !pending
                                                      ? green
                                                      : palette.textPrimary,
                                                ),
                                              ),
                                            ),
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
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Center(
                            child: loading
                                ? const Padding(
                                    padding: EdgeInsets.all(18),
                                    child: CircularProgressIndicator(
                                      color: AppColors.primary,
                                    ),
                                  )
                                : error != null
                                ? TextButton(
                                    onPressed: fetch,
                                    style: TextButton.styleFrom(
                                      foregroundColor: palette.accentIcon,
                                    ),
                                    child: Text('$error · 重试'),
                                  )
                                : rows == 0
                                ? Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 36,
                                    ),
                                    child: Text(
                                      pending ? '没有待领取的赠礼' : '暂无星贝记录',
                                      style: TextStyle(
                                        color: palette.textSecondary,
                                      ),
                                    ),
                                  )
                                : widget.full && more
                                ? TextButton(
                                    onPressed: () => fetch(append: true),
                                    style: TextButton.styleFrom(
                                      foregroundColor: palette.accentIcon,
                                    ),
                                    child: const Text('加载更多'),
                                  )
                                : !widget.full && entries.length > 6
                                ? TextButton(
                                    onPressed: () => open(filter),
                                    style: TextButton.styleFrom(
                                      foregroundColor: palette.accentIcon,
                                    ),
                                    child: const Text('查看更多明细'),
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ),
                      ),
                    ],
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

import '../../shared/widgets/star_shell.dart';
import 'package:flutter/material.dart';
import '../../app/theme/app_theme_context.dart';
import '../../shared/widgets/app_back_button.dart';
import '../../shared/widgets/app_modal.dart';
import 'balance_card.dart';
import 'point_gift.dart';
import 'points_api.dart';

class PointsTile extends StatelessWidget {
  const PointsTile({super.key});
  @override
  Widget build(BuildContext context) => Material(
    color: context.appSurface,
    borderRadius: BorderRadius.circular(18),
    clipBehavior: Clip.antiAlias,
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: const Color(0xffdef6ed),
          borderRadius: BorderRadius.circular(11),
        ),
        alignment: Alignment.center,
        child: const StarShell(size: 32),
      ),
      horizontalTitleGap: 11,
      minLeadingWidth: 38,
      title: const Text(
        '我的星贝',
        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
      trailing: Icon(
        Icons.chevron_right_rounded,
        color: context.appTextSecondary,
      ),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const PointsPage()),
      ),
    ),
  );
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
      builder: (ctx) => AppSheet(
        title: Text(entryTitle(entry)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${entry['delta'] > 0 ? '+' : ''}${pointsText(entry['delta'])} 枚星贝',
              style: TextStyle(
                fontSize: 28,
                color: context.appTextPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            Text(entryState(entry)),
            Text('变动后余额  ${pointsText(entry['after'])}'),
            Text('发生时间  ${pointsTime(entry['at'])}'),
            if ((entry['groupName'] ?? '') != '')
              Text("群聊  ${entry['groupName']}"),
            if ((entry['gift'] ?? '') != '') Text("赠礼编号  ${entry['gift']}"),
            Text('流水编号  ${entry['id']}'),
            if (entry['note'] != '') Text('备注  ${entry['note']}'),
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
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final green = context.isDarkMode
        ? const Color(0xff65d6ad)
        : const Color(0xff00815d);
    final rows = widget.full ? entries.length : entries.take(6).length;
    return Scaffold(
      backgroundColor: context.isDarkMode
          ? context.appPageBackground
          : const Color(0xfff2f6f5),
      appBar: AppBar(
        centerTitle: true,
        leading: AppBackButton(color: context.appTextPrimary),
        title: Text(
          pending
              ? '待领取'
              : widget.full
              ? '全部明细'
              : '我的星贝',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        actions: [
          if (widget.full)
            IconButton(
              onPressed: () => setState(() => hidden = !hidden),
              tooltip: hidden ? '显示明细数量' : '隐藏明细数量',
              icon: Icon(
                hidden
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: fetch,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              if (!widget.full)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(15, 14, 15, 0),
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
                padding: const EdgeInsets.fromLTRB(15, 14, 15, 24),
                sliver: DecoratedSliver(
                  decoration: BoxDecoration(
                    color: context.appSurface,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  sliver: SliverMainAxisGroup(
                    slivers: [
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 11, 12, 4),
                          child: pending
                              ? const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 10),
                                  child: Text('这里只统计收到的私聊赠礼。请在群聊中领取星贝福袋。'),
                                )
                              : Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      widget.full ? '星贝记录' : '近期明细',
                                      style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Wrap(
                                      children: [
                                        for (final option in {
                                          '': '全部',
                                          'in': '获得',
                                          'out': '消耗',
                                        }.entries)
                                          TextButton(
                                            style: TextButton.styleFrom(
                                              foregroundColor:
                                                  filter == option.key
                                                  ? green
                                                  : context.appTextSecondary,
                                              minimumSize: const Size(44, 44),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 7,
                                                  ),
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
                                                fontWeight: filter == option.key
                                                    ? FontWeight.w700
                                                    : FontWeight.normal,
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
                                  color: context.appTextSecondary.withValues(
                                    alpha: .15,
                                  ),
                                ),
                              InkWell(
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
                                      CircleAvatar(
                                        radius: 18,
                                        backgroundColor: tint.withValues(
                                          alpha: .11,
                                        ),
                                        child: Icon(
                                          official
                                              ? Icons.verified_outlined
                                              : bag
                                              ? Icons.card_giftcard_rounded
                                              : Icons.near_me_outlined,
                                          size: 19,
                                          color: tint,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        flex: 5,
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              entryTitle(e),
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              '${entryTime(e['at'])} · ${entryState(e)}',
                                              style: TextStyle(
                                                fontSize: 12,
                                                height: 1.4,
                                                color: context.appTextSecondary,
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
                                                fontWeight: FontWeight.w600,
                                                color: value > 0 && !pending
                                                    ? green
                                                    : context.appTextPrimary,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      Icon(
                                        Icons.chevron_right_rounded,
                                        size: 18,
                                        color: context.appTextSecondary,
                                      ),
                                    ],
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
                                    child: CircularProgressIndicator(),
                                  )
                                : error != null
                                ? TextButton(
                                    onPressed: fetch,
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
                                        color: context.appTextSecondary,
                                      ),
                                    ),
                                  )
                                : widget.full && more
                                ? TextButton(
                                    onPressed: () => fetch(append: true),
                                    child: const Text('加载更多'),
                                  )
                                : !widget.full && entries.length > 6
                                ? TextButton(
                                    onPressed: () => open(filter),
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

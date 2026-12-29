import '../../shared/widgets/star_shell.dart';
import 'point_message.dart';
import 'package:flutter/material.dart';
import '../../model/messageModel.dart';
import '../../shared/widgets/app_modal.dart';
import '../star_shop/skin.dart';
import 'points_api.dart';

export 'point_composer.dart' show composePoints;

class PointMessageCard extends StatelessWidget {
  const PointMessageCard._(this.id, this.message, this.group, this.caption);
  final String caption;
  final String id;
  final Message message;
  final bool group;
  static PointMessageCard? parse(Message m, {required bool group}) {
    if (m.isPrivacy || m.messageType != MessageType.text) return null;
    final match = pointCardPattern.firstMatch(m.content);
    if (match == null || (match[1] == '福袋') != group) return null;
    final value = int.tryParse(match[3] ?? '');
    final caption = value == null
        ? ''
        : group
        ? "${match[4] == 'equal' ? '等额' : '拼手气'} · $value 份"
        : '${pointsText(value)} 枚星贝';
    return PointMessageCard._(match[2]!, m, group, caption);
  }

  @override
  Widget build(BuildContext context) {
    final skin = ShopSkin.of(context);
    final suite = skin.suite;
    final spec = skin.spec;
    final gradientColors = suite != 0
        ? (group
              ? [spec.balanceGradient.last, spec.balanceGradient[1], spec.balanceGradient.first]
              : spec.balanceGradient)
        : (group
              ? const [Color(0xFF086880), Color(0xFF0EA5B7)]
              : const [Color(0xFF076B56), Color(0xFF10B981)]);
    final radius = BorderRadius.circular(18);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: 220,
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * .62,
          ),
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: gradientColors,
            ),
            border: Border.all(
              color: spec.highlight.withValues(alpha: suite != 0 ? 0.55 : 0.35),
              width: 1.1,
            ),
            boxShadow: [
              BoxShadow(
                color: gradientColors.first.withValues(alpha: 0.30),
                blurRadius: 14,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => showPointGift(context, id, message: message),
              child: Stack(
                children: [
                  if (suite != 0)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            image: DecorationImage(
                              image: wallImageProvider(suite),
                              fit: BoxFit.cover,
                              filterQuality: FilterQuality.medium,
                              opacity: 0.24,
                            ),
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    right: -20,
                    top: -20,
                    child: IgnorePointer(
                      child: Container(
                        width: 78,
                        height: 78,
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
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white.withValues(alpha: 0.18),
                            border: Border.all(
                              color: spec.highlight.withValues(alpha: 0.50),
                              width: 1,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: const StarShell(size: 30),
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                caption.isEmpty
                                    ? (group ? '星贝福袋' : '星贝赠礼')
                                    : caption,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                message.isMe
                                    ? '查看领取情况'
                                    : group
                                    ? '星贝福袋 · 查看详情'
                                    : '星贝赠礼 · 查看详情',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.88),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          size: 19,
                          color: Colors.white70,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (suite > 0)
          Positioned(
            right: -5,
            top: -7,
            child: IgnorePointer(child: Charm(suite, size: 17)),
          ),
      ],
    );
  }
}

Future<void> showPointGift(
  BuildContext context,
  String id, {
  Message? message,
  PointRequest api = requestPoints,
}) => showAppSheet<void>(
  context: context,
  builder: (_) => _GiftDetail(id, message, api),
);

class _GiftDetail extends StatefulWidget {
  const _GiftDetail(this.id, this.message, this.api);
  final String id;
  final Message? message;
  final PointRequest api;
  @override
  State<_GiftDetail> createState() => _GiftDetailState();
}

class _GiftDetailState extends State<_GiftDetail> {
  PointData? gift;
  bool loading = true;
  String? error;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load([String op = 'detail']) async {
    if (op == 'return') {
      final confirm = await showAppDialog<bool>(
        context: context,
        builder: (ctx) => AppDialog(
          title: const Text('退回这份赠礼？'),
          content: const Text('星贝会立即退回给赠送人。'),
          actions: [
            AppModalAction(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('取消'),
            ),
            AppModalAction(
              destructive: true,
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('确认退回'),
            ),
          ],
        ),
      );
      if (confirm != true || !mounted) return;
    }
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final g = await widget.api({'op': op, 'gift': widget.id});
      final m = widget.message;
      if (m != null &&
          (m.msgId != g['messageId'] ||
              (m.senderId?.isNotEmpty == true && g['sender'] != m.senderId) ||
              (g['mode'] == 'direct') !=
                  (pointCardPattern.firstMatch(m.content)?[1] == '赠礼') ||
              (g['mode'] != 'direct' &&
                  m.conversationId != g['group'].toString()))) {
        throw const PointsError('卡片与原始消息不匹配');
      }
      if (mounted) {
        setState(() {
          gift = g;
          loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          loading = false;
          gift = null;
          error = e is PointsError ? e.message : '暂时无法确认结果，请重新查询';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = gift;
    final direct = g?['mode'] == 'direct';
    final can = g?['canClaim'] == true;
    final mine = g?['mine'] as int? ?? 0;
    final receipts = g?['receipts'] as List? ?? const [];
    final skin = ShopSkin.of(context);
    final suite = skin.suite;
    final spec = skin.spec;
    return AppSheet(
      title: Text(
        g == null
            ? '星贝详情'
            : direct
            ? '星贝赠礼'
            : '星贝福袋',
      ),
      content: loading
          ? Center(child: CircularProgressIndicator(color: spec.accent(Theme.of(context).brightness == Brightness.dark)))
          : g == null
          ? Text(error!)
          : Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: spec.balanceGradient,
                ),
                border: Border.all(
                  color: spec.highlight.withValues(alpha: 0.45),
                  width: 1,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                children: [
                  if (suite != 0)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            image: DecorationImage(
                              image: wallImageProvider(suite),
                              fit: BoxFit.cover,
                              opacity: 0.30,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (suite != 0)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: ShopSuiteAmbientLayer(
                          suite: suite,
                          intensity: 0.75,
                        ),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '来自 ${g['sender']}  ·  ${direct
                                    ? '好友赠礼'
                                    : g['mode'] == 'equal'
                                    ? '等额福袋'
                                    : '拼手气福袋'}',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.86),
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            if (suite > 0) Charm(suite, size: 16),
                          ],
                        ),
                        if (g['note'] != '')
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              g['note'],
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        const SizedBox(height: 14),
                        Center(child: StarShell(size: 60, animate: mine > 0)),
                        const SizedBox(height: 8),
                        Text(
                          mine > 0
                              ? '已领取 ${pointsText(mine)} 枚星贝'
                              : '共 ${pointsText(g['total'])} 枚星贝',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 23,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          switch (g['state']) {
                            'done' =>
                              direct ? (mine > 0 ? '已到账' : '对方已领取') : '已领完',
                            'returned' => '已退回',
                            'expired' => '已到期，未领取星贝已退回',
                            _ =>
                              '${direct ? '待领取' : '剩余 ${g['available']} / ${g['shares']} 份'} · ${pointsTime(g['expires'])} 到期',
                          },
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.82),
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
      list: receipts.isEmpty
          ? null
          : SliverList.builder(
              itemCount: receipts.length,
              itemBuilder: (ctx, i) {
                final r = receipts[i];
                final label = r['refund'] == true
                    ? '退回余额'
                    : r['name'] == ''
                    ? (direct ? '好友' : '群成员')
                    : r['name'];
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(pointsTime(r['at'])),
                  trailing: Text('${pointsText(r['amount'])} 枚星贝'),
                );
              },
            ),
      actions: loading
          ? []
          : g == null
          ? [AppModalAction(onPressed: () => load(), child: const Text('重新查询'))]
          : can
          ? [
              if (direct)
                AppModalAction(
                  onPressed: () => load('return'),
                  child: const Text('退回'),
                ),
              AppModalAction(
                onPressed: () => load('claim'),
                child: const Text('领取星贝'),
              ),
            ]
          : [
              AppModalAction(
                onPressed: () => Navigator.pop(context),
                child: const Text('完成'),
              ),
            ],
    );
  }
}

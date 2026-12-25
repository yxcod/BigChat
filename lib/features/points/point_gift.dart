import '../../shared/widgets/star_shell.dart';
import 'point_message.dart';
import 'package:flutter/material.dart';
import '../../app/theme/app_theme_context.dart';
import '../../model/messageModel.dart';
import '../../shared/widgets/app_modal.dart';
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
    final color = group ? const Color(0xff086880) : const Color(0xff097660);
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showPointGift(context, id, message: message),
        child: Container(
          width: 216,
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * .61,
          ),
          padding: const EdgeInsets.all(15),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: Colors.white.withValues(alpha: .16),
                child: const StarShell(size: 32),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      caption.isEmpty ? (group ? '星贝福袋' : '星贝赠礼') : caption,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      message.isMe
                          ? '查看领取情况'
                          : group
                          ? '星贝福袋 · 查看详情'
                          : '星贝赠礼 · 查看详情',
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, size: 18, color: Colors.white70),
            ],
          ),
        ),
      ),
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
    return AppSheet(
      title: Text(
        g == null
            ? '星贝详情'
            : direct
            ? '星贝赠礼'
            : '星贝福袋',
      ),
      content: loading
          ? const Center(child: CircularProgressIndicator())
          : g == null
          ? Text(error!)
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '来自 ${g['sender']}  ·  ${direct
                      ? '好友赠礼'
                      : g['mode'] == 'equal'
                      ? '等额福袋'
                      : '拼手气福袋'}',
                ),
                if (g['note'] != '')
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(g['note']),
                  ),
                const SizedBox(height: 16),
                Center(child: StarShell(size: 60, animate: mine > 0)),
                const SizedBox(height: 8),
                Text(
                  mine > 0
                      ? '已领取 ${pointsText(mine)} 枚星贝'
                      : '共 ${pointsText(g['total'])} 枚星贝',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: context.appTextPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(switch (g['state']) {
                  'done' => direct ? (mine > 0 ? '已到账' : '对方已领取') : '已领完',
                  'returned' => '已退回',
                  'expired' => '已到期，未领取星贝已退回',
                  _ =>
                    '${direct ? '待领取' : '剩余 ${g['available']} / ${g['shares']} 份'} · ${pointsTime(g['expires'])} 到期',
                }),
              ],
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

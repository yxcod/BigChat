import "package:flutter_base/features/plans/plans.dart";
import '../../shared/widgets/star_shell.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../chat/domain/chat_time_formatter.dart';
import '../../shared/widgets/jade_glass_effects.dart';
import '../../shared/widgets/jade_glass_scaffold.dart';
import '../points/point_gift.dart';
import '../points/points_page.dart';
import 'system_inbox.dart';

class NoticeAvatar extends StatelessWidget {
  const NoticeAvatar({super.key});
  @override
  Widget build(BuildContext context) {
    final grad = jadePrimaryGradientColors(context);
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(15),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: grad,
        ),
        boxShadow: [
          BoxShadow(
            color: grad.first.withValues(alpha: 0.28),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: const Icon(
        Icons.notifications_rounded,
        color: Colors.white,
        size: 30,
      ),
    );
  }
}

class SystemNoticePage extends StatefulWidget {
  const SystemNoticePage(this.inbox, {super.key});
  final SystemInbox inbox;
  @override
  State<SystemNoticePage> createState() => _SystemNoticePageState();
}

class _SystemNoticePageState extends State<SystemNoticePage> {
  final scroll = ScrollController();
  SystemInbox get inbox => widget.inbox;
  bool get atLatest => scroll.hasClients && scroll.offset < 48;
  @override
  void initState() {
    super.initState();
    inbox.opened = true;
    scroll.addListener(_scrolled);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(inbox.refresh());
    });
  }

  void _scrolled() {
    if (!mounted) return;
    if (atLatest && inbox.unread > 0 && !inbox.readFailed) _readVisible();
  }

  void _readVisible() {
    if (mounted &&
        atLatest &&
        !inbox.loading &&
        !inbox.failed &&
        !inbox.readFailed &&
        ModalRoute.of(context)?.isCurrent == true &&
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      unawaited(inbox.markRead());
    }
  }

  @override
  void dispose() {
    inbox.closeConversation();
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final current = ModalRoute.isCurrentOf(context) ?? true;
    return JadeGlassPageScaffold(
      title: '系统通知',
      trailing: Tooltip(
        message: '刷新通知',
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
              onTap: inbox.refresh,
              child: Icon(
                Icons.refresh_rounded,
                size: 19,
                color: palette.textPrimary,
              ),
            ),
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: ListenableBuilder(
          listenable: inbox,
          builder: (context, child) {
            final rows = inbox.rows;
            if (current && inbox.unread > 0) {
              WidgetsBinding.instance.addPostFrameCallback(
                (_) => _readVisible(),
              );
            }
            return Column(
              children: [
                if (inbox.loading)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: ClipRRect(
                      borderRadius: const BorderRadius.all(Radius.circular(2)),
                      child: LinearProgressIndicator(
                        minHeight: 2.5,
                        color: palette.accentIcon,
                      ),
                    ),
                  ),
                if (inbox.failed || inbox.readFailed)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 6, 14, 2),
                    child: JadeGlassCard(
                      radius: 14,
                      child: TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: palette.dangerFg,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                        ),
                        icon: const Icon(Icons.sync_problem_rounded, size: 18),
                        onPressed: () {
                          if (inbox.failed) {
                            unawaited(inbox.refresh());
                          } else {
                            unawaited(inbox.markRead());
                          }
                        },
                        label: Text(
                          inbox.failed ? '通知同步失败，点击重试' : '已读状态同步失败，点击重试',
                        ),
                      ),
                    ),
                  ),
                Expanded(
                  child: rows.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 24),
                            child: JadeGlassCard(
                              radius: 24,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 28,
                                vertical: 30,
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  JadeGlassIconBox(
                                    icon: Icons.notifications_none_rounded,
                                    background: palette.emeraldTileBg,
                                    color: palette.accentIcon,
                                    size: 56,
                                    radius: 18,
                                    iconSize: 28,
                                  ),
                                  const SizedBox(height: 14),
                                  Text(
                                    inbox.loading ? '正在同步通知…' : '暂无系统通知',
                                    style: TextStyle(
                                      color: palette.textSecondary,
                                      fontSize: 14.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        )
                      : Stack(
                          children: [
                            ListView.builder(
                              controller: scroll,
                              reverse: true,
                              // Keep short conversations at the top. Long lists
                              // use the ordinary lazy viewport.
                              shrinkWrap: rows.length <= 5,
                              padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
                              itemCount: rows.length + (inbox.more ? 1 : 0),
                              itemBuilder: (context, index) {
                                if (index == rows.length) {
                                  return TextButton(
                                    onPressed: inbox.loadingOlder
                                        ? null
                                        : inbox.older,
                                    style: TextButton.styleFrom(
                                      foregroundColor: palette.accentIcon,
                                    ),
                                    child: Text(
                                      inbox.loadingOlder ? '加载中…' : '查看更早通知',
                                    ),
                                  );
                                }
                                return _NoticeCard(
                                  rows[index],
                                  key: ValueKey(rows[index].seq),
                                );
                              },
                            ),
                            if (inbox.unread > 0 &&
                                scroll.hasClients &&
                                !atLatest)
                              Positioned(
                                right: 16,
                                bottom: 12,
                                child: JadePrimaryButton(
                                  height: 40,
                                  borderRadius: 999,
                                  expand: false,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                  ),
                                  onPressed: () => scroll.animateTo(
                                    0,
                                    duration: const Duration(milliseconds: 240),
                                    curve: Curves.easeOut,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.arrow_downward_rounded,
                                        size: 17,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        '${inbox.unread} 条新通知',
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: palette.softChipBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '全信系统消息 · 无需回复',
                      style: TextStyle(
                        fontSize: 12,
                        color: palette.textSecondary,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard(this.notice, {super.key});
  final SystemNotice notice;
  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final n = notice;
    final accent = n.isGroup ? const Color(0xff4b82d3) : palette.accentIcon;
    final icon = n.isGroup
        ? Icons.group_outlined
        : n.kind.contains('expired') || n.kind == 'gift_missed'
        ? Icons.schedule_rounded
        : Icons.redeem_rounded;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
              decoration: BoxDecoration(
                color: palette.glassCardBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: palette.glassCardBorder, width: 0.8),
              ),
              child: Text(
                ChatTimeFormatter.format(n.at),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11.5, color: palette.textSecondary),
              ),
            ),
          ),
        ),
        JadeGlassCard(
          radius: 22,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: n.isGroup
                          ? accent.withValues(alpha: 0.14)
                          : palette.emeraldTileBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child: n.isOfficial
                        ? const StarShell(size: 26)
                        : Icon(icon, size: 20, color: accent),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Text(
                      n.title,
                      style: TextStyle(
                        fontSize: 16,
                        color: palette.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                n.body,
                style: TextStyle(
                  fontSize: 14.5,
                  color: palette.textPrimary,
                  height: 1.55,
                ),
              ),
              if (n.isGroup || n.isOfficial && n.label.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 9, bottom: 4),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: palette.softChipBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        n.isGroup ? '群号  ${n.reference}' : '原因  ${n.label}',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: palette.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
              if (n.kind.startsWith('plan_')) ...[
                Divider(color: palette.divider, height: 20),
                Material(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () =>
                        openPlan(context, n.reference, station: n.amount),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 7,
                        horizontal: 2,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.route_outlined,
                            color: accent,
                            size: 18,
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              n.kind == 'plan_invite' ? '查看邀请' : '查看计划',
                              style: TextStyle(
                                color: accent,
                                fontWeight: FontWeight.w600,
                                fontSize: 14.5,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: accent,
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
              if (n.isOfficial || n.isGift) ...[
                Divider(color: palette.divider, height: 20),
                Material(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      if (n.isGift) {
                        showPointGift(context, n.reference);
                      } else {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const PointsPage(full: true),
                          ),
                        );
                      }
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 7,
                        horizontal: 2,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              n.isOfficial ? '查看星贝明细' : '查看领取详情',
                              style: TextStyle(
                                color: accent,
                                fontWeight: FontWeight.w600,
                                fontSize: 14.5,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: accent,
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

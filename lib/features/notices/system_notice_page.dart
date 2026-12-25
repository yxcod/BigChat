import '../../shared/widgets/star_shell.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../chat/domain/chat_time_formatter.dart';
import '../../app/theme/app_theme_context.dart';
import '../../shared/widgets/app_back_button.dart';
import '../points/point_gift.dart';
import '../points/points_page.dart';
import 'system_inbox.dart';

class NoticeAvatar extends StatelessWidget {
  const NoticeAvatar({super.key});
  @override
  Widget build(BuildContext context) => Container(
    width: 52,
    height: 52,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(15),
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xff28b885), Color(0xff057969)],
      ),
    ),
    child: const Icon(
      Icons.notifications_rounded,
      color: Colors.white,
      size: 30,
    ),
  );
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
    final current = ModalRoute.isCurrentOf(context) ?? true;
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        backgroundColor: context.appSurface,
        leading: AppBackButton(color: context.appTextPrimary),
        title: const Text(
          '系统通知',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        actions: [
          IconButton(
            tooltip: '刷新通知',
            onPressed: inbox.refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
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
                if (inbox.loading) const LinearProgressIndicator(minHeight: 2),
                if (inbox.failed || inbox.readFailed)
                  TextButton.icon(
                    icon: const Icon(Icons.sync_problem_rounded),
                    onPressed: () {
                      if (inbox.failed) {
                        unawaited(inbox.refresh());
                      } else {
                        unawaited(inbox.markRead());
                      }
                    },
                    label: Text(inbox.failed ? '通知同步失败，点击重试' : '已读状态同步失败，点击重试'),
                  ),
                Expanded(
                  child: rows.isEmpty
                      ? Center(
                          child: Text(inbox.loading ? '正在同步通知…' : '暂无系统通知'),
                        )
                      : Stack(
                          children: [
                            ListView.builder(
                              controller: scroll,
                              reverse: true,
                              // Keep short conversations at the top. Long lists
                              // use the ordinary lazy viewport.
                              shrinkWrap: rows.length <= 5,
                              padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
                              itemCount: rows.length + (inbox.more ? 1 : 0),
                              itemBuilder: (context, index) {
                                if (index == rows.length) {
                                  return TextButton(
                                    onPressed: inbox.loadingOlder
                                        ? null
                                        : inbox.older,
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
                                child: FilledButton.icon(
                                  onPressed: () => scroll.animateTo(
                                    0,
                                    duration: const Duration(milliseconds: 240),
                                    curve: Curves.easeOut,
                                  ),
                                  icon: const Icon(
                                    Icons.arrow_downward_rounded,
                                    size: 18,
                                  ),
                                  label: Text('${inbox.unread} 条新通知'),
                                ),
                              ),
                          ],
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: Text(
                    '全信系统消息 · 无需回复',
                    style: TextStyle(
                      fontSize: 12,
                      color: context.appTextSecondary,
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
    final n = notice;
    final accent = n.isGroup
        ? const Color(0xff4b82d3)
        : context.isDarkMode
        ? const Color(0xff66d8b3)
        : const Color(0xff078361);
    final icon = n.isGroup
        ? Icons.group_outlined
        : n.kind.contains('expired') || n.kind == 'gift_missed'
        ? Icons.schedule_rounded
        : Icons.redeem_rounded;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 13),
          child: Text(
            ChatTimeFormatter.format(n.at),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: context.appTextSecondary),
          ),
        ),
        Material(
          color: context.appSurface,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(17, 17, 17, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: accent.withValues(alpha: .11),
                      radius: 17,
                      child: n.isOfficial
                          ? const StarShell(size: 26)
                          : Icon(icon, size: 20, color: accent),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        n.title,
                        style: TextStyle(
                          fontSize: 16,
                          color: context.appTextPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  n.body,
                  style: TextStyle(
                    fontSize: 15,
                    color: context.appTextPrimary,
                    height: 1.55,
                  ),
                ),
                if (n.isGroup || n.isOfficial && n.label.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 5),
                    child: Text(
                      n.isGroup ? '群号  ${n.reference}' : '原因  ${n.label}',
                      style: TextStyle(
                        fontSize: 13,
                        color: context.appTextSecondary,
                      ),
                    ),
                  ),
                if (n.isOfficial || n.isGift) ...[
                  Divider(color: context.appDivider, height: 18),
                  InkWell(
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
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              n.isOfficial ? '查看星贝明细' : '查看领取详情',
                              style: TextStyle(
                                color: accent,
                                fontWeight: FontWeight.w600,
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
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

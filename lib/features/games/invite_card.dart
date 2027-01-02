import '../../core/config/refresh_intervals.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../../shared/widgets/jade_glass_effects.dart';
import '../../shared/widgets/jade_glass_scaffold.dart';
import 'game_room.dart';
import 'game_icon.dart';
import 'game_session.dart';
import 'games_page.dart';

class GameInviteCard extends StatefulWidget {
  final GameInvite invite;
  final bool privateInvite;
  const GameInviteCard(this.invite, {this.privateInvite = false, super.key});
  @override
  State<GameInviteCard> createState() => _GameInviteCardState();
}

class _GameInviteCardState extends State<GameInviteCard> {
  Timer? timer;
  GameRoom? room;
  bool ended = false, fetching = false, opening = false;
  @override
  void initState() {
    super.initState();
    refresh();
    timer = RefreshIntervals.background(
      const Duration(seconds: 15),
      (_) => refresh(),
    );
  }

  @override
  void didUpdateWidget(GameInviteCard old) {
    super.didUpdateWidget(old);
    if (old.invite.roomId != widget.invite.roomId) {
      room = null;
      ended = false;
      refresh();
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> refresh() async {
    if (ended || fetching) return;
    fetching = true;
    final id = widget.invite.roomId;
    try {
      final result = await GameRoomClient.request('summary', {'roomId': id});
      if (mounted && id == widget.invite.roomId) {
        setState(() {
          room = result;
          ended = {'finished', 'closed'}.contains(result.phase);
        });
      }
    } on GameError catch (e) {
      if (mounted && id == widget.invite.roomId && e.code == 'expired') {
        setState(() => ended = true);
      }
    } finally {
      fetching = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final grad = jadePrimaryGradientColors(context);
    return ListenableBuilder(
      listenable: GameSession.current,
      builder: (_, _) {
        final active = GameSession.current.room;
        final current = active?.id == widget.invite.roomId ? active : room;
        final invite = current?.invite ?? widget.invite;
        final closed = ended || {'finished', 'closed'}.contains(current?.phase);
        final isMine = active?.id == invite.roomId;
        final isFull = !closed && !isMine && invite.count >= invite.capacity;
        final statusText = closed
            ? '已结束'
            : isMine
            ? '对局中'
            : isFull
            ? '已满员'
            : '等待中';
        final ctaText = closed
            ? '房间已结束'
            : isMine
            ? '返回房间'
            : isFull
            ? '房间已满'
            : '等待玩家进入 · 点击加入';
        final statusColor = closed
            ? palette.textSecondary
            : isFull
            ? (palette.isDark
                  ? const Color(0xFFFBBF24)
                  : const Color(0xFFD97706))
            : palette.accentIcon;
        final dots = invite.capacity.clamp(1, 8);

        return ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: (MediaQuery.sizeOf(context).width * 0.68).clamp(
              210.0,
              276.0,
            ),
          ),
          child: Container(
            decoration: BoxDecoration(
              color: palette.glassCardBg,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: closed
                    ? palette.glassCardBorder
                    : grad.first.withValues(alpha: palette.isDark ? 0.34 : 0.26),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: closed
                      ? palette.glassShadow
                      : grad.first.withValues(
                          alpha: palette.isDark ? 0.20 : 0.12,
                        ),
                  blurRadius: 16,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: opening
                    ? null
                    : () async {
                        if (closed) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('房间已结束')),
                          );
                          return;
                        }
                        setState(() => opening = true);
                        try {
                          await openGame(
                            context,
                            invite.game,
                            invite: invite,
                            privateInvite: widget.privateInvite,
                          );
                        } finally {
                          if (mounted) setState(() => opening = false);
                        }
                      },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.fromLTRB(12, 11, 12, 10),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: closed
                              ? [
                                  palette.slateTileBg.withValues(alpha: 0.45),
                                  palette.slateTileBg.withValues(alpha: 0.20),
                                ]
                              : [
                                  grad.first.withValues(
                                    alpha: palette.isDark ? 0.24 : 0.13,
                                  ),
                                  grad.last.withValues(
                                    alpha: palette.isDark ? 0.12 : 0.05,
                                  ),
                                ],
                        ),
                      ),
                      child: Row(
                        children: [
                          GameIcon(invite.game),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  invite.game.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: palette.textPrimary,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '好友联机邀请',
                                  style: TextStyle(
                                    color: palette.textSecondary,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(
                                alpha: palette.isDark ? 0.22 : 0.13,
                              ),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              statusText,
                              style: TextStyle(
                                color: statusColor,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 9, 12, 11),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '玩家人数 ${invite.count}/${invite.capacity}',
                                  style: TextStyle(
                                    color: palette.textSecondary,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  for (int i = 0; i < dots; i++)
                                    Container(
                                      width: 7,
                                      height: 7,
                                      margin: const EdgeInsets.only(left: 4),
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: i < invite.count
                                            ? (closed
                                                  ? palette.textSecondary
                                                  : grad.first)
                                            : palette.divider,
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Container(
                            height: 34,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              gradient: (!closed && !isFull)
                                  ? LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: grad,
                                    )
                                  : null,
                              color: (closed || isFull)
                                  ? palette.slateTileBg.withValues(alpha: 0.65)
                                  : null,
                              borderRadius: BorderRadius.circular(11),
                              boxShadow: (!closed && !isFull)
                                  ? [
                                      BoxShadow(
                                        color: grad.first.withValues(
                                          alpha: 0.26,
                                        ),
                                        blurRadius: 10,
                                        offset: const Offset(0, 3),
                                      ),
                                    ]
                                  : const [],
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                if (opening)
                                  const SizedBox.square(
                                    dimension: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                else
                                  Flexible(
                                    child: Text(
                                      ctaText,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: (!closed && !isFull)
                                            ? Colors.white
                                            : palette.textSecondary,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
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
      },
    );
  }
}

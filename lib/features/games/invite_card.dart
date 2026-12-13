import '../../core/config/refresh_intervals.dart';
import 'dart:async';
import 'package:flutter/material.dart';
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
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: GameSession.current,
      builder: (_, _) {
        final active = GameSession.current.room;
        final current = active?.id == widget.invite.roomId ? active : room;
        final invite = current?.invite ?? widget.invite;
        final closed = ended || {'finished', 'closed'}.contains(current?.phase);
        return ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * .58,
          ),
          child: Material(
            color: theme.colorScheme.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: theme.dividerColor),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: opening
                  ? null
                  : () async {
                      if (closed) {
                        ScaffoldMessenger.of(
                          context,
                        ).showSnackBar(const SnackBar(content: Text('房间已结束')));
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
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        GameIcon(invite.game),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            invite.game.name,
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text('玩家人数 ${invite.count}/${invite.capacity}'),
                    const Divider(),
                    Text(
                      closed
                          ? '房间已结束'
                          : active?.id == invite.roomId
                          ? '返回房间'
                          : invite.count >= invite.capacity
                          ? '房间已满'
                          : '等待玩家进入 · 点击加入',
                      style: theme.textTheme.bodySmall,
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

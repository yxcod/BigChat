import 'dart:async';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../utils/GlobalNavigatorKey.dart';
import '../../utils/gloabl.dart';
import 'game_room.dart';
import 'game_icon.dart';
import 'game_session.dart';
import 'invite_picker.dart';

bool _openingGame = false;

Future<void> openGame(
  BuildContext context,
  BuiltInGame game, {
  String mode = 'solo',
  GameInvite? invite,
}) async {
  final session = GameSession.current;
  if (session.active) {
    if (invite != null && invite.roomId != session.room?.id) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('请先退出当前游戏再加入其他房间')));
      return;
    }
    presentGame();
    return;
  }
  if (_openingGame) return;
  _openingGame = true;
  final owner = GlobalUtil().userName;
  try {
    final online = invite != null || mode == 'online';
    final room = online
        ? await GameRoomClient.request(
            invite == null ? 'create' : 'join',
            invite == null ? {'game': game.id} : {'roomId': invite.roomId},
          )
        : null;
    if (!context.mounted || owner != GlobalUtil().userName) return;
    if (room != null &&
        (room.phase == 'closed' || room.invite.game.id != game.id)) {
      throw const GameError('ended');
    }
    if (!session.active) session.start(game, joined: room, mode: mode);
    presentGame(pick: online && invite == null && room?.phase == 'waiting');
  } on GameError catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  } finally {
    _openingGame = false;
  }
}

void presentGame({bool pick = false}) {
  final session = GameSession.current, nav = GlobalNavigatorKey.navigatorState;
  if (nav == null || !session.active || session.visible) return;
  final runtimeOwner = session.owner;
  session.setVisible(true);
  nav
      .push(MaterialPageRoute<void>(builder: (_) => _SessionPage(pick: pick)))
      .whenComplete(() {
        if (session.active && session.owner == runtimeOwner) {
          session.setVisible(false);
        }
      });
}

class GamesPage extends StatelessWidget {
  const GamesPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('游戏')),
    body: ListView(
      children: [
        for (final game in BuiltInGame.catalog.values)
          ListTile(
            leading: GameIcon(game),
            title: Text(game.name),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              if (GameSession.current.active) {
                presentGame();
                return;
              }
              final mode = await showModalBottomSheet<String>(
                context: context,
                showDragHandle: true,
                builder: (ctx) => SafeArea(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ListTile(
                        leading: const Icon(Icons.person_outline),
                        title: const Text('单人游戏'),
                        subtitle: const Text('与电脑对战'),
                        onTap: () => Navigator.pop(ctx, 'solo'),
                      ),
                      ListTile(
                        leading: const Icon(Icons.groups_outlined),
                        title: const Text('多人游戏'),
                        subtitle: const Text('邀请好友或群成员加入房间'),
                        onTap: () => Navigator.pop(ctx, 'online'),
                      ),
                    ],
                  ),
                ),
              );
              if (context.mounted && mode != null) {
                await openGame(context, game, mode: mode);
              }
            },
          ),
      ],
    ),
  );
}

class _SessionPage extends StatefulWidget {
  final bool pick;
  const _SessionPage({required this.pick});
  @override
  State<_SessionPage> createState() => _SessionPageState();
}

class _SessionPageState extends State<_SessionPage>
    with WidgetsBindingObserver {
  final s = GameSession.current;
  bool picking = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.pick) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) pick();
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && s.online) unawaited(s.sync());
  }

  Future<void> pick() async {
    if (picking || s.room == null) return;
    picking = true;
    try {
      final sent = await Navigator.push<bool>(
        context,
        MaterialPageRoute(builder: (_) => InvitePicker(s.room!.invite)),
      );
      if (sent == true && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('游戏邀请已发送')));
      }
    } finally {
      picking = false;
    }
  }

  Future<void> leave() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('退出游戏？'),
        content: Text(s.online ? '退出进行中的对局会结束本局。' : '当前棋局将结束。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('继续游戏'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('退出游戏'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    if (s.online &&
        {'playing', 'waiting'}.contains(s.room!.phase) &&
        !await s.command('leave')) {
      await s.sync();
      return;
    }
    if (!mounted) return;
    s.clear();
    Navigator.pop(context);
  }

  Future<void> chat() async {
    final id = s.room?.id;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _RoomChat(roomId: id!),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: s,
    builder: (_, _) {
      final room = s.room, game = s.game;
      if (game == null) return const SizedBox.shrink();
      final waiting = room?.phase == 'waiting',
          closed = room?.phase == 'closed';
      return Scaffold(
        appBar: AppBar(
          title: Text(game.name),
          leading: IconButton(
            tooltip: '收起游戏',
            icon: const Icon(Icons.keyboard_arrow_down),
            onPressed: () => Navigator.popUntil(context, (r) => r.isFirst),
          ),
          actions: [
            if (room != null)
              IconButton(
                onPressed: chat,
                tooltip: '房间聊天',
                icon: const Icon(Icons.forum_outlined),
              ),
            PopupMenuButton<String>(
              onSelected: (choice) {
                if (choice == 'exit') leave();
                if (choice == 'local') {
                  s.start(game, mode: 'local');
                  s.setVisible(true);
                }
              },
              itemBuilder: (_) => [
                if (!s.online)
                  const PopupMenuItem(value: 'local', child: Text('同机双人开局')),
                const PopupMenuItem(value: 'exit', child: Text('退出游戏')),
              ],
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              if (s.notice.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(s.notice),
                ),
              if (waiting)
                Expanded(
                  child: _Lobby(room: room!, pick: pick),
                )
              else if (closed)
                const Expanded(child: Center(child: Text('房间已结束')))
              else ...[
                if (room != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Text(
                      room.phase == 'finished'
                          ? '本局已结束'
                          : _seatLabel(game, room),
                    ),
                  ),
                Expanded(
                  child: s.loading
                      ? const Center(child: CircularProgressIndicator())
                      : s.runtime?.controller != null
                      ? WebViewWidget(
                          key: ObjectKey(s.runtime),
                          controller: s.runtime!.controller!,
                        )
                      : Center(
                          child: TextButton(
                            onPressed: s.retryBoard,
                            child: const Text('重新加载棋盘'),
                          ),
                        ),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
  String _seatLabel(BuiltInGame game, GameRoom room) {
    final seat = room.players.indexWhere((p) => p['user'] == s.owner);
    if (game.id == 'gomoku') return seat == 0 ? '你执黑棋' : '你执白棋';
    return '你的座位 · ${seat + 1}';
  }
}

class _Lobby extends StatelessWidget {
  final GameRoom room;
  final VoidCallback pick;
  const _Lobby({required this.room, required this.pick});
  @override
  Widget build(BuildContext context) {
    final invite = room.invite, s = GameSession.current;
    final ready = room.players.any(
      (p) => p['user'] == s.owner && p['ready'] == true,
    );
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Center(child: GameIcon(invite.game, size: 54)),
        const SizedBox(height: 12),
        Text(
          invite.count < invite.capacity ? '等待玩家进入' : '等待玩家准备',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        Text(
          '玩家人数 ${invite.count}/${invite.capacity}',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
        for (final p in room.players)
          ListTile(
            leading: const Icon(Icons.person_outline),
            title: Text(p['user'] == s.owner ? '我' : p['user']),
            trailing: Text(p['ready'] == true ? '已准备' : '未准备'),
          ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: ready || s.sending ? null : () => s.command('ready'),
          child: Text(ready ? '已准备' : '准备'),
        ),
        if (invite.count < invite.capacity)
          TextButton(onPressed: pick, child: const Text('邀请好友或群聊')),
      ],
    );
  }
}

class _RoomChat extends StatefulWidget {
  final String roomId;
  const _RoomChat({required this.roomId});
  @override
  State<_RoomChat> createState() => _RoomChatState();
}

class _RoomChatState extends State<_RoomChat> {
  final input = TextEditingController();
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = GameSession.current;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .42,
          child: ListenableBuilder(
            listenable: s,
            builder: (_, _) {
              final r = s.room;
              if (r == null || r.id != widget.roomId) {
                return const SizedBox.shrink();
              }
              return Column(
                children: [
                  const Text('房间聊天'),
                  Expanded(
                    child: ListView(
                      reverse: true,
                      children: [
                        for (final line in r.chat.reversed)
                          ListTile(
                            dense: true,
                            title: Text(line['text']),
                            subtitle: Text(
                              line['user'] == s.owner ? '我' : line['user'],
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (s.notice.isNotEmpty) Text(s.notice),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: input,
                          maxLength: 240,
                          decoration: const InputDecoration(
                            hintText: '说点什么…',
                            counterText: '',
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed:
                            s.sending ||
                                r.phase == 'closed' ||
                                r.phase == 'finished'
                            ? null
                            : () async {
                                final text = input.text.trim();
                                if (text.isEmpty) return;
                                if (await s.command('say', {'text': text}) &&
                                    mounted) {
                                  input.clear();
                                }
                              },
                        child: const Text('发送'),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class GameFloat extends StatefulWidget {
  const GameFloat({super.key});
  @override
  State<GameFloat> createState() => _GameFloatState();
}

class _GameFloatState extends State<GameFloat> {
  Offset? position;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: GameSession.current,
    builder: (_, _) {
      final s = GameSession.current;
      if (!s.active || s.visible) return const SizedBox.shrink();
      return SafeArea(
        child: LayoutBuilder(
          builder: (_, box) {
            const diameter = 52.0;
            final maxX = (box.maxWidth - diameter).clamp(0.0, double.infinity),
                maxY = (box.maxHeight - diameter).clamp(0.0, double.infinity);
            final start = position ?? Offset(maxX - 12, 12);
            final x = start.dx.clamp(0.0, maxX), y = start.dy.clamp(0.0, maxY);
            return Stack(
              children: [
                Positioned(
                  left: x,
                  top: y,
                  width: diameter,
                  height: diameter,
                  child: GestureDetector(
                    onPanUpdate: (e) => setState(
                      () => position = Offset(x + e.delta.dx, y + e.delta.dy),
                    ),
                    child: Material(
                      shape: const CircleBorder(),
                      elevation: 5,
                      color: Theme.of(context).colorScheme.primaryContainer,
                      child: IconButton(
                        onPressed: presentGame,
                        icon: GameIcon(s.game!),
                        tooltip: '返回${s.game!.name}',
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      );
    },
  );
}

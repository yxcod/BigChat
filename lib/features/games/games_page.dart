import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../utils/GlobalNavigatorKey.dart';
import '../../utils/gloabl.dart';
import 'game_room.dart';
import 'game_icon.dart';
import 'game_title_page.dart';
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
            onTap: () {
              final active = GameSession.current.game;
              if (active != null) {
                if (active.id != game.id) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('请先退出当前的${active.name}对局')),
                  );
                  return;
                }
                presentGame();
                return;
              }
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  settings: RouteSettings(name: '/games/${game.id}'),
                  builder: (_) => GameTitlePage(
                    game: game,
                    onPlay: (pageContext, mode) =>
                        openGame(pageContext, game, mode: mode),
                  ),
                ),
              );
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
    s.runtime?.setVisible(state == AppLifecycleState.resumed && s.visible);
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

  bool choosingExit = false;
  Future<void> leave() async {
    final game = s.game;
    if (choosingExit || game == null) return;
    choosingExit = true;
    s.runtime?.setVisible(false);
    final choice = await showDialog<String>(
      context: context,
      barrierColor: const Color(0xb3071812),
      builder: (ctx) => Dialog(
        backgroundColor: const Color(0xff213d33),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Color(0xffa59069)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: GameIcon(game, size: 42),
              ),
              const SizedBox(height: 14),
              const Text(
                '离开棋桌？',
                style: TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.bold,
                  color: Color(0xfffff1d3),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 14),
                child: Text(
                  '收起后可通过悬浮棋子回到本局。退出将结束当前游戏。',
                  style: TextStyle(color: Color(0xffdedcca), height: 1.5),
                ),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xffecd8af),
                  foregroundColor: const Color(0xff183b2d),
                ),
                onPressed: () => Navigator.pop(ctx, 'stay'),
                child: const Text('继续对局'),
              ),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, 'minimize'),
                    child: const Text(
                      '收起到悬浮窗',
                      style: TextStyle(color: Color(0xffeee4cc)),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, 'exit'),
                    child: const Text(
                      '退出本局',
                      style: TextStyle(color: Color(0xffffbba5)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    choosingExit = false;
    if (!mounted || !s.active) return;
    if (choice == 'minimize') {
      Navigator.popUntil(context, (r) => r.isFirst);
      return;
    }
    s.runtime?.setVisible(true);
    if (choice != 'exit') return;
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
      final board = !waiting && !closed && s.runtime?.controller != null;
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) leave();
        },
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light,
          child: Theme(
            data: ThemeData.dark(useMaterial3: true).copyWith(
              colorScheme: ColorScheme.fromSeed(
                seedColor: const Color(0xffcfb27e),
                brightness: Brightness.dark,
              ),
            ),
            child: Scaffold(
              backgroundColor: const Color(0xff102921),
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
                    DecoratedBox(
                      decoration: const BoxDecoration(
                        color: Color(0xff19372d),
                        border: Border(
                          top: BorderSide(color: Color(0xff526750)),
                        ),
                      ),
                      child: Row(
                        children: [
                          if (board) ...[
                            _DockAction(
                              '悔棋',
                              Icons.undo_rounded,
                              () => s.runtime?.control('undo'),
                            ),
                            _DockAction(
                              '棋谱',
                              Icons.format_list_numbered,
                              () => s.runtime?.control('records'),
                            ),
                            _DockAction(
                              '设置',
                              Icons.tune_rounded,
                              () => s.runtime?.control('settings'),
                            ),
                          ],
                          if (room != null)
                            _DockAction('聊天', Icons.forum_outlined, chat),
                          _DockAction(
                            '离场',
                            Icons.logout_rounded,
                            leave,
                            tooltip: '收起游戏',
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _DockAction extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback tap;
  final String? tooltip;
  const _DockAction(this.label, this.icon, this.tap, {this.tooltip});
  @override
  Widget build(BuildContext context) => Expanded(
    child: Tooltip(
      message: tooltip ?? label,
      child: InkWell(
        onTap: tap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: const Color(0xffe8d6ac), size: 21),
              Text(
                label,
                style: const TextStyle(fontSize: 12, color: Color(0xfff1ead8)),
              ),
            ],
          ),
        ),
      ),
    ),
  );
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
        if (invite.game.id == 'gomoku' && room.state['rulesVersion'] == 2)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Center(
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: 6,
                children: [
                  for (final size in [13, 15, 19])
                    ChoiceChip(
                      label: Text('$size 路'),
                      selected: room.state['size'] == size,
                      onSelected:
                          room.players.first['user'] == s.owner && !s.sending
                          ? (selected) {
                              if (selected) {
                                s.command('boardSize', {'size': size});
                              }
                            }
                          : null,
                    ),
                ],
              ),
            ),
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
          onPressed: ready || s.sending
              ? null
              : () => s.command('ready', {'rulesVersion': 2}),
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

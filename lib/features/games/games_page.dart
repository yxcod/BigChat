import 'dart:async';
import 'package:flutter/foundation.dart' show Factory;
import 'package:flutter/gestures.dart'
    show EagerGestureRecognizer, OneSequenceGestureRecognizer;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../utils/GlobalNavigatorKey.dart';
import '../../utils/gloabl.dart';
import 'arena_menu.dart';
import 'game_catalog_view.dart';
import 'game_room.dart';
import 'game_icon.dart';
import 'game_history_dialog.dart';
import 'game_title_page.dart';
import 'game_session.dart';
import 'invite_picker.dart';
import 'game_landscape.dart';
import 'room_chat.dart';

bool _openingGame = false;

Future<void> openGame(
  BuildContext context,
  BuiltInGame game, {
  String mode = 'solo',
  GameInvite? invite,
  bool privateInvite = false,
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
    if (!session.active) {
      session.start(
        game,
        joined: room,
        mode: mode,
        privateInvite: privateInvite,
      );
    }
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
  final landscape = session.game?.landscape == true;
  session.setVisible(true);
  nav
      .push(
        MaterialPageRoute<void>(
          builder: (_) {
            final page = _SessionPage(pick: pick);
            return landscape ? GameLandscape(child: page) : page;
          },
        ),
      )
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
    body: GameCatalogView(
      onSelect: (game) {
        final active = GameSession.current.game;
        if (active != null) {
          if (active.id != game.id) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text('请先退出当前的${active.name}对局')));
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
  bool picking = false, viewingHistory = false;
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
    s.runtime?.setVisible(
      state == AppLifecycleState.resumed &&
          s.visible &&
          (!viewingHistory || s.online),
    );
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
        backgroundColor: game.id == 'arena'
            ? const Color(0xff192441)
            : const Color(0xff213d33),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Color(0xffa59069)),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  GameIcon(game, size: 42),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      game.id == 'arena'
                          ? '离开擂台？'
                          : game.id == 'mahjong'
                          ? '离开牌桌？'
                          : '离开棋桌？',
                      style: const TextStyle(
                        fontSize: 25,
                        fontWeight: FontWeight.bold,
                        color: Color(0xfffff1d3),
                      ),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Text(
                  game.id == 'arena' && s.room?.phase == 'playing'
                      ? '收起后对战继续计时，退出本局将判负。'
                      : game.id == 'mahjong' && s.online
                      ? '收起后牌桌继续计时，超时会自动出牌或过牌。退出将结束本局。'
                      : '收起后可通过悬浮窗回到本局。退出将结束当前游戏。',
                  style: const TextStyle(color: Color(0xffdedcca), height: 1.5),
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

  Future<void> history() async {
    final game = s.game, runtime = s.runtime;
    if (game == null || viewingHistory) return;
    viewingHistory = true;
    if (!s.online) runtime?.setVisible(false);
    try {
      await showGameHistory(context, game);
    } finally {
      viewingHistory = false;
      if (mounted &&
          s.visible &&
          !s.online &&
          s.runtime == runtime &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        runtime?.setVisible(true);
      }
    }
  }

  Future<void> chat() async {
    final id = s.room?.id;
    if (id == null) return;
    if (s.game?.id == 'arena') s.runtime?.control('release');
    s.readingChat(true);
    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: const Color(0xff142e25),
        barrierColor: const Color(0x99081210),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        clipBehavior: Clip.antiAlias,
        builder: (_) => RoomChat(roomId: id),
      );
    } finally {
      if (s.room?.id == id) s.readingChat(false);
    }
  }

  Widget _playArea(BuiltInGame game) {
    if (s.loading) return const Center(child: CircularProgressIndicator());
    final runtime = s.runtime;
    final controller = runtime?.controller;
    if (runtime == null || controller == null) {
      return Center(
        child: TextButton(
          onPressed: s.retryBoard,
          child: Text(game.landscape ? '重新加载${game.venue}' : '重新加载棋盘'),
        ),
      );
    }
    final arena = game.id == 'arena';
    final web = WebViewWidget(
      key: ObjectKey(runtime),
      controller: controller,
      gestureRecognizers: arena
          ? {Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new)}
          : const {},
    );
    if (!arena) return web;
    return Stack(
      fit: StackFit.expand,
      children: [
        web,
        ArenaMenu(
          onRight: s.room?.players.indexWhere((p) => p['user'] == s.owner) == 1,
          unread: s.unread,
          onOpen: () {
            if (s.online) {
              runtime.control('release');
            } else {
              runtime.setVisible(false);
            }
          },
          onClose: () {
            if (!s.online && s.visible) runtime.setVisible(true);
          },
          onSettings: () => runtime.control('settings'),
          onHistory: history,
          onChat: s.online ? chat : null,
          onLeave: leave,
        ),
      ],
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
      final arena = game.id == 'arena';
      final sideDock =
          game.landscape &&
          MediaQuery.orientationOf(context) == Orientation.landscape;
      final axis = sideDock ? Axis.vertical : Axis.horizontal;
      final board =
          (room == null || room.hasBoard) &&
          !s.loading &&
          s.runtime?.controller != null;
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
              backgroundColor: arena
                  ? const Color(0xff0b1228)
                  : const Color(0xff102921),
              resizeToAvoidBottomInset: !sideDock,
              body: SafeArea(
                child: Flex(
                  direction: flipAxis(axis),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Column(
                        children: [
                          if (s.notice.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.all(8),
                              child: Text(s.notice),
                            ),
                          if (!arena && room != null && room.hasBoard)
                            OpponentStrip(room: room, onChat: chat),
                          if (arena && !board)
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                TextButton.icon(
                                  onPressed: history,
                                  icon: const Icon(Icons.history_rounded),
                                  label: const Text('战绩'),
                                ),
                                if (room != null)
                                  TextButton.icon(
                                    onPressed: chat,
                                    icon: Badge(
                                      isLabelVisible: s.unread,
                                      child: const Icon(Icons.forum_outlined),
                                    ),
                                    label: const Text('聊天'),
                                  ),
                                TextButton.icon(
                                  onPressed: leave,
                                  icon: const Icon(Icons.logout_rounded),
                                  label: const Text('离场'),
                                ),
                              ],
                            ),
                          if (waiting)
                            Expanded(
                              child: _Lobby(room: room!, pick: pick),
                            )
                          else if (closed && !room!.hasBoard)
                            Expanded(
                              child: Center(
                                child: Text(
                                  game.landscape ? '房主已离开房间' : '对方已离开棋局',
                                ),
                              ),
                            )
                          else ...[
                            Expanded(child: _playArea(game)),
                          ],
                        ],
                      ),
                    ),
                    if (!arena)
                      SizedBox(
                        width: sideDock ? 54 : null,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: sideDock
                                ? const Color(0xff073332)
                                : const Color(0xff19372d),
                            border: sideDock
                                ? const Border(
                                    left: BorderSide(color: Color(0xff89714b)),
                                  )
                                : const Border(
                                    top: BorderSide(color: Color(0xff526750)),
                                  ),
                          ),
                          child: Flex(
                            direction: axis,
                            crossAxisAlignment: sideDock
                                ? CrossAxisAlignment.stretch
                                : CrossAxisAlignment.center,
                            children: [
                              if (board) ...[
                                if (game.id != 'mahjong' &&
                                    room?.readOnly != true)
                                  _DockAction(
                                    '悔棋',
                                    Icons.undo_rounded,
                                    () => s.runtime?.control('undo'),
                                  ),
                                _DockAction(
                                  game.id == 'mahjong' ? '牌河' : '棋谱',
                                  Icons.format_list_numbered,
                                  () => s.runtime?.control('records'),
                                ),
                                if (game.id == 'mahjong' && room == null)
                                  _DockAction(
                                    '提示',
                                    Icons.lightbulb_outline_rounded,
                                    () => s.runtime?.control('hint'),
                                  ),
                              ],
                              if (game.supportsHistory)
                                _DockAction(
                                  '战绩',
                                  Icons.history_rounded,
                                  history,
                                  tooltip: '对战记录',
                                ),
                              if (board)
                                _DockAction(
                                  '设置',
                                  Icons.tune_rounded,
                                  () => s.runtime?.control('settings'),
                                ),
                              if (room != null)
                                _DockAction(
                                  '聊天',
                                  Icons.forum_outlined,
                                  chat,
                                  unread: s.unread,
                                ),
                              _DockAction(
                                '离场',
                                Icons.logout_rounded,
                                leave,
                                tooltip: '收起游戏',
                              ),
                            ],
                          ),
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
  final bool unread;
  const _DockAction(
    this.label,
    this.icon,
    this.tap, {
    this.tooltip,
    this.unread = false,
  });
  @override
  Widget build(BuildContext context) => Expanded(
    child: Tooltip(
      message: tooltip ?? label,
      child: InkWell(
        onTap: tap,
        child: Center(
          heightFactor: 1,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Badge(
                    isLabelVisible: unread,
                    child: Icon(icon, color: const Color(0xffe8d6ac), size: 21),
                  ),
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xfff1ead8),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _Lobby extends StatelessWidget {
  String _fighterLabel(Object? id) => ArenaFighter.byId(id)?.label ?? '等待选角';

  final GameRoom room;
  final VoidCallback pick;
  const _Lobby({required this.room, required this.pick});
  @override
  Widget build(BuildContext context) {
    final invite = room.invite, s = GameSession.current;
    final ready = room.players.any(
      (p) => p['user'] == s.owner && p['ready'] == true,
    );
    final arena = invite.game.id == 'arena';
    final heading = <Widget>[
      if (!arena) Center(child: GameIcon(invite.game, size: 54)),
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
      if (arena) ...[
        const SizedBox(height: 10),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 5,
          runSpacing: 4,
          children: [
            for (final (id, fighter) in ArenaFighter.values.indexed)
              ChoiceChip(
                label: Text(fighter.title),
                showCheckmark: false,
                tooltip: fighter.label,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
                selected: room.players.any(
                  (p) => p['user'] == s.owner && p['fighter'] == id,
                ),
                onSelected: ready || s.sending
                    ? null
                    : (selected) {
                        if (selected) s.command('fighter', {'fighter': id});
                      },
              ),
          ],
        ),
        const SizedBox(height: 6),
        const Text('准备后锁定角色', textAlign: TextAlign.center),
      ],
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
    ];
    final actions = <Widget>[
      const SizedBox(height: 20),
      FilledButton(
        onPressed: ready || s.sending
            ? null
            : () => s.command('ready', {'rulesVersion': 2}),
        child: Text(ready ? '已准备' : '准备'),
      ),
      if (invite.count < invite.capacity)
        TextButton(onPressed: pick, child: const Text('邀请好友或群聊')),
    ];
    final players = <Widget>[
      for (final p in room.players)
        ListTile(
          leading: PlayerAvatar(p['user']),
          title: Text(
            p['user'] == s.owner && invite.game.id != 'mahjong'
                ? '我'
                : s.profile(p['user']).name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: arena ? Text(_fighterLabel(p['fighter'])) : null,
          trailing: Text(p['ready'] == true ? '已准备' : '未准备'),
        ),
    ];
    if (invite.game.landscape &&
        MediaQuery.orientationOf(context) == Orientation.landscape) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Expanded(child: Column(children: players)),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [...heading, ...actions],
                ),
              ),
            ],
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        ...heading,
        const SizedBox(height: 24),
        ...players,
        ...actions,
      ],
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
                        icon: Badge(
                          isLabelVisible: s.unread,
                          child: GameIcon(s.game!),
                        ),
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

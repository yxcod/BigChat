import '../square/square.dart' show shareHunterRun;
import 'dart:async';
import 'package:flutter/foundation.dart' show Factory;
import 'package:flutter/gestures.dart'
    show EagerGestureRecognizer, OneSequenceGestureRecognizer;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../shared/widgets/app_modal.dart';
import '../../shared/widgets/jade_glass_scaffold.dart';
import '../star_shop/skin.dart';
import '../../utils/GlobalNavigatorKey.dart';
import '../../utils/gloabl.dart';
import 'arena_menu.dart';
import 'arena_pick.dart';
import 'game_catalog_view.dart';
import 'game_room.dart';
import 'game_runtime.dart';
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
        ? await GameRoomClient.request(invite == null ? 'create' : 'join', {
            if (invite == null) 'game': game.id else 'roomId': invite.roomId,
            if (game.id == 'arena') ...GameRoomClient.arenaCapabilities,
          })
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
  Widget build(BuildContext context) => JadeGlassPageScaffold(
    title: '游戏',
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
  GameRuntime? _boundRuntime;

  void _syncOrientationBridge() {
    final rt = s.runtime;
    if (_boundRuntime == rt) return;
    _boundRuntime?.orientation.removeListener(_applyBugHunterOrientation);
    _boundRuntime = rt;
    if (s.game?.id == 'bug_hunter' && rt != null) {
      rt.orientation.addListener(_applyBugHunterOrientation);
      _applyBugHunterOrientation();
    }
  }

  void _applyBugHunterOrientation() {
    final portrait = _boundRuntime?.orientation.value;
    if (portrait == null || s.game?.id != 'bug_hunter') return;
    // Paint the cover before iOS takes its snapshot for the rotation.
    if (_boundRuntime!.hunterTurning.value) {
      final runtime = _boundRuntime;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            runtime == _boundRuntime &&
            runtime?.orientation.value == portrait) {
          _rotateGame(portrait);
        }
      });
      WidgetsBinding.instance.scheduleFrame();
    } else {
      _rotateGame(portrait);
    }
  }

  void _rotateGame(bool portrait) {
    unawaited(
      SystemChrome.setPreferredOrientations(
        portrait
            ? const [DeviceOrientation.portraitUp]
            : const [
                DeviceOrientation.landscapeLeft,
                DeviceOrientation.landscapeRight,
              ],
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    TapSparkles.pushSuppress();
    WidgetsBinding.instance.addObserver(this);
    s.addListener(_syncOrientationBridge);
    _syncOrientationBridge();
    s.setForeground(
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
    );
    if (widget.pick) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) pick();
      });
    }
  }

  @override
  void dispose() {
    TapSparkles.popSuppress();
    s.removeListener(_syncOrientationBridge);
    _boundRuntime?.orientation.removeListener(_applyBugHunterOrientation);
    _boundRuntime = null;
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    s.setForeground(state == AppLifecycleState.resumed);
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
    final isBugHunter = game.id == 'bug_hunter';
    final titleText = switch (game.id) {
      'bug_hunter' => '退出消灭 BUG？',
      'arena' => '离开擂台？',
      'mahjong' => '离开牌桌？',
      _ => '离开棋桌？',
    };
    final bodyText = switch (game.id) {
      'bug_hunter' => '收起后可从悬浮窗继续。退出会结束游戏，未提交的战斗收益将作废。',
      'arena' when s.room?.phase == 'playing' => '收起后对战继续计时，退出本局将判负。',
      'mahjong' when s.online => '收起后牌桌继续计时，超时会自动出牌或过牌。退出将结束本局。',
      _ => '收起后可通过悬浮窗回到本局。退出将结束当前游戏。',
    };
    final stayLabel = isBugHunter ? '继续游戏' : '继续对局';
    final exitLabel = isBugHunter ? '退出游戏' : '退出本局';
    final useCompactDarkDialog =
        isBugHunter ||
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final Future<String?> prompt = useCompactDarkDialog
        ? showAppDialog<String>(
            context: context,
            barrierColor: const Color(0xb8050816),
            builder: (ctx) => _GameLeaveDialog(
              title: titleText,
              body: bodyText,
              stayLabel: stayLabel,
              exitLabel: exitLabel,
              accent: isBugHunter
                  ? const Color(0xff5fefff)
                  : const Color(0xffd5b882),
            ),
          )
        : showAppSheet<String>(
            context: context,
            builder: (ctx) => AppSheet(
              title: Text(titleText),
              content: Text(bodyText),
              actions: [
                AppModalAction(
                  destructive: true,
                  onPressed: () => Navigator.pop(ctx, 'exit'),
                  child: Text(exitLabel),
                ),
                AppModalAction(
                  onPressed: () => Navigator.pop(ctx, 'minimize'),
                  child: const Text('收起到悬浮窗'),
                ),
                AppModalAction(
                  onPressed: () => Navigator.pop(ctx, 'stay'),
                  child: Text(stayLabel),
                ),
              ],
            ),
          );
    final choice = await prompt;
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
    final nav = Navigator.of(context);
    final titleRoute = '/games/${game.id}';
    s.clear();
    nav.pop();
    nav.popUntil((r) => r.settings.name != titleRoute);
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
      await showAppSheet<void>(
        context: context,
        surface: const Color(0xff142e25),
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
    final bugHunter = game.id == 'bug_hunter';
    final web = WebViewWidget(
      key: ObjectKey(runtime),
      controller: controller,
      gestureRecognizers: (arena || bugHunter)
          ? {Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new)}
          : const {},
    );
    if (bugHunter) {
      final landscape =
          MediaQuery.orientationOf(context) == Orientation.landscape;
      return LayoutBuilder(
        builder: (context, bounds) {
          // The expanded Godot sky can sit under the dock. Narrow displays
          // need a dedicated strip so the dock never masks the start button.
          final margin = (bounds.maxWidth - bounds.maxHeight * 16 / 9) / 2;
          final needLeftStrip = landscape && margin < 48;
          return ValueListenableBuilder<bool>(
            valueListenable: runtime.hunterInBattle,
            child: web,
            builder: (context, inBattle, webChild) {
              // Never show the top-left host floating pill during gameplay.
              final showPill = landscape && !inBattle;
              return Stack(
                fit: StackFit.expand,
                children: [
                  Padding(
                    padding: EdgeInsets.only(
                      left: showPill && needLeftStrip ? 48 : 0,
                    ),
                    child: webChild,
                  ),
                  // The game keeps inBattle true on the results screen until returning to the lobby.
                  if (!showPill)
                    Positioned(
                      top: 6,
                      right: 8,
                      child: SafeArea(
                        child: ValueListenableBuilder<int?>(
                          valueListenable: runtime.settledRun,
                          builder: (c, stamp, _) => stamp == null
                              ? const SizedBox.shrink()
                              : FilledButton.tonalIcon(
                                  icon: const Icon(
                                    Icons.ios_share_rounded,
                                    size: 17,
                                  ),
                                  label: const Text('分享战绩'),
                                  onPressed: () =>
                                      shareHunterRun(c, expected: stamp),
                                ),
                        ),
                      ),
                    ),
                  ValueListenableBuilder<bool>(
                    valueListenable: runtime.hunterTurning,
                    builder: (context, turning, _) {
                      if (!turning) return const SizedBox.shrink();
                      return ColoredBox(
                        color: const Color(0xff090a26),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Image.asset(
                              'assets/games/bug_hunter/cover.webp',
                              fit: BoxFit.cover,
                              alignment: const Alignment(.5, -.25),
                              excludeFromSemantics: true,
                            ),
                            const DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Color(0x33090820),
                                    Color(0x00090820),
                                    Color(0xff090a26),
                                  ],
                                ),
                              ),
                            ),
                            Align(
                              alignment: const Alignment(0, .78),
                              child: Text(
                                runtime.orientation.value == true
                                    ? '正在接入战区'
                                    : '正在返回指挥大厅',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xffa4faff),
                                  letterSpacing: 3,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  if (showPill)
                    Positioned(
                      top: 24,
                      left: 6,
                      child: Material(
                        color: const Color(0x880a1025),
                        shape: const StadiumBorder(
                          side: BorderSide(color: Color(0x665fefff)),
                        ),
                        child: Flex(
                          direction: Axis.vertical,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: '收起到聊天',
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(
                                Icons.keyboard_arrow_down_rounded,
                                color: Color(0xff7ef4ff),
                                size: 20,
                              ),
                              onPressed: () => Navigator.maybePop(context),
                            ),
                            ValueListenableBuilder<int?>(
                              valueListenable: runtime.settledRun,
                              builder: (c, stamp, _) => stamp == null
                                  ? const SizedBox.shrink()
                                  : IconButton(
                                      tooltip: '分享战绩到星广场',
                                      icon: const Icon(Icons.ios_share_rounded),
                                      color: ShopSkin.of(c).spec.highlight,
                                      onPressed: () =>
                                          shareHunterRun(c, expected: stamp),
                                    ),
                            ),
                            IconButton(
                              tooltip: '退出消灭 BUG',
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(
                                Icons.close_rounded,
                                color: Color(0xffff8aa8),
                                size: 18,
                              ),
                              onPressed: leave,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          );
        },
      );
    }
    if (!arena) return web;
    return Stack(
      fit: StackFit.expand,
      children: [
        web,
        ArenaMenu(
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
      final bugHunter = game.id == 'bug_hunter';
      final immersive = arena || bugHunter;
      final sideDock =
          game.landscape &&
          MediaQuery.orientationOf(context) == Orientation.landscape;
      final screen = MediaQuery.sizeOf(context);
      final insets = MediaQuery.viewPaddingOf(context);
      final edgeToEdge =
          bugHunter &&
          sideDock &&
          (screen.width - screen.height * 16 / 9) / 2 >= insets.horizontal / 2;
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
              backgroundColor: immersive
                  ? const Color(0xff0b1228)
                  : const Color(0xff102921),
              resizeToAvoidBottomInset: !sideDock,
              body: SafeArea(
                left: !edgeToEdge,
                right: !edgeToEdge,
                bottom: !edgeToEdge,
                top: !edgeToEdge,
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
                          if (!immersive && room != null && room.hasBoard)
                            OpponentStrip(room: room, onChat: chat),
                          if (arena && !board && !waiting)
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
                              child: arena
                                  ? ArenaPick(
                                      key: ValueKey(room!.id),
                                      room: room,
                                      owner: s.owner,
                                      command: s.command,
                                      busy: s.sending,
                                      onInvite: pick,
                                      onChat: chat,
                                      onHistory: history,
                                      onLeave: leave,
                                    )
                                  : _Lobby(room: room!, pick: pick),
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
                    if (!immersive)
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
  final GameRoom room;
  final VoidCallback pick;
  const _Lobby({required this.room, required this.pick});
  @override
  Widget build(BuildContext context) {
    final invite = room.invite, s = GameSession.current;
    final ready = room.players.any(
      (p) => p['user'] == s.owner && p['ready'] == true,
    );
    final heading = <Widget>[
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

class _GameLeaveDialog extends StatelessWidget {
  const _GameLeaveDialog({
    required this.title,
    required this.body,
    required this.stayLabel,
    required this.exitLabel,
    required this.accent,
  });

  final String title;
  final String body;
  final String stayLabel;
  final String exitLabel;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final screenH = MediaQuery.sizeOf(context).height;
    final compact = screenH < 460;
    return AppDialog.frame(
      maxWidth: 420,
      insetPadding: EdgeInsets.symmetric(
        horizontal: 24,
        vertical: compact ? 14 : 24,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xff141c3c), Color(0xff0c1026)],
            ),
            border: Border.all(
              color: accent.withValues(alpha: 0.48),
              width: 1.3,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.58),
                blurRadius: 28,
                offset: const Offset(0, 12),
              ),
              BoxShadow(
                color: accent.withValues(alpha: 0.16),
                blurRadius: 20,
                spreadRadius: -2,
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              22,
              compact ? 18 : 22,
              22,
              compact ? 16 : 20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Color(0xfff4f8ff),
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  body,
                  style: const TextStyle(
                    color: Color(0xffa9bce0),
                    fontSize: 14,
                    height: 1.45,
                  ),
                ),
                SizedBox(height: compact ? 14 : 18),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: const Color(0xff091326),
                    minimumSize: Size.fromHeight(compact ? 42 : 46),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  onPressed: () => Navigator.pop(context, 'stay'),
                  child: Text(stayLabel),
                ),
                SizedBox(height: compact ? 8 : 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xffd7e5ff),
                          side: const BorderSide(color: Color(0x4d7fa4df)),
                          backgroundColor: const Color(0x1f7fa4df),
                          minimumSize: Size.fromHeight(compact ? 40 : 44),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onPressed: () => Navigator.pop(context, 'minimize'),
                        child: const Text('收起到悬浮窗'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xffff8ca6),
                          side: const BorderSide(color: Color(0x66ff537c)),
                          backgroundColor: const Color(0x1fff537c),
                          minimumSize: Size.fromHeight(compact ? 40 : 44),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onPressed: () => Navigator.pop(context, 'exit'),
                        child: Text(exitLabel),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

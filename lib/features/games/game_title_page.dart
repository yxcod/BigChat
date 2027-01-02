import '../square/square.dart' show HubDirectory;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../star_shop/skin.dart';
import 'game_room.dart';
import 'bug_hunter_cover.dart';
import 'game_icon.dart';
import 'game_history_dialog.dart';
import 'game_landscape.dart';

const _ink = Color(0xff17382f);
const _ivory = Color(0xfffff3d5);
const _brass = Color(0xffd5b882);

/// Entry scene for a built-in game. The board engine starts only after a mode is chosen.
class GameTitlePage extends StatefulWidget {
  const GameTitlePage({required this.game, required this.onPlay, super.key});

  final BuiltInGame game;
  final Future<void> Function(BuildContext, String) onPlay;

  @override
  State<GameTitlePage> createState() => _GameTitlePageState();
}

class _GameTitlePageState extends State<GameTitlePage> {
  String? _opening;

  @override
  void initState() {
    super.initState();
    TapSparkles.pushSuppress();
  }

  @override
  void dispose() {
    TapSparkles.popSuppress();
    super.dispose();
  }

  Future<void> _play(String mode) async {
    if (_opening != null) return;
    setState(() => _opening = mode);
    try {
      await widget.onPlay(context, mode);
    } finally {
      if (mounted) setState(() => _opening = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.game.id == 'bug_hunter') {
      return GameLandscape(child: _bugHunterTitle());
    }
    if (widget.game.id == 'arena') {
      return GameLandscape(child: _arenaTitle());
    }
    if (widget.game.id == 'mahjong') {
      return GameLandscape(child: _mahjongTitle());
    }
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: _ink,
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(.15, -.35),
              radius: 1.05,
              colors: [Color(0xff365747), Color(0xff142f29), Color(0xff0d231f)],
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) {
                      return SingleChildScrollView(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(minHeight: box.maxHeight),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 520),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  24,
                                  12,
                                  24,
                                  24,
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Semantics(
                                      header: true,
                                      child: Text(
                                        widget.game.name,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          color: _ivory,
                                          fontFamilyFallback: [
                                            'Songti SC',
                                            'Noto Serif CJK SC',
                                            'serif',
                                          ],
                                          fontSize: 48,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 6,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      widget.game.id == 'xiangqi'
                                          ? '楚河汉界 · 红方先行'
                                          : '黑先白后 · 连成五子获胜',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: _brass,
                                        fontSize: 14,
                                        letterSpacing: 1.4,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    SizedBox(
                                      height: (box.maxHeight * .38).clamp(
                                        125.0,
                                        290.0,
                                      ),
                                      child: widget.game.id == 'xiangqi'
                                          ? const FittedBox(
                                              fit: BoxFit.contain,
                                              child: SizedBox(
                                                width: 230,
                                                height: 140,
                                                child: Stack(
                                                  children: [
                                                    Positioned(
                                                      left: 18,
                                                      top: 2,
                                                      child: XiangqiToken(
                                                        size: 99,
                                                        label: '將',
                                                        red: false,
                                                      ),
                                                    ),
                                                    Positioned(
                                                      right: 16,
                                                      bottom: 4,
                                                      child: XiangqiToken(
                                                        size: 112,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            )
                                          : const FittedBox(
                                              fit: BoxFit.contain,
                                              child: SizedBox(
                                                width: 360,
                                                height: 242,
                                                child: CustomPaint(
                                                  painter: _BoardIllustration(),
                                                ),
                                              ),
                                            ),
                                    ),
                                    const SizedBox(height: 16),
                                    _ModeButton(
                                      title: '单人游戏',
                                      subtitle: widget.game.id == 'gomoku'
                                          ? '执黑先行，与电脑对弈'
                                          : '执红先行，与电脑对弈',
                                      icon: Icons.person_outline_rounded,
                                      light: true,
                                      busy: _opening == 'solo',
                                      onTap: _opening == null
                                          ? () => _play('solo')
                                          : null,
                                    ),
                                    const SizedBox(height: 12),
                                    _ModeButton(
                                      title: '多人游戏',
                                      subtitle: '邀请好友，在线对战',
                                      icon: Icons.groups_2_outlined,
                                      light: false,
                                      busy: _opening == 'online',
                                      onTap: _opening == null
                                          ? () => _play('online')
                                          : null,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _titleActions(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _titleActions() => Wrap(
    alignment: WrapAlignment.center,
    spacing: 10,
    children: [
      TextButton.icon(
        onPressed: () => Navigator.maybePop(context),
        icon: const Icon(Icons.arrow_back_rounded, size: 18),
        label: const Text('返回游戏列表'),
        style: TextButton.styleFrom(foregroundColor: _ivory),
      ),
      TextButton.icon(
        onPressed: _opening == null
            ? () => showGameHistory(context, widget.game)
            : null,
        icon: const Icon(Icons.history_rounded, size: 19),
        label: const Text('对战记录'),
        style: TextButton.styleFrom(foregroundColor: _brass),
      ),
    ],
  );

  Widget _bugHunterTitle() => Stack(
    fit: StackFit.expand,
    children: [
      BugHunterCover(onEnter: _opening == null ? () => _play('solo') : null),
      Positioned(
        top: 8,
        right: 10,
        child: SafeArea(
          child: FilledButton.tonalIcon(
            icon: const Icon(Icons.hub_rounded),
            label: const Text('玩家社区'),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const HubDirectory(game: true)),
            ),
          ),
        ),
      ),
    ],
  );

  Widget _arenaTitle() {
    Widget mode(String key, String title, List<Color> colors, IconData icon) =>
        Container(
          width: 212,
          height: 50,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: _opening == null
                  ? colors
                  : colors.map((c) => c.withValues(alpha: 0.55)).toList(),
            ),
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.42),
              width: 1.1,
            ),
            boxShadow: [
              BoxShadow(
                color: colors.first.withValues(alpha: 0.48),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(15),
              onTap: _opening == null ? () => _play(key) : null,
              child: Center(
                child: _opening == key
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon, color: Colors.white, size: 19),
                          const SizedBox(width: 8),
                          Text(
                            title,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 16.5,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xff080d21),
        body: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset('assets/games/arena/cover.webp', fit: BoxFit.cover),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Color(0x0004081b),
                    Color(0x8804081b),
                    Color(0x8804081b),
                    Color(0x0004081b),
                  ],
                  stops: [0, .34, .66, 1],
                ),
              ),
            ),
            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        widget.game.name,
                        style: const TextStyle(
                          color: Color(0xffffefbd),
                          fontSize: 39,
                          letterSpacing: 3,
                          fontStyle: FontStyle.italic,
                          fontWeight: FontWeight.w900,
                          shadows: [
                            Shadow(
                              color: Color(0xffa3341e),
                              offset: Offset(0, 3),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      mode('solo', '人机对战', const [
                        Color(0xFFEA580C),
                        Color(0xFFB91C1C),
                      ], Icons.sports_martial_arts_rounded),
                      const SizedBox(height: 12),
                      mode('online', '联网对战', const [
                        Color(0xFF38BDF8),
                        Color(0xFF4F46E5),
                      ], Icons.bolt_rounded),
                      const SizedBox(height: 6),
                      _titleActions(),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _mahjongTitle() {
    final wide = MediaQuery.orientationOf(context) == Orientation.landscape;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xff002928),
        body: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              'assets/games/mahjong/moon.webp',
              fit: BoxFit.cover,
              alignment: wide
                  ? const Alignment(0, -.48)
                  : const Alignment(0, -.65),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: wide ? Alignment.centerLeft : Alignment.topCenter,
                  end: wide ? Alignment.centerRight : Alignment.bottomCenter,
                  stops: const [0, .36, .72, 1],
                  colors: const [
                    Color(0x18001823),
                    Colors.transparent,
                    Color(0xde002725),
                    Color(0xfa001b1c),
                  ],
                ),
              ),
            ),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, box) {
                  final compact = wide && box.maxHeight < 380;
                  return Align(
                    alignment: wide
                        ? Alignment.centerRight
                        : Alignment.bottomCenter,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: wide ? 356 : 420),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(26, 12, 26, 8),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                widget.game.name,
                                style: TextStyle(
                                  fontFamily: 'Kaiti SC',
                                  fontSize: compact ? 38 : 55,
                                  letterSpacing: 7,
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xffffe5a4),
                                  shadows: const [
                                    Shadow(
                                      offset: Offset(0, 3),
                                      color: Color(0xff673507),
                                    ),
                                    Shadow(blurRadius: 14, color: Colors.black),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 5),
                            const Text(
                              '四人一桌  ·  经典无花  ·  136 张',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: _ivory,
                                letterSpacing: 1,
                                shadows: [
                                  Shadow(blurRadius: 4, color: Colors.black),
                                ],
                              ),
                            ),
                            SizedBox(height: compact ? 10 : 22),
                            _ModeButton(
                              compact: compact,
                              title: '单人游戏',
                              subtitle: '三位牌友陪练，随时开局',
                              icon: Icons.person_outline_rounded,
                              light: true,
                              busy: _opening == 'solo',
                              onTap: _opening == null
                                  ? () => _play('solo')
                                  : null,
                            ),
                            SizedBox(height: compact ? 8 : 12),
                            _ModeButton(
                              compact: compact,
                              title: '多人游戏',
                              subtitle: '邀请好友，四人同桌',
                              icon: Icons.groups_2_outlined,
                              light: false,
                              busy: _opening == 'online',
                              onTap: _opening == null
                                  ? () => _play('online')
                                  : null,
                            ),
                            TextButton.icon(
                              onPressed: () => Navigator.maybePop(context),
                              icon: const Icon(
                                Icons.arrow_back_rounded,
                                size: 18,
                              ),
                              label: const Text('返回游戏列表'),
                              style: TextButton.styleFrom(
                                foregroundColor: _ivory,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModeButton extends StatelessWidget {
  final bool compact;
  const _ModeButton({
    this.compact = false,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.light,
    required this.busy,
    required this.onTap,
  });
  final String title, subtitle;
  final IconData icon;
  final bool light, busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = light ? _ink : _ivory;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(
        color: light ? const Color(0xffe1c48e) : const Color(0xff8e9671),
      ),
    );
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: Material(
        color: light ? const Color(0xfff5e4c0) : const Color(0xff254639),
        elevation: light ? 4 : 1,
        shadowColor: Colors.black54,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 18,
              vertical: compact ? 6 : 15,
            ),
            child: Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: light
                        ? const Color(0xffe5d2aa)
                        : const Color(0xff335545),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Icon(icon, color: foreground, size: 25),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: foreground,
                          fontSize: 21,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        style: TextStyle(
                          color: light
                              ? const Color(0xff4c5845)
                              : const Color(0xffd0d9c3),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (busy)
                  SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: foreground,
                    ),
                  )
                else
                  Icon(Icons.chevron_right_rounded, color: foreground),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BoardIllustration extends CustomPainter {
  const _BoardIllustration();
  // Project board coordinates onto the same two axes for the wood and stones.
  Offset _at(double x, double y) =>
      Offset(160 + x * 12 - y * 9, 13 + x * 4.2 + y * 7.2);
  Path _face(List<Offset> points) => Path()..addPolygon(points, true);

  @override
  void paint(Canvas canvas, Size size) {
    final top = [_at(0, 0), _at(16, 0), _at(16, 16), _at(0, 16)];
    final surface = _face(top);
    const depth = Offset(0, 9);
    canvas.drawShadow(surface.shift(depth), Colors.black, 13, true);
    final brush = Paint();
    for (final side in [1, 2]) {
      final a = top[side], b = top[side + 1];
      canvas.drawPath(
        _face([a, b, b + depth, a + depth]),
        brush
          ..color = side == 1
              ? const Color(0xff936338)
              : const Color(0xffb58350),
      );
    }
    canvas.drawPath(
      surface,
      brush
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xfff8e2aa), Color(0xffdfb578), Color(0xffcb9b60)],
        ).createShader(surface.getBounds()),
    );
    brush.shader = null;
    brush.strokeWidth = .85;
    brush.color = const Color(0xff8f714a);
    for (int i = 1; i <= 15; i++) {
      final n = i.toDouble();
      canvas.drawLine(_at(n, 1), _at(n, 15), brush);
      canvas.drawLine(_at(1, n), _at(15, n), brush);
    }
    for (final n in [4.0, 8.0, 12.0]) {
      for (final m in [4.0, 8.0, 12.0]) {
        canvas.drawOval(
          Rect.fromCenter(center: _at(n, m), width: 3.3, height: 2.1),
          brush,
        );
      }
    }
    const stones = [
      (7, 6, false),
      (8, 6, true),
      (6, 7, false),
      (7, 7, true),
      (8, 7, false),
      (9, 7, true),
      (7, 8, true),
      (8, 8, false),
      (9, 9, false),
    ];
    for (final (x, y, white) in stones) {
      final center = _at(x.toDouble(), y.toDouble());
      final oval = Rect.fromCenter(
        center: center - const Offset(0, 2),
        width: 13.8,
        height: 10.3,
      );
      canvas.drawOval(
        oval.shift(const Offset(1.4, 2.4)),
        brush..color = const Color(0x8057422a),
      );
      final colors = white
          ? const [Color(0xfffffcf1), Color(0xffeae3cc), Color(0xffb1a78e)]
          : const [Color(0xff6a7467), Color(0xff303a34), Color(0xff17211d)];
      brush
        ..color = Colors.white
        ..shader = RadialGradient(
          center: const Alignment(-.4, -.55),
          radius: .95,
          colors: colors,
        ).createShader(oval);
      canvas.drawOval(oval, brush);
      brush.shader = null;
    }
  }

  @override
  bool shouldRepaint(_BoardIllustration oldDelegate) => false;
}

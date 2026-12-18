import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'game_room.dart';
import 'game_session.dart';
import 'room_chat.dart';

const _art = 'assets/games/arena/';
const _gold = Color(0xffffd582);
const _ice = Color(0xff93f4ff);
const _ink = Color(0xff071023);
final _heroes = ArenaFighter.playable;

extension on ArenaFighter {
  String get role => switch (this) {
    ArenaFighter.blaze => '强攻',
    ArenaFighter.frost => '控场',
    ArenaFighter.crag => '重装',
    ArenaFighter.jade => '疾速',
    ArenaFighter.volt => '爆发',
    ArenaFighter.monk => '化劲',
    ArenaFighter.petal => '牵制',
    ArenaFighter.mengli => '远程',
    ArenaFighter.shen => '醉剑',
    ArenaFighter.ling => '腿法',
    ArenaFighter.qian => '傀儡师',
  };
  Color get tint => const [
    Color(0xffff7744),
    Color(0xff4fdcff),
    Color(0xffffba45),
    Color(0xff48edac),
    Color(0xffc081ff),
    Color(0xffffc664),
    Color(0xffff82b7),
    Color(0xffffae65),
    Color(0xff72f9e1),
    Color(0xffff6784),
    Color(0xff6bfbe2),
  ][index];
}

/// A local tap previews immediately. Only room snapshots can confirm locks,
/// change the opponent or enter the match.
class ArenaPick extends StatefulWidget {
  const ArenaPick({
    super.key,
    required this.room,
    required this.owner,
    required this.command,
    required this.busy,
    required this.onInvite,
    required this.onHistory,
    required this.onChat,
    required this.onLeave,
  });
  final GameRoom room;
  final String owner;
  final bool busy;
  final Future<bool> Function(String, GameData) command;
  final VoidCallback onInvite, onHistory, onChat, onLeave;
  @override
  State<ArenaPick> createState() => _ArenaPickState();
}

class _ArenaPickState extends State<ArenaPick> {
  ArenaFighter? _preview;
  bool _flushing = false, _locking = false;
  Map? get _me =>
      widget.room.players.where((p) => p['user'] == widget.owner).firstOrNull;
  Map? get _other =>
      widget.room.players.where((p) => p['user'] != widget.owner).firstOrNull;
  bool get _locked => _me?['ready'] == true;
  ArenaFighter get _mine => ArenaFighter.byId(_me?['fighter']) ?? _heroes.first;
  bool get _canChoose =>
      _me != null &&
      !_locked &&
      !_locking &&
      (!widget.busy || _flushing) &&
      widget.room.pickRemainingMs != 0;

  // Serialize room commands and coalesce rapid taps. On a legacy server
  // the last preview must arrive before ready, which lacks atomic selection.
  Future<void> _choose(ArenaFighter fighter, {bool lock = false}) async {
    if (!_canChoose) return;
    setState(() {
      _preview = fighter;
      _locking = lock;
    });
    if (_flushing) return;
    _flushing = true;
    var acknowledged = _mine;
    try {
      while (mounted && !_locked && widget.room.pickRemainingMs != 0) {
        final next = _preview!;
        final confirm =
            _locking &&
            (widget.room.pickRemainingMs != null || next == acknowledged);
        final ok = await widget.command(confirm ? 'ready' : 'fighter', {
          'fighter': next.index,
          if (confirm) 'rulesVersion': 2,
        });
        if (!mounted || !ok || confirm || (next == _preview && !_locking)) {
          break;
        }
        acknowledged = next;
      }
    } finally {
      if (mounted) {
        setState(() {
          _preview = null;
          _locking = false;
          _flushing = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final other = _other;
    final rival = ArenaFighter.byId(other?['fighter']) ?? ArenaFighter.frost;
    final mine = _locked ? _mine : _preview ?? _mine;
    final timed = widget.room.pickRemainingMs != null;
    final hint = other == null
        ? '好友加入后开始 60 秒选人'
        : _locked
        ? '已锁定${mine.title}，等待对方确认'
        : timed
        ? '双方锁定后立即开战  ·  倒计时结束自动锁定当前英雄'
        : '双方锁定后立即开战';
    return MediaQuery.withNoTextScaling(
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth, h = box.maxHeight;
          final scale = math.min(w / 850, h / 390);
          final footer = (h * .105).clamp(32.0, 46.0);
          final deck = math.min(h * .35, w * .188);
          final top = h - footer - deck;
          final buttonWidth = w * .156;
          final session = GameSession.current;
          Widget tool(
            String label,
            IconData icon,
            VoidCallback tap, {
            bool badge = false,
          }) => TextButton.icon(
            onPressed: tap,
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xffe2e8f8),
              padding: EdgeInsets.symmetric(horizontal: 6 * scale),
              minimumSize: Size(38 * scale, footer),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            icon: Badge(
              isLabelVisible: badge,
              child: Icon(icon, size: 17 * scale),
            ),
            label: Text(label, style: TextStyle(fontSize: 13 * scale)),
          );
          return Stack(
            fit: StackFit.expand,
            children: [
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Color(0xff311a21),
                      Color(0xff090f1e),
                      Color(0xff090f1e),
                      Color(0xff0e2647),
                    ],
                    stops: [0, .43, .57, 1],
                  ),
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: top,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _Portrait(mine, false),
                        if (other != null)
                          _Portrait(rival, true)
                        else
                          Expanded(
                            child: Image.asset(
                              '${_art}stage.webp',
                              fit: BoxFit.cover,
                              opacity: const AlwaysStoppedAnimation(.25),
                            ),
                          ),
                      ],
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.transparent,
                            _ink,
                            _ink,
                            Colors.transparent,
                          ],
                          stops: [.32, .475, .525, .68],
                        ),
                      ),
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0xed040916),
                            Colors.transparent,
                            Colors.transparent,
                            Color(0xef020615),
                          ],
                          stops: [0, .31, .67, 1],
                        ),
                      ),
                    ),
                    if (!MediaQuery.disableAnimationsOf(context))
                      _Sparks(
                        key: ValueKey((mine, rival, _locked, other?['ready'])),
                      ),
                    Positioned(
                      top: 0,
                      left: w * .024,
                      right: w * .024,
                      height: top * .185,
                      child: Row(
                        children: [
                          Expanded(
                            child: _Player(widget.owner, false, _locked, scale),
                          ),
                          Text(
                            '选择英雄',
                            style: TextStyle(
                              fontSize: 17 * scale,
                              letterSpacing: 2 * scale,
                              color: const Color(0xfffff2db),
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Expanded(
                            child: _Player(
                              other?['user'],
                              true,
                              other?['ready'] == true,
                              scale,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      top: top * .19,
                      left: 0,
                      right: 0,
                      height: top * .25,
                      child: Center(
                        child: timed
                            ? _Clock(widget.room)
                            : Text(
                                other == null ? '等待对手' : '双方选人中',
                                style: TextStyle(
                                  fontSize: 15 * scale,
                                  color: _gold,
                                ),
                              ),
                      ),
                    ),
                    Positioned(
                      top: top * .45,
                      left: w * .38,
                      width: w * .24,
                      height: top * .46,
                      child: TweenAnimationBuilder<double>(
                        key: ValueKey((mine, rival, _locked, other?['ready'])),
                        tween: Tween(begin: 1.24, end: 1),
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 460),
                        curve: Curves.easeOutBack,
                        builder: (_, zoom, child) =>
                            Transform.scale(scale: zoom, child: child),
                        child: Image.asset(
                          '${_art}pk.webp',
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: top * .055,
                      left: w * .033,
                      right: w * .033,
                      child: Row(
                        children: [
                          SizedBox(
                            width: w * .37,
                            child: FittedBox(
                              alignment: Alignment.centerLeft,
                              fit: BoxFit.scaleDown,
                              child: _FighterTitle(mine, false, scale),
                            ),
                          ),
                          const Spacer(),
                          if (other != null)
                            SizedBox(
                              width: w * .37,
                              child: FittedBox(
                                alignment: Alignment.centerRight,
                                fit: BoxFit.scaleDown,
                                child: _FighterTitle(rival, true, scale),
                              ),
                            )
                          else
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: FilledButton.icon(
                                  onPressed: widget.onInvite,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: _ice,
                                    foregroundColor: _ink,
                                  ),
                                  icon: const Icon(
                                    Icons.person_add_alt_1_rounded,
                                  ),
                                  label: const Text('邀请好友或群聊'),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: top,
                height: 1.5,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Color(0xffff7144),
                        Colors.transparent,
                        Color(0xff42caff),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: w * .02,
                right: w * .02,
                top: top,
                height: deck,
                child: Row(
                  children: [
                    _Roster(
                      widget.room.data['arenaMusic'] == 2,
                      widget.room.data['arenaShen'] == 2,
                      widget.room.data['arenaLing'] == 1,
                      widget.room.data['arenaQian'] == 1,
                      mine,
                      false,
                      _locked,
                      scale,
                      _canChoose ? (hero) => _choose(hero) : null,
                    ),
                    SizedBox(width: w * .014),
                    SizedBox(
                      width: buttonWidth,
                      height: math.min(deck * .68, w * .061),
                      child: _LockButton(
                        locked: _locked,
                        locking: _locking,
                        onTap: _canChoose
                            ? () => _choose(_preview ?? _mine, lock: true)
                            : null,
                        scale: scale,
                      ),
                    ),
                    SizedBox(width: w * .014),
                    _Roster(
                      widget.room.data['arenaMusic'] == 2,
                      widget.room.data['arenaShen'] == 2,
                      widget.room.data['arenaLing'] == 1,
                      widget.room.data['arenaQian'] == 1,
                      other == null ? null : rival,
                      true,
                      other?['ready'] == true,
                      scale,
                      null,
                    ),
                  ],
                ),
              ),
              Positioned(
                bottom: 0,
                left: w * .02,
                right: w * .02,
                height: footer,
                child: Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        alignment: Alignment.centerLeft,
                        fit: BoxFit.scaleDown,
                        child: Row(
                          children: [
                            tool('战绩', Icons.history_rounded, widget.onHistory),
                            tool(
                              '聊天',
                              Icons.forum_outlined,
                              widget.onChat,
                              badge: session.unread,
                            ),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(
                      width: w * .48,
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            hint,
                            style: TextStyle(
                              fontSize: 13 * scale,
                              color: const Color(0xffc8cfe0),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: tool('离场', Icons.logout_rounded, widget.onLeave),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Portrait extends StatelessWidget {
  const _Portrait(this.hero, this.right);
  final ArenaFighter hero;
  final bool right;

  @override
  Widget build(BuildContext context) => Expanded(
    child: ClipRect(
      child: Transform.flip(
        flipX: right,
        child: TweenAnimationBuilder<double>(
          key: ValueKey(hero),
          tween: Tween(begin: 1.075, end: 1),
          curve: Curves.easeOutCubic,
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 400),
          builder: (_, zoom, child) =>
              Transform.scale(scale: zoom, child: child),
          child: Image.asset(
            '${_art}pick_${hero.name}.webp',
            fit: BoxFit.cover,
            alignment: const Alignment(0, -.66),
            excludeFromSemantics: true,
          ),
        ),
      ),
    ),
  );
}

// A finite burst on each pick or lock. No idle ticker competes with the match.
class _Sparks extends StatefulWidget {
  const _Sparks({required super.key});
  @override
  State<_Sparks> createState() => _SparksState();
}

class _SparksState extends State<_Sparks> with SingleTickerProviderStateMixin {
  late final _burst = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1350),
  )..forward();
  @override
  void dispose() {
    _burst.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(child: CustomPaint(painter: _SparksPainter(_burst))),
  );
}

class _SparksPainter extends CustomPainter {
  _SparksPainter(this.progress) : super(repaint: progress);
  final Animation<double> progress;

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    if (t >= 1) return;
    final center = Offset(size.width * .5, size.height * .66);
    final line = Paint()..strokeCap = StrokeCap.round;
    final r = size.height * .2;
    for (int i = 0; i < 40; i++) {
      final sign = i.isEven ? 1 : -1;
      final v = (t * 1.3 - (i % 7) * .05).clamp(0.0, 1.0);
      final d = 1 - (1 - v) * (1 - v);
      final origin = center + Offset(sign * r * .8, 0);
      final tip =
          origin +
          Offset(
            sign * d * size.width * (.18 + .30 * ((i * 37) % 13) / 13),
            r * (math.sin(i * 3.73) * d * 2.4 - v * v * 2.2),
          );
      line
        ..strokeWidth = .7 + i % 3 * .45
        ..color = (i.isEven ? _ice : _gold).withValues(
          alpha: math.sin(math.pi * v) * .94,
        );
      canvas.drawLine(tip, Offset.lerp(tip, origin, .09)!, line);
    }
    if (t < .55) {
      final v = t / .55;
      line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 * (1 - v)
        ..color = _gold.withValues(alpha: (1 - v) * .65);
      canvas.drawCircle(center, r * (.5 + v * 1.05), line);
    }
  }

  @override
  bool shouldRepaint(_SparksPainter old) => old.progress != progress;
}

class _Player extends StatelessWidget {
  const _Player(this.user, this.right, this.locked, this.scale);
  final String? user;
  final bool right, locked;
  final double scale;
  @override
  Widget build(BuildContext context) {
    final tint = right ? _ice : _gold;
    final id = user;
    return Row(
      textDirection: right ? TextDirection.rtl : TextDirection.ltr,
      children: [
        if (id != null) ...[
          SizedBox.square(
            dimension: 30 * scale,
            child: FittedBox(child: PlayerAvatar(id)),
          ),
          SizedBox(width: 7 * scale),
          Flexible(
            child: Text(
              GameSession.current.profile(id).name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 16 * scale,
                color: Colors.white,
              ),
            ),
          ),
          SizedBox(width: 9 * scale),
        ],
        Container(
          padding: EdgeInsets.symmetric(
            horizontal: 8 * scale,
            vertical: 2 * scale,
          ),
          decoration: BoxDecoration(
            color: locked ? tint : _ink.withValues(alpha: .8),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: tint.withValues(alpha: .7)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                locked ? Icons.lock_rounded : Icons.circle,
                size: (locked ? 12 : 6) * scale,
                color: locked ? _ink : tint,
              ),
              SizedBox(width: 4 * scale),
              Text(
                id == null
                    ? '等待加入'
                    : locked
                    ? '已锁定'
                    : '选择中',
                style: TextStyle(
                  fontSize: 13 * scale,
                  fontWeight: FontWeight.w700,
                  color: locked ? _ink : tint,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FighterTitle extends StatelessWidget {
  const _FighterTitle(this.hero, this.right, this.scale);
  final ArenaFighter hero;
  final bool right;
  final double scale;
  @override
  Widget build(BuildContext context) {
    final tint = right ? _ice : _gold;
    return Row(
      textDirection: right ? TextDirection.rtl : TextDirection.ltr,
      children: [
        Text(
          hero.title,
          style: TextStyle(
            fontSize: 34 * scale,
            height: 1.15,
            fontStyle: FontStyle.italic,
            fontWeight: FontWeight.w900,
            color: right ? const Color(0xffedfcff) : const Color(0xfffff7df),
            shadows: const [
              Shadow(color: Colors.black, blurRadius: 6, offset: Offset(0, 2)),
            ],
          ),
        ),
        SizedBox(width: 11 * scale),
        Container(
          padding: EdgeInsets.symmetric(
            horizontal: 7 * scale,
            vertical: 2 * scale,
          ),
          decoration: BoxDecoration(
            color: _ink.withValues(alpha: .74),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: tint),
          ),
          child: Text(
            hero.role,
            style: TextStyle(
              fontSize: 13 * scale,
              color: tint,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        SizedBox(width: 9 * scale),
        Text(
          hero.style,
          style: TextStyle(
            fontSize: 13 * scale,
            color: Colors.white,
            fontWeight: FontWeight.w600,
            shadows: const [Shadow(blurRadius: 4, color: Colors.black)],
          ),
        ),
      ],
    );
  }
}

class _Roster extends StatelessWidget {
  final bool music, shen, ling, qian;
  const _Roster(
    this.music,
    this.shen,
    this.ling,
    this.qian,
    this.current,
    this.right,
    this.locked,
    this.scale,
    this.onPick,
  );
  final ArenaFighter? current;
  final bool right, locked;
  final double scale;
  final ValueChanged<ArenaFighter>? onPick;
  @override
  Widget build(BuildContext context) {
    final available = _heroes
        .where(
          (hero) =>
              (music || hero != ArenaFighter.mengli) &&
              (shen || hero != ArenaFighter.shen) &&
              (ling || hero != ArenaFighter.ling) &&
              (qian || hero != ArenaFighter.qian),
        )
        .toList();
    final cols = (available.length + 1) ~/ 2;
    return Expanded(
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 4 * scale),
        child: Column(
          children: [
            for (int row = 0; row < 2; row++)
              Expanded(
                child: Row(
                  children: [
                    for (int col = 0; col < cols; col++)
                      Expanded(
                        child: row * cols + col < available.length
                            ? _tile(available[row * cols + col])
                            : const SizedBox.shrink(),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _tile(ArenaFighter hero) {
    final selected = hero == current;
    final tint = right ? _ice : _gold;
    final glow = right ? const Color(0xff22aaff) : const Color(0xffff651b);
    return Semantics(
      label: '${right ? "对方" : "我方"}${hero.title}',
      selected: selected,
      button: !right,
      enabled: onPick != null,
      child: GestureDetector(
        key: ValueKey('pick-${right ? "peer" : "me"}-${hero.index}'),
        behavior: HitTestBehavior.opaque,
        onTap: onPick == null ? null : () => onPick!(hero),
        child: ExcludeSemantics(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            margin: EdgeInsets.all(3 * scale),
            clipBehavior: Clip.antiAlias,
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6 * scale),
              border: Border.all(
                color: selected ? tint : Colors.white38,
                width: selected ? 2 * scale : .7,
              ),
            ),
            decoration: BoxDecoration(
              color: hero.tint.withValues(alpha: .23),
              borderRadius: BorderRadius.circular(6 * scale),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: glow.withValues(alpha: .82),
                        blurRadius: 9 * scale,
                      ),
                    ]
                  : [],
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Transform.flip(
                  flipX: right,
                  child: Image.asset(
                    '${_art}face_${hero.name}.webp',
                    fit: BoxFit.cover,
                    alignment: const Alignment(0, -.64),
                  ),
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Color(0xf5020719)],
                      stops: [.45, 1],
                    ),
                  ),
                ),
                Positioned(
                  bottom: 2.5 * scale,
                  left: 2,
                  right: 2,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      hero.title,
                      maxLines: 1,
                      style: TextStyle(
                        color: selected ? tint : Colors.white,
                        fontSize: 13 * scale,
                        height: 1.25,
                        fontWeight: FontWeight.w800,
                        shadows: const [
                          Shadow(color: Colors.black, blurRadius: 4),
                        ],
                      ),
                    ),
                  ),
                ),
                if (selected && locked)
                  Align(
                    alignment: Alignment.topRight,
                    child: ColoredBox(
                      color: tint,
                      child: Icon(
                        Icons.check_rounded,
                        size: 15 * scale,
                        color: _ink,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LockButton extends StatelessWidget {
  const _LockButton({
    required this.locked,
    required this.locking,
    required this.onTap,
    required this.scale,
  });
  final bool locked, locking;
  final double scale;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final ink = onTap == null ? _gold : const Color(0xff532303);
    return Transform(
      transform: Matrix4.skewX(-.13),
      alignment: Alignment.center,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xff34251b),
          border: Border.all(width: 1.5, color: _gold),
          gradient: onTap == null
              ? null
              : const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xffffe599), Color(0xffffac36)],
                ),
        ),
        child: TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(padding: EdgeInsets.zero),
          child: Transform(
            transform: Matrix4.skewX(.13),
            alignment: Alignment.center,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.lock_outline_rounded, color: ink, size: 18 * scale),
                SizedBox(width: 5 * scale),
                Text(
                  locked
                      ? '已锁定'
                      : locking
                      ? '锁定中'
                      : '锁定英雄',
                  style: TextStyle(
                    color: ink,
                    fontSize: 17 * scale,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// Repaint only the dial once per second. A delayed client never starts a match.
class _Clock extends StatefulWidget {
  const _Clock(this.room);
  final GameRoom room;
  @override
  State<_Clock> createState() => _ClockState();
}

class _ClockState extends State<_Clock> {
  Timer? timer;
  late int seconds;
  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void didUpdateWidget(_Clock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.room != widget.room) _read();
  }

  void _read() {
    timer?.cancel();
    final ms = widget.room.pickRemainingMs ?? 0;
    seconds = (ms + 999) ~/ 1000;
    if (ms > 0) {
      timer = Timer(
        Duration(milliseconds: (ms - 1) % 1000 + 1),
        () => setState(_read),
      );
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tint = seconds <= 10 ? const Color(0xffff6359) : _gold;
    return AspectRatio(
      aspectRatio: 1,
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: _ink,
              shape: BoxShape.circle,
              border: Border.all(color: tint.withValues(alpha: .42)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(4),
            child: CircularProgressIndicator(
              value: seconds / 60,
              color: tint,
              strokeWidth: 2.5,
              backgroundColor: Colors.white12,
            ),
          ),
          FractionallySizedBox(
            widthFactor: .65,
            heightFactor: .72,
            child: FittedBox(
              child: Text(
                '$seconds',
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontStyle: FontStyle.italic,
                  color: seconds <= 10 ? tint : const Color(0xfffff0cd),
                  height: 1,
                  fontSize: 40,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

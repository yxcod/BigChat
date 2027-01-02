part of 'square.dart';

const _heroes = ['小码', '流光', '铁壁', '幽灵', '雷霆', '零号', '赤霄', '霜璃', '帝曜'];
const _levels = ['初见', '新芽', '微光', '新星', '星耀', '星河'];
const _covers = ['晨雾', '极光', '星轨', '远征'];
int _style(Sq a, String key) => a['fx'] == false ? 0 : (a[key] as int? ?? 0);

Widget _signature(BuildContext c, Sq a) {
  final p = _p(c);
  final lv = (a['level'] as int? ?? 1).clamp(1, 6);
  final official = (a['official'] ?? '').toString();
  final suiteId = _authorSuiteId(a);
  return Wrap(
    spacing: 5,
    runSpacing: 4,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      _sqBadge(
        c,
        'Lv.$lv · ${_levels[lv - 1]}',
        color: _sqAccentFg(c),
      ),
      if (suiteId > 0)
        FriendSuiteBadgePill(suiteId: suiteId, isDark: p.isDark),
      if (official.isNotEmpty)
        _sqBadge(
          c,
          '官方 · $official',
          icon: Icons.verified_rounded,
          color: const Color(0xFF0EA5E9),
        ),
    ],
  );
}

/// Full-width panoramic creator banner (Board 4 style) with rich per-cover
/// artwork, suite ambient effects, and a centered overlapping framed avatar.
Widget _banner(BuildContext c, Sq a) {
  final p = _p(c);
  final cover = (a['cover'] as int? ?? 0).clamp(0, 3);
  final suiteId =
      _authorSuiteId(a) > 0 ? _authorSuiteId(a) : ShopSkin.of(c).suite;
  final spec = ShopSkin.suiteSpec(suiteId);
  final accent = _sqAccentFg(c);
  final grad = _sqActionGradient(c);
  final pulse = _SquarePulseScope.maybeOf(c);

  final colors = [
    [
      Color.lerp(p.jadeTileBg, grad.first, p.isDark ? 0.24 : 0.14)!,
      Color.lerp(p.tealTileBg, grad.last, p.isDark ? 0.20 : 0.12)!,
    ],
    [
      const Color(0xFF1E3A8A),
      Color.lerp(grad.first, const Color(0xFF7C3AED), 0.35)!,
      grad.last,
    ],
    [
      const Color(0xFF1E1B4B),
      const Color(0xFF312E81),
      const Color(0xFF0E7490),
    ],
    [
      const Color(0xFF0B1120),
      const Color(0xFF112A3E),
      grad.first.withValues(alpha: 0.72),
    ],
  ][cover];

  const coverHeight = 114.0;
  const avatarOverlap = 34.0;

  return SizedBox(
    width: double.infinity,
    height: coverHeight + avatarOverlap,
    child: Stack(
      alignment: Alignment.topCenter,
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: coverHeight,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: colors,
                ),
                border: Border.all(
                  color: accent.withValues(alpha: p.isDark ? 0.30 : 0.22),
                ),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (cover == 3)
                    Image.asset(
                      'assets/games/bug_hunter/cover.webp',
                      fit: BoxFit.cover,
                      opacity: const AlwaysStoppedAnimation(0.62),
                    ),
                  CustomPaint(
                    painter: _SqCoverArtPainter(
                      cover: cover,
                      accent: grad.first,
                      accentEnd: grad.last,
                      highlight: spec.highlight,
                      isDark: p.isDark || cover != 0,
                    ),
                  ),
                  if (a['fx'] != false && suiteId > 0)
                    Opacity(
                      opacity: 0.56,
                      child: ShopSuiteAmbientLayer(suite: suiteId),
                    ),
                  if (a['fx'] != false && suiteId > 0)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
                      child: _SuiteShimmerRibbon(
                        suiteId: suiteId,
                        isDark: p.isDark,
                        pulse: pulse,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          bottom: 0,
          child: Container(
            padding: const EdgeInsets.all(3.5),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: p.glassCardBg,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: p.isDark ? 0.34 : 0.12),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: _avatar(c, a, size: 70),
          ),
        ),
      ],
    ),
  );
}

class _EditProfile extends StatefulWidget {
  const _EditProfile(this.author);
  final Sq author;
  @override
  State<_EditProfile> createState() => _EditProfileState();
}

class _EditProfileState extends State<_EditProfile> {
  late final Sq a = {...widget.author};
  bool saving = false;
  @override
  Widget build(BuildContext c) {
    final p = _p(c);
    final grad = _sqActionGradient(c);
    final xp = (a['xp'] as int? ?? 0);
    final next = const [10, 40, 120, 300, 800].where((x) => x > xp).firstOrNull;
    final progress = next == null ? 1.0 : (xp / next).clamp(0.0, 1.0);
    return _SquarePulseScope(
      child: JadeGlassPageScaffold(
        title: '装扮主页',
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
          children: [
            JadeGlassCard(
              radius: 22,
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _banner(c, a),
                  const SizedBox(height: 14),
                  Text(
                    '主页封面风格',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _sqCoverSelector(
                    c,
                    selected: (a['cover'] as int? ?? 0).clamp(0, 3),
                    onSelect: (i) => setState(() => a['cover'] = i),
                  ),
                  const SizedBox(height: 14),
                  _sqGlassBox(
                    c,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    child: TextFormField(
                      initialValue: a['bio'] ?? '',
                      maxLength: 90,
                      minLines: 2,
                      maxLines: 4,
                      style: TextStyle(color: p.textPrimary, height: 1.5),
                      decoration: InputDecoration(
                        labelText: '公开简介',
                        labelStyle: TextStyle(color: p.textSecondary),
                        hintText: '向来访的朋友介绍自己',
                        border: InputBorder.none,
                      ),
                      onChanged: (v) => a['bio'] = v.trim(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeThumbColor: grad.first,
                    title: Text(
                      '展示套装特效',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    subtitle: Text(
                      '在主页、帖子和评论中展示当前装扮',
                      style: TextStyle(color: p.textSecondary, fontSize: 12.5),
                    ),
                    value: a['fx'] != false,
                    onChanged: (v) => setState(() => a['fx'] = v),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            JadeGlassCard(
              radius: 22,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _signature(c, a),
                  const SizedBox(height: 12),
                  _sqProgressBar(c, progress),
                  const SizedBox(height: 8),
                  Text(
                    next == null ? '$xp 成长值 · 已达到最高等级' : '$xp / $next 成长值',
                    style: TextStyle(
                      color: p.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '每篇已公开的原创帖积 3 点，最多计 50 篇。每位给原创帖点赞的其他用户积 5 点，按人去重。根据当前有效内容和点赞重新计算。',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.5,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            JadePrimaryButton(
              gradientColors: grad,
              loading: saving,
              onPressed: saving
                  ? null
                  : () async {
                      setState(() => saving = true);
                      final ok = await _do(c, 'profile', {
                        'bio': a['bio'] ?? '',
                        'cover': a['cover'] ?? 0,
                        'fx': a['fx'] != false,
                      });
                      if (!c.mounted) return;
                      if (ok) {
                        Navigator.pop(c, true);
                      } else {
                        setState(() => saving = false);
                      }
                    },
              child: const Text('保存主页'),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> shareHunterRun(BuildContext c, {int? expected}) async {
  try {
    final data = await _api('lastRun');
    if (!c.mounted) return;
    final run = data['run'] as Sq;
    if (expected != null && run['at'] != expected) {
      _toast(c, '记录已更新，请从发帖页选择最近战绩');
      return;
    }
    await _open(c, SquareComposer(run: run, initial: '', tag: '消灭BUG 游戏战绩'));
  } catch (e) {
    if (c.mounted) _toast(c, e == '内容已删除或暂不可见' ? '暂无已同步的正式战绩' : e);
  }
}

class _RunCard extends StatelessWidget {
  const _RunCard(this.run, {this.preview = false});
  final Sq run;
  final bool preview;

  @override
  Widget build(BuildContext c) {
    final p = _p(c);
    final grad = _sqActionGradient(c);
    final accent = grad.first;
    final hero = run['hero'] as int? ?? -1;
    final known = hero >= 0 && hero < _heroes.length;
    final seconds = run['seconds'] as int;
    final elapsed =
        '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
    final won = run['progress'] == 100 && run['mode'] == 0;
    final darkSurface = p.isDark
        ? [const Color(0xFF0F172A), const Color(0xFF13293D)]
        : [const Color(0xFF0F1E2E), const Color(0xFF173647)];

    Widget statBox(String label, String val, {bool highlight = false}) =>
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              color: Colors.white.withValues(alpha: highlight ? 0.14 : 0.08),
              border: Border.all(
                color: highlight
                    ? accent.withValues(alpha: 0.55)
                    : Colors.white.withValues(alpha: 0.10),
              ),
            ),
            child: Column(
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    val,
                    style: TextStyle(
                      color: highlight ? const Color(0xFF6EE7B7) : Colors.white,
                      fontSize: highlight ? 15 : 13.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.68),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        );

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: accent.withValues(alpha: 0.48), width: 1.2),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: darkSurface,
        ),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: p.isDark ? 0.24 : 0.16),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(19),
        child: Stack(
          children: [
            Positioned.fill(
              child: Opacity(
                opacity: 0.18,
                child: Image.asset(
                  'assets/games/bug_hunter/cover.webp',
                  fit: BoxFit.cover,
                ),
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      const Color(0xFF0F172A).withValues(alpha: 0.20),
                      const Color(0xFF0F172A).withValues(alpha: 0.72),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          gradient: LinearGradient(colors: grad),
                        ),
                        child: Text(
                          '消灭 BUG · 第${run['stage']}关',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          color: (won
                                  ? const Color(0xFF10B981)
                                  : const Color(0xFFF59E0B))
                              .withValues(alpha: 0.24),
                        ),
                        child: Text(
                          won ? '完美通关' : '激战记录',
                          style: TextStyle(
                            color: won
                                ? const Color(0xFF6EE7B7)
                                : const Color(0xFFFCD34D),
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      if (known) ...[
                        Container(
                          width: 62,
                          height: 62,
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            color: Colors.white.withValues(alpha: 0.09),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.16),
                            ),
                          ),
                          child: Image.asset(
                            'assets/games/bug_hunter/hero-$hero.png',
                            fit: BoxFit.contain,
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              known ? _heroes[hero] : '战斗记录',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              _time(run['at']),
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Colors.white.withValues(alpha: 0.65),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      statBox('得分', '${run['score']}', highlight: true),
                      const SizedBox(width: 7),
                      statBox('击杀', '${run['kills']}'),
                      const SizedBox(width: 7),
                      statBox(won ? '通关用时' : '用时', elapsed),
                    ],
                  ),
                  if (!preview) ...[
                    const SizedBox(height: 10),
                    JadePrimaryButton(
                      gradientColors: grad,
                      height: 40,
                      borderRadius: 13,
                      onPressed: () {
                        final game = BuiltInGame.catalog['bug_hunter']!;
                        if (GameSession.current.active &&
                            GameSession.current.game?.id != game.id) {
                          _toast(c, '请先结束当前游戏');
                          return;
                        }
                        openGame(c, game);
                      },
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.sports_esports_rounded, size: 18),
                          SizedBox(width: 6),
                          Text('我也来挑战'),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

const _giftIcons = [
  Icons.local_florist_rounded,
  Icons.coffee_rounded,
  Icons.diamond_rounded,
  Icons.rocket_launch_rounded,
  Icons.public_rounded,
  Icons.workspace_premium_rounded,
];

const _giftTints = [
  Color(0xFFEC4899),
  Color(0xFFD97706),
  Color(0xFF0EA5E9),
  Color(0xFF8B5CF6),
  Color(0xFF10B981),
  Color(0xFFF59E0B),
];

Future<void> _tip(BuildContext c, Sq post) async {
  final owner = _me;
  final a = post['author'];
  try {
    final data = await _api('tipInfo', {'id': post['id']});
    if (!c.mounted) return;
    if (data['enabled'] != true) {
      _toast(c, '打赏暂未开放');
      return;
    }
    final gifts = data['gifts'] as List;
    int choice = 0;
    bool busy = false, uncertain = false;
    final nonce = _nonce();
    final success = await showAppSheet<bool>(
      context: c,
      builder: (s) => StatefulBuilder(
        builder: (s, update) {
          final p = _p(s);
          final gift = gifts[choice];
          final enough = data['balance'] >= gift['price'];
          return PopScope(
            canPop: !busy,
            child: AppSheet(
              title: Row(
                children: [
                  _avatar(s, a, size: 30),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      '支持 ${a['name']}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: _sqFrostedFill(s),
                      border: Border.all(color: _sqFrostedBorder(s)),
                    ),
                    child: Row(
                      children: [
                        Image.asset(
                          'assets/images/points/star_shell.png',
                          width: 18,
                          height: 18,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            '余额 ${data['balance']} 星贝 · 24 小时限额 ${data['cap']} 星贝',
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  LayoutBuilder(
                    builder: (ctx, box) {
                      final lp = _p(ctx);
                      final columns =
                          box.maxWidth >= 270 &&
                              MediaQuery.textScalerOf(ctx).scale(14) < 18
                          ? 3
                          : 2;
                      return Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (int i = 0; i < gifts.length; i++)
                            SizedBox(
                              width: (box.maxWidth + 8) / columns - 8,
                              child: Semantics(
                                selected: choice == i,
                                button: true,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(16),
                                  onTap: busy || uncertain
                                      ? null
                                      : () => update(() => choice = i),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 180),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 10,
                                      horizontal: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(16),
                                      gradient: LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: choice == i
                                            ? [
                                                _giftTints[i % _giftTints.length]
                                                    .withValues(
                                                      alpha: lp.isDark
                                                          ? 0.28
                                                          : 0.18,
                                                    ),
                                                lp.jadeTileBg,
                                              ]
                                            : [
                                                _sqFrostedFill(ctx),
                                                lp.glassCardBg,
                                              ],
                                      ),
                                      border: Border.all(
                                        color: choice == i
                                            ? _giftTints[i % _giftTints.length]
                                            : _sqFrostedBorder(ctx),
                                        width: choice == i ? 1.6 : 1,
                                      ),
                                      boxShadow: choice == i
                                          ? [
                                              BoxShadow(
                                                color: _giftTints[
                                                        i % _giftTints.length]
                                                    .withValues(alpha: 0.22),
                                                blurRadius: 10,
                                                offset: const Offset(0, 3),
                                              ),
                                            ]
                                          : null,
                                    ),
                                    child: Column(
                                      children: [
                                        Container(
                                          width: 38,
                                          height: 38,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color:
                                                _giftTints[
                                                        i % _giftTints.length]
                                                    .withValues(
                                                      alpha: lp.isDark
                                                          ? 0.24
                                                          : 0.14,
                                                    ),
                                          ),
                                          child: Icon(
                                            _giftIcons[i % _giftIcons.length],
                                            color: _giftTints[
                                                i % _giftTints.length],
                                            size: 22,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          gifts[i]['name'],
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 13.5,
                                            color: lp.textPrimary,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${gifts[i]['price']} 星贝',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700,
                                            color: _giftTints[
                                                i % _giftTints.length],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  Text(
                    uncertain
                        ? '结果待确认，可用原订单重试。关闭前请先核对星贝流水。'
                        : enough
                        ? '星贝将全额转入作者账户，确认后无法撤回。'
                        : '余额不足，请选择其他礼物。',
                    style: TextStyle(
                      color: enough ? p.textSecondary : p.dangerFg,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
              actions: [
                AppModalAction(
                  secondary: true,
                  onPressed: busy ? null : () => Navigator.pop(s),
                  child: const Text('取消'),
                ),
                AppModalAction(
                  onPressed: !enough || busy
                      ? null
                      : () async {
                          update(() => busy = true);
                          if (owner != _me) {
                            Navigator.pop(s);
                            return;
                          }
                          try {
                            await _api('tip', {
                              'id': post['id'],
                              'target': a['user'],
                              'nonce': nonce,
                              'gift': choice,
                              'price': gift['price'],
                            });
                            if (s.mounted) Navigator.pop(s, true);
                          } catch (e) {
                            if (!s.mounted) return;
                            update(() {
                              busy = false;
                              uncertain = uncertain || e is! _TipRejected;
                            });
                            _toast(s, e);
                          }
                        },
                  child: Text(
                    busy
                        ? '处理中'
                        : uncertain
                        ? '核对原订单'
                        : '确认送出 ${gift['price']} 星贝',
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (success == true && c.mounted) {
      _toast(c, '${gifts[choice]['name']}已送达 · 可在星贝流水查看');
    }
  } catch (e) {
    if (c.mounted) _toast(c, e);
  }
}

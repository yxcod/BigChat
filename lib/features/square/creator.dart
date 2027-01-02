part of 'square.dart';

const _heroes = ['小码', '流光', '铁壁', '幽灵', '雷霆', '零号', '赤霄', '霜璃', '帝曜'];
const _levels = ['初见', '新芽', '微光', '新星', '星耀', '星河'];
const _covers = ['晨雾', '极光', '星轨', '远征'];
int _style(Sq a, String key) => a['fx'] == false ? 0 : (a[key] as int? ?? 0);

Widget _signature(BuildContext c, Sq a) {
  final p = _p(c);
  final lv = (a['level'] as int? ?? 1).clamp(1, 6);
  final official = a['official'] ?? '';
  return Wrap(
    spacing: 6,
    runSpacing: 4,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      if (_style(a, 'palette') > 0) Charm(_style(a, 'palette'), size: 13),
      Text(
        'Lv.$lv · ${_levels[lv - 1]}',
        style: TextStyle(
          fontSize: 12,
          color: p.accentIcon,
          fontWeight: FontWeight.w700,
        ),
      ),
      if (official != '')
        Text.rich(
          TextSpan(
            children: [
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Icon(
                  Icons.verified_rounded,
                  size: 16,
                  color: p.accentIcon,
                ),
              ),
              TextSpan(text: ' 官方 · $official'),
            ],
          ),
          style: TextStyle(
            fontSize: 12,
            color: p.textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
    ],
  );
}

Widget _banner(BuildContext c, Sq a) {
  final p = _p(c);
  final cover = (a['cover'] as int? ?? 0).clamp(0, 3);
  final colors = [
    [p.jadeTileBg, p.tealTileBg],
    [p.tealTileBg, p.accentIcon.withValues(alpha: .38), p.jadeTileBg],
    [p.slateTileBg, p.jadeTileBg, p.tealTileBg],
    [p.jadeTileBg, p.slateTileBg],
  ][cover];
  return SizedBox(
    height: 116,
    child: Stack(
      alignment: Alignment.center,
      children: [
        Positioned.fill(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: colors,
                ),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (cover == 3)
                    Image.asset(
                      'assets/games/bug_hunter/cover.webp',
                      fit: BoxFit.cover,
                      opacity: const AlwaysStoppedAnimation(.7),
                    ),
                  if (cover == 2)
                    Icon(
                      Icons.blur_circular_rounded,
                      size: 156,
                      color: p.accentIcon.withValues(alpha: .21),
                    ),
                  if (a['fx'] != false)
                    ShopSuiteAmbientLayer(suite: ShopSkin.of(c).suite),
                ],
              ),
            ),
          ),
        ),
        _avatar(c, a, size: 70),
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
    final xp = a['xp'] ?? 0;
    final next = const [10, 40, 120, 300, 800].where((x) => x > xp).firstOrNull;
    return JadeGlassPageScaffold(
      title: '装扮主页',
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          JadeGlassCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _banner(c, a),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 6,
                  children: [
                    for (var i = 0; i < 4; i++)
                      _chip(
                        c,
                        _covers[i],
                        () => setState(() => a['cover'] = i),
                        active: (a['cover'] ?? 0) == i,
                      ),
                  ],
                ),
                TextFormField(
                  initialValue: a['bio'] ?? '',
                  maxLength: 90,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: '公开简介',
                    hintText: '向来访的朋友介绍自己',
                  ),
                  onChanged: (v) => a['bio'] = v.trim(),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('展示套装特效'),
                  subtitle: const Text('在主页、帖子和评论中展示当前装扮'),
                  value: a['fx'] != false,
                  onChanged: (v) => setState(() => a['fx'] = v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          JadeGlassCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _signature(c, a),
                const SizedBox(height: 8),
                LinearProgressIndicator(value: next == null ? 1 : xp / next),
                const SizedBox(height: 8),
                Text(next == null ? '$xp 成长值 · 已达到最高等级' : '$xp / $next 成长值'),
                const Text(
                  '每篇已公开的原创帖积 3 点，最多计 50 篇。每位给原创帖点赞的其他用户积 5 点，按人去重。根据当前有效内容和点赞重新计算。',
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          FilledButton(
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
    final hero = run['hero'] as int? ?? -1;
    final known = hero >= 0 && hero < _heroes.length;
    final seconds = run['seconds'] as int;
    final elapsed =
        '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
    final won = run['progress'] == 100 && run['mode'] == 0;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.accentIcon.withValues(alpha: .46)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [p.tealTileBg, p.jadeTileBg, p.slateTileBg],
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(17),
        child: Stack(
          children: [
            Positioned.fill(
              child: Opacity(
                opacity: .12,
                child: Image.asset(
                  'assets/games/bug_hunter/cover.webp',
                  fit: BoxFit.cover,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '消灭 BUG  ·  第${run['stage']}关',
                    style: TextStyle(
                      color: p.textPrimary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Row(
                    children: [
                      if (known)
                        Flexible(
                          flex: 4,
                          child: Image.asset(
                            'assets/games/bug_hunter/hero-$hero.png',
                            fit: BoxFit.contain,
                          ),
                        ),
                      Expanded(
                        flex: 6,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(known ? _heroes[hero] : '战斗记录'),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                '${run['score']} 分',
                                style: TextStyle(
                                  fontSize: 23,
                                  fontWeight: FontWeight.w900,
                                  color: p.accentIcon,
                                ),
                              ),
                            ),
                            Text(
                              '击杀 ${run['kills']} · ${won ? '通关' : '用时'} $elapsed',
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  Text(
                    _time(run['at']),
                    style: TextStyle(fontSize: 12, color: p.textSecondary),
                  ),
                  if (!preview)
                    FilledButton.tonalIcon(
                      icon: const Icon(Icons.sports_esports_rounded),
                      label: const Text('我也来挑战'),
                      onPressed: () {
                        final game = BuiltInGame.catalog['bug_hunter']!;
                        if (GameSession.current.active &&
                            GameSession.current.game?.id != game.id) {
                          _toast(c, '请先结束当前游戏');
                          return;
                        }
                        openGame(c, game);
                      },
                    ),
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
          final gift = gifts[choice];
          final enough = data['balance'] >= gift['price'];
          return PopScope(
            canPop: !busy,
            child: AppSheet(
              title: Text('支持 ${a['name']}'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('余额 ${data['balance']} 星贝 · 24 小时限额 ${data['cap']} 星贝'),
                  const SizedBox(height: 12),
                  LayoutBuilder(
                    builder: (ctx, box) {
                      final p = _p(ctx);
                      final columns =
                          box.maxWidth >= 291 &&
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
                                      vertical: 9,
                                    ),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(16),
                                      gradient: LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [
                                          choice == i
                                              ? p.accentIcon.withValues(
                                                  alpha: .17,
                                                )
                                              : p.slateTileBg,
                                          p.jadeTileBg,
                                        ],
                                      ),
                                      border: Border.all(
                                        color: p.accentIcon.withValues(
                                          alpha: choice == i ? .95 : .16,
                                        ),
                                        width: 1.5,
                                      ),
                                    ),
                                    child: Column(
                                      children: [
                                        Icon(
                                          _giftIcons[i],
                                          color: p.accentIcon,
                                          size: 26,
                                          shadows: [
                                            Shadow(
                                              color: p.accentIcon.withValues(
                                                alpha: .28,
                                              ),
                                              blurRadius: 8,
                                            ),
                                          ],
                                        ),
                                        Text(
                                          gifts[i]['name'],
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            color: p.textPrimary,
                                          ),
                                        ),
                                        Text(
                                          '${gifts[i]['price']} 星贝',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: p.accentIcon,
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

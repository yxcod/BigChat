part of 'square.dart';

bool _joined(Sq h) => const ['owner', 'mod', 'member'].contains(h['role']);
bool _staff(Sq h) => const ['owner', 'mod'].contains(h['role']);
const _roles = {
  'member': '成员',
  'owner': '圈主',
  'mod': '管理员',
  'invite': '已邀请',
  'request': '待审核',
  'blocked': '已拉黑',
};

Widget _hubArt(BuildContext c, Sq h, {bool large = false}) {
  final p = _p(c);
  final skin = ShopSkin.of(c);
  final accent = _sqAccentFg(c);
  final grad = _sqActionGradient(c);
  final pulse = _SquarePulseScope.maybeOf(c);
  final cover = (h['cover'] as int? ?? 0).clamp(0, 3);
  final palettes = [
    [p.jadeTileBg, p.tealTileBg],
    [grad.first.withValues(alpha: p.isDark ? 0.30 : 0.16), p.jadeTileBg],
    [
      const Color(0xFF4F46E5).withValues(alpha: p.isDark ? 0.30 : 0.15),
      p.tealTileBg,
    ],
    [
      const Color(0xFF0F766E).withValues(alpha: p.isDark ? 0.32 : 0.16),
      p.slateTileBg,
    ],
  ][cover];

  final joined = _joined(h);
  final roleText = joined
      ? '已加入'
      : h['role'] == 'request'
      ? '待审核'
      : h['approval'] == true || h['closed'] == true
      ? '申请'
      : '加入';

  return Container(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(22),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [...palettes, p.glassCardBg],
      ),
      border: Border.all(
        color: accent.withValues(alpha: large ? 0.34 : 0.22),
        width: large ? 1.25 : 1,
      ),
      boxShadow: [
        BoxShadow(
          color: grad.first.withValues(alpha: p.isDark ? 0.18 : 0.10),
          blurRadius: large ? 16 : 10,
          offset: const Offset(0, 4),
        ),
      ],
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(21),
      child: Stack(
        children: [
          if (large)
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _SqCoverArtPainter(
                    cover: cover,
                    accent: grad.first,
                    accentEnd: grad.last,
                    highlight: skin.spec.highlight,
                    isDark: p.isDark,
                  ),
                ),
              ),
            ),
          if (large && skin.suite > 0)
            Positioned.fill(
              child: IgnorePointer(
                child: Opacity(
                  opacity: 0.45,
                  child: ShopSuiteAmbientLayer(suite: skin.suite),
                ),
              ),
            ),
          if (large && skin.suite > 0)
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: IgnorePointer(
                child: _SuiteShimmerRibbon(
                  suiteId: skin.suite,
                  isDark: p.isDark,
                  pulse: pulse,
                ),
              ),
            ),
          Padding(
            padding: EdgeInsets.all(large ? 18 : 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: large ? 54 : 46,
                  height: large ? 54 : 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(large ? 17 : 15),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: grad,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: grad.first.withValues(alpha: 0.28),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Icon(
                    h['closed'] == true
                        ? Icons.lock_rounded
                        : h['category'] == '游戏'
                        ? Icons.sports_esports_rounded
                        : Icons.hub_rounded,
                    color: Colors.white,
                    size: large ? 26 : 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            h['name'].toString(),
                            style: TextStyle(
                              fontSize: large ? 20 : 16.5,
                              fontWeight: FontWeight.w800,
                              color: p.textPrimary,
                            ),
                          ),
                          if (h['official'] == true)
                            _sqBadge(
                              c,
                              '官方',
                              icon: Icons.verified_rounded,
                              color: const Color(0xFF0EA5E9),
                            ),
                          if (h['closed'] == true)
                            _sqBadge(
                              c,
                              '私密',
                              icon: Icons.lock_outline_rounded,
                              color: const Color(0xFF8B5CF6),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        [
                          if (h['category'] != null) h['category'],
                          if (h['members'] != null) '${h['members']} 人',
                          if (_roles[h['role']] != null) _roles[h['role']],
                          if (h['state'] == 1) '审核中',
                          if (h['state'] == 2) '已冻结',
                        ].join(' · '),
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if ((h['bio'] ?? '') != '') ...[
                        const SizedBox(height: 5),
                        Text(
                          h['bio'].toString(),
                          maxLines: large ? 6 : 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.textPrimary.withValues(alpha: 0.88),
                            fontSize: 13,
                            height: 1.42,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (!large) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      gradient: joined || h['role'] == 'request'
                          ? null
                          : LinearGradient(colors: grad),
                      color: joined || h['role'] == 'request'
                          ? _sqFrostedFill(c)
                          : null,
                      border: joined || h['role'] == 'request'
                          ? Border.all(color: _sqFrostedBorder(c))
                          : null,
                    ),
                    child: Text(
                      roleText,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: joined || h['role'] == 'request'
                            ? p.textSecondary
                            : Colors.white,
                      ),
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

class HubDirectory extends StatefulWidget {
  const HubDirectory({super.key, this.game = false});
  final bool game;
  @override
  State<HubDirectory> createState() => _DirectoryState();
}

class _DirectoryState extends State<HubDirectory> {
  Sq data = {};
  String query = '', filter = '推荐', error = '';
  bool busy = false;
  @override
  void initState() {
    super.initState();
    if (widget.game) filter = '游戏';
    load();
  }

  Future<void> load() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = '';
    });
    try {
      data = await _api('directory');
    } catch (e) {
      error = '$e';
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> visit(Widget page) async {
    await _open(context, page);
    if (mounted) load();
  }

  Future<void> enter(Sq h) async {
    final cmd = await _menu(context, h['name'], [
      if (h['state'] == 0 && h['role'] != 'blocked') ...[
        if (_joined(h) || h['closed'] != true) '浏览星圈',
        if (!_joined(h) && h['role'] != 'request')
          h['role'] == 'invite'
              ? '接受邀请'
              : h['approval'] == true
              ? '申请加入'
              : '加入星圈',
        if (h['role'] == 'request') '撤销申请',
        h['muted'] == true ? '取消屏蔽' : '屏蔽星圈',
      ],
      '反馈与申诉',
    ]);
    if (!mounted || cmd == null) return;
    if (cmd == '浏览星圈') {
      await visit(_hubPage(h));
      return;
    }
    String? v = '';
    if (cmd == '反馈与申诉') v = await _prompt(context, '提交给平台审核', hint: '说明原因与诉求');
    if (!mounted || v == null) return;
    final k = cmd == '反馈与申诉'
        ? 'appeal'
        : cmd.contains('屏蔽')
        ? 'hide'
        : cmd == '撤销申请'
        ? 'leave'
        : 'join';
    if (await _do(context, 'hub', {
          'kind': k,
          'id': h['id'],
          'val': cmd == '屏蔽星圈' ? '1' : v,
        }) &&
        mounted) {
      _toast(context, '$cmd成功');
      load();
    }
  }

  @override
  Widget build(BuildContext c) {
    final p = _p(c);
    final accent = _sqAccentFg(c);
    final all = (data['rows'] as List? ?? []).cast<Sq>();
    final rows = all
        .where(
          (h) =>
              (query.isEmpty ||
                  '${h['name']} ${h['tags']} ${h['id']}'.toLowerCase().contains(
                    query.toLowerCase(),
                  )) &&
              switch (filter) {
                '我的' => _joined(h) || h['role'] != '',
                '最近' => h['recent'] > 0,
                '官方' => h['official'] == true,
                '已屏蔽' => h['muted'] == true,
                '推荐' || '热门' || '新晋' => h['muted'] != true,
                _ => h['category'] == filter,
              },
        )
        .toList();
    int rank(Sq h) => switch (filter) {
      '最近' => h['recent'],
      '新晋' => h['id'],
      '热门' => h['activity'] ?? h['members'],
      _ =>
        (h['promote'] == true ? 1000000 : 0) +
            (h['suggest'] == true ? 50000 : 0) +
            (h['members'] as int),
    };
    rows.sort((a, b) => rank(b).compareTo(rank(a)));
    final topics = (data['topics'] as List? ?? []).take(6).toList();
    return _SquarePulseScope(
      child: JadeGlassPageScaffold(
        title: '星圈',
        body: RefreshIndicator(
          onRefresh: load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 48),
            children: [
              JadeGlassCard(
                radius: 22,
                padding: const EdgeInsets.fromLTRB(14, 13, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '找到同好',
                            style: TextStyle(
                              color: p.textPrimary,
                              fontWeight: FontWeight.w900,
                              fontSize: 20,
                            ),
                          ),
                        ),
                        _chip(
                          c,
                          '创建星圈',
                          () => visit(_HubEditor(data['categories'] ?? [])),
                          icon: Icons.add_rounded,
                          active: true,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _sqGlassBox(
                      c,
                      radius: 999,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: TextFormField(
                        initialValue: query,
                        style: TextStyle(color: p.textPrimary),
                        onChanged: (s) => setState(() => query = s.trim()),
                        decoration: InputDecoration(
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            size: 20,
                            color: accent,
                          ),
                          prefixIconConstraints: const BoxConstraints(
                            minWidth: 34,
                            minHeight: 34,
                          ),
                          hintText: '搜索圈名、标签或编号',
                          hintStyle: TextStyle(
                            color: p.textSecondary,
                            fontSize: 13.5,
                          ),
                          border: InputBorder.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final f in {
                            '推荐',
                            '我的',
                            '最近',
                            '热门',
                            '新晋',
                            '官方',
                            '已屏蔽',
                            ...?data['categories'] as List?,
                          })
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: _chip(
                                c,
                                f,
                                () => setState(() => filter = f),
                                active: f == filter,
                                icon: switch (f) {
                                  '推荐' => Icons.auto_awesome_rounded,
                                  '我的' => Icons.star_rounded,
                                  '最近' => Icons.schedule_rounded,
                                  '热门' => Icons.local_fire_department_rounded,
                                  '新晋' => Icons.eco_rounded,
                                  '官方' => Icons.verified_rounded,
                                  '已屏蔽' => Icons.block_rounded,
                                  '游戏' => Icons.sports_esports_rounded,
                                  '摄影' => Icons.camera_alt_rounded,
                                  '旅行' => Icons.explore_rounded,
                                  _ => Icons.tag_rounded,
                                },
                                iconColor: switch (f) {
                                  '热门' => const Color(0xFFF97316),
                                  '我的' => const Color(0xFFF59E0B),
                                  '官方' => const Color(0xFF0EA5E9),
                                  '游戏' => const Color(0xFF8B5CF6),
                                  '新晋' => const Color(0xFF10B981),
                                  _ => accent,
                                },
                                fontSize: 14,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (busy)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: _sqProgressBar(c, 0.45),
                ),
              if (error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: _empty(c, error, retry: load),
                ),
              if (filter == '推荐' && query.isEmpty && topics.isNotEmpty) ...[
                const SizedBox(height: 12),
                JadeGlassCard(
                  radius: 22,
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.local_fire_department_rounded,
                            size: 18,
                            color: Color(0xFFF97316),
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              '七日话题榜',
                              style: TextStyle(
                                color: p.textPrimary,
                                fontWeight: FontWeight.w800,
                                fontSize: 15.5,
                              ),
                            ),
                          ),
                          TextButton(
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              minimumSize: const Size(44, 32),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () async {
                              final t = await _prompt(
                                c,
                                '创建或参与话题',
                                hint: '话题名称',
                              );
                              if (mounted && t != null && t.isNotEmpty) {
                                visit(SquareComposer(tag: t, initial: ''));
                              }
                            },
                            child: const Text('发起话题'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      for (var idx = 0; idx < topics.length; idx++)
                        Builder(
                          builder: (_) {
                            final x = topics[idx];
                            final medalColor = switch (idx) {
                              0 => const Color(0xFFF59E0B),
                              1 => const Color(0xFF94A3B8),
                              2 => const Color(0xFFD97706),
                              _ => p.textSecondary,
                            };
                            return InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => visit(
                                SquarePage(
                                  title: '#${x['tag']}',
                                  channel: 'topic',
                                  tag: x['tag'],
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 7,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 22,
                                      height: 22,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(7),
                                        color: idx < 3
                                            ? medalColor.withValues(alpha: 0.18)
                                            : _sqFrostedFill(c),
                                      ),
                                      child: Text(
                                        '${idx + 1}',
                                        style: TextStyle(
                                          color: medalColor,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 9),
                                    Expanded(
                                      child: Text(
                                        '#${x['tag']}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: p.textPrimary,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      '${x['authors']} 人发帖',
                                      style: TextStyle(
                                        color: p.textSecondary,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                ),
              ],
              if (!busy && rows.isEmpty) _empty(c, '暂无匹配星圈，试试其他分类'),
              for (final h in rows)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(22),
                      onTap: () => enter(h),
                      child: _hubArt(c, h),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _hubPage(Sq h) =>
    SquarePage(title: h['name'], hub: h['id'], channel: 'latest');

class _HubEditor extends StatefulWidget {
  const _HubEditor(this.categories, {this.h});
  final List categories;
  final Sq? h;
  @override
  State<_HubEditor> createState() => _EditHub();
}

class _EditHub extends State<_HubEditor> {
  late final Sq d = {
    if (widget.categories.isNotEmpty) 'category': widget.categories.first,
    'cover': 0,
    ...?widget.h,
  };
  bool busy = false;
  Future<void> submit() async {
    if (busy) return;
    if ((d['name'] ?? '').toString().trim().characters.length < 2 ||
        d['category'] == null) {
      _toast(context, '请输入至少两个字的圈名并选择分类');
      return;
    }
    setState(() => busy = true);
    try {
      final res = await _api('hub', {
        ...d,
        'kind': widget.h == null ? 'create' : 'settings',
      });
      if (!mounted) return;
      _toast(context, res['pending'] == true ? '已提交平台审核' : '已保存');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        _toast(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext c) {
    final p = _p(c);
    final accent = _sqAccentFg(c);
    final grad = _sqActionGradient(c);
    Widget field(String k, String label, int n, {bool list = false}) => Padding(
      padding: const EdgeInsets.only(top: 10),
      child: _sqGlassBox(
        c,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        radius: 15,
        child: TextFormField(
          initialValue: list ? (d[k] as List? ?? []).join(' ') : d[k] ?? '',
          maxLength: n,
          minLines: 1,
          maxLines: 3,
          style: TextStyle(color: p.textPrimary),
          decoration: InputDecoration(
            labelText: label,
            labelStyle: TextStyle(color: p.textSecondary),
            border: InputBorder.none,
          ),
          onChanged: (v) => setState(
            () => d[k] = list
                ? v
                      .split(RegExp(r'[，,\s]+'))
                      .where((s) => s.isNotEmpty)
                      .toSet()
                      .toList()
                : v.trim(),
          ),
        ),
      ),
    );
    Widget flag(String k, String label) => SwitchListTile(
      contentPadding: EdgeInsets.zero,
      activeThumbColor: grad.first,
      title: Text(
        label,
        style: TextStyle(
          color: p.textPrimary,
          fontWeight: FontWeight.w600,
          fontSize: 14,
        ),
      ),
      value: d[k] == true,
      onChanged: (v) => setState(() => d[k] = v),
    );
    return _SquarePulseScope(
      child: JadeGlassPageScaffold(
        title: widget.h == null ? '创建星圈' : '星圈设置',
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 48),
          children: [
            _hubArt(c, {...d, 'name': d['name'] ?? '你的星圈'}, large: true),
            const SizedBox(height: 12),
            JadeGlassCard(
              radius: 22,
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '星圈封面风格',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _sqCoverSelector(
                    c,
                    selected: (d['cover'] as int? ?? 0).clamp(0, 3),
                    onSelect: (i) => setState(() => d['cover'] = i),
                  ),
                  if (widget.h == null) ...[
                    field('name', '星圈名称', 16),
                    field('tags', '兴趣标签 · 空格分隔，最多 5 个', 60, list: true),
                    const SizedBox(height: 6),
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        '兴趣分类',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      trailing: _sqBadge(
                        c,
                        (d['category'] ?? '加载中').toString(),
                        color: accent,
                      ),
                      onTap: () async {
                        final x = await _menu(
                          c,
                          '选择分类',
                          widget.categories.cast<String>(),
                        );
                        if (x != null && mounted) {
                          setState(() => d['category'] = x);
                        }
                      },
                    ),
                    flag('closed', '私密星圈 · 审核后浏览，创建后不可更改'),
                  ],
                  field('bio', '公开简介', 150),
                  field('rules', '圈内规则', 220),
                  if (widget.h != null) ...[
                    field('notice', '置顶公告', 220),
                    if (d['role'] == 'owner')
                      field(
                        'groups',
                        '关联自己创建的群号 · 最多 6 个，空格分隔',
                        100,
                        list: true,
                      ),
                    flag('staffOnly', '仅圈主和管理员可发帖'),
                  ],
                  if (d['closed'] != true) flag('approval', '加入需要审核'),
                  if (d['closed'] == true)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        '圈名、分类、简介和成员数量公开。帖子、附件与成员列表仅成员可见。',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.5,
                          height: 1.5,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 48,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: grad.first,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                onPressed: busy ? null : submit,
                child: Text(widget.h == null ? '创建星圈' : '保存设置'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Roster extends StatefulWidget {
  const _Roster(this.id);
  final int id;
  @override
  State<_Roster> createState() => _Members();
}

class _Members extends State<_Roster> {
  Sq h = {};
  List<Sq> rows = [];
  String error = '';
  bool busy = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final d = await _api('hub', {'id': widget.id, 'kind': 'members'});
      h = d['hub'];
      rows = (d['rows'] as List).cast<Sq>()
        ..sort((a, b) => b['xp'].compareTo(a['xp']));
      error = '';
    } catch (e) {
      error = '$e';
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> act(
    String kind, {
    String? user,
    String? val,
    int hours = 0,
  }) async {
    if (!mounted || busy) return;
    if (await _do(context, 'hub', {
          'kind': kind,
          'id': widget.id,
          'target': ?user,
          'val': ?val,
          'hours': hours,
        }) &&
        mounted) {
      load();
    }
  }

  Future<void> manage(Sq x) async {
    final user = x['user'];
    final actions = <String, String>{
      if (x['role'] == 'request') ...{'同意加入': 'approve', '拒绝申请': 'reject'},
      if (x['role'] == 'blocked') '解除拉黑': 'unblock',
      if (_joined(x)) ...{
        '设置头衔': 'title',
        '禁言设置': 'mute',
        '移出星圈': 'kick',
        '移出并拉黑': 'block',
        if (h['role'] == 'owner') ...{
          x['role'] == 'mod' ? '取消管理员' : '任命管理员': 'mod',
          '转让圈主': 'transfer',
        },
      },
    };
    if (actions.isEmpty) return;
    final cmd = await _menu(context, x['name'], actions.keys.toList());
    if (!mounted || cmd == null) return;
    final k = actions[cmd]!;
    if (k == 'title') {
      final v = await _prompt(
        context,
        '设置头衔',
        hint: '留空可清除',
        initial: x['hubTitle'] ?? '',
      );
      if (v != null) await act(k, user: user, val: v);
      return;
    }
    if (k == 'mute') {
      const hours = {
        '解除禁言': 0,
        '1 小时': 1,
        '24 小时': 24,
        '7 天': 168,
        '30 天': 720,
      };
      final t = await _menu(context, cmd, hours.keys.toList());
      if (t != null) await act(k, user: user, hours: hours[t]!);
      return;
    }
    if (await _prompt(context, '确认对 $user 执行「$cmd」？', danger: true) != null) {
      await act(k, user: user);
    }
  }

  @override
  Widget build(BuildContext c) {
    final mine = rows.where((x) => x['user'] == _me).firstOrNull;
    final p = _p(c);
    final grad = _sqActionGradient(c);
    final accent = _sqAccentFg(c);
    final members = rows.where(_joined).toList();
    final ordered = [...rows.where((x) => !_joined(x)), ...members];
    return _SquarePulseScope(
      child: JadeGlassPageScaffold(
        title: '成员与活跃榜',
        body: RefreshIndicator(
          onRefresh: load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 48),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              if (busy)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _sqProgressBar(c, 0.45),
                ),
              if (error != '') _empty(c, error, retry: load),
              if (mine != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(22),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: grad,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: grad.first.withValues(alpha: 0.28),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                color: Colors.white.withValues(alpha: 0.22),
                              ),
                              child: Text(
                                'Lv.${mine['level']} · ${mine['medal']}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                            Text(
                              '${mine['xp']} 经验',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 19,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          "连续签到 ${mine['sign']?['streak'] ?? 0} 天 · 累计 ${mine['sign']?['total'] ?? 0} 天",
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.92),
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '每连续签到 7 天额外奖励 20 经验。有效发帖、评论、获赞和精华帖可提升等级。',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.80),
                            fontSize: 12,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: grad.first,
                                disabledBackgroundColor: Colors.white
                                    .withValues(alpha: 0.28),
                                disabledForegroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(999),
                                ),
                              ),
                              onPressed: mine['checked'] == true || busy
                                  ? null
                                  : () => act('sign'),
                              icon: Icon(
                                mine['checked'] == true
                                    ? Icons.check_circle_rounded
                                    : Icons.bolt_rounded,
                                size: 17,
                              ),
                              label: Text(
                                mine['checked'] == true ? '今天已签到' : '每日签到',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            if (_staff(h))
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  side: BorderSide(
                                    color: Colors.white.withValues(alpha: 0.55),
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                ),
                                onPressed: () async {
                                  final u = await _prompt(
                                    c,
                                    '邀请加入星圈',
                                    hint: '全信账号',
                                  );
                                  if (u != null && u != '') {
                                    act('invite', user: u);
                                  }
                                },
                                icon: const Icon(
                                  Icons.person_add_alt_1_rounded,
                                  size: 16,
                                ),
                                label: const Text('邀请成员'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              for (final x in ordered)
                Builder(
                  builder: (_) {
                    final joined = _joined(x);
                    final rankIdx = joined ? members.indexOf(x) : -1;
                    final medalColor = switch (rankIdx) {
                      0 => const Color(0xFFF59E0B),
                      1 => const Color(0xFF94A3B8),
                      2 => const Color(0xFFD97706),
                      _ => p.textSecondary,
                    };
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 9),
                      child: JadeGlassCard(
                        radius: 18,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => _open(
                            c,
                            SquarePage(
                              title: x['name'],
                              channel: 'author',
                              user: x['user'],
                            ),
                          ),
                          child: Row(
                            children: [
                              if (joined) ...[
                                Container(
                                  width: 26,
                                  height: 26,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(8),
                                    color: rankIdx < 3
                                        ? medalColor.withValues(alpha: 0.20)
                                        : _sqFrostedFill(c),
                                  ),
                                  child: Text(
                                    '${rankIdx + 1}',
                                    style: TextStyle(
                                      color: medalColor,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 9),
                              ],
                              _avatar(c, x, size: 38),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Wrap(
                                      spacing: 5,
                                      runSpacing: 4,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          x['name'].toString(),
                                          style: TextStyle(
                                            color: p.textPrimary,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 14.5,
                                          ),
                                        ),
                                        if (_roles[x['role']] != null)
                                          _sqBadge(
                                            c,
                                            _roles[x['role']]!,
                                            color: x['role'] == 'owner'
                                                ? const Color(0xFFF59E0B)
                                                : accent,
                                          ),
                                        if ((x['hubTitle'] ?? '') != '')
                                          _sqBadge(
                                            c,
                                            x['hubTitle'].toString(),
                                            color: const Color(0xFF8B5CF6),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      joined
                                          ? 'Lv.${x['level']} · ${x['xp']} 经验 · ${x['medal']}'
                                          : '@${x['user']}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: p.textSecondary,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (_staff(h) &&
                                  x['user'] != _me &&
                                  x['role'] != 'owner')
                                IconButton(
                                  icon: Icon(
                                    Icons.more_horiz_rounded,
                                    color: p.textSecondary,
                                  ),
                                  onPressed: () => manage(x),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

extension _CircleHeader on _SquareState {
  Widget hubHeader(BuildContext c, Sq h) {
    final p = _p(c);
    final accent = _sqAccentFg(c);
    Future<void> send(String k, {String? val}) async {
      if (!mounted) return;
      if (await _do(context, 'hub', {
            'kind': k,
            'id': widget.hub,
            'val': ?val,
          }) &&
          mounted) {
        if (k == 'leave') {
          Navigator.pop(context);
          return;
        }
        if (k == 'groupApply') _toast(context, '已通知群主，请等待群主邀请');
        _load();
      }
    }

    // Build symmetric quick tiles matching Board 3 Center Panel
    final quickTiles = <(String, IconData, Color, VoidCallback)>[
      if (_joined(h) && (h['staffOnly'] != true || _staff(h)))
        ('发帖', Icons.edit_rounded, accent, compose),
      if (_joined(h))
        (
          '签到 · 成员榜',
          Icons.emoji_events_rounded,
          const Color(0xFFF59E0B),
          () => visit(_Roster(widget.hub!)),
        ),
      if (_joined(h) && _staff(h))
        (
          '管理',
          Icons.tune_rounded,
          const Color(0xFF8B5CF6),
          () => visit(_HubEditor(const [], h: h)),
        ),
      if (!_joined(h) && h['role'] != 'request')
        (
          h['approval'] == true ? '申请加入' : '加入星圈',
          Icons.add_circle_outline_rounded,
          accent,
          () => send('join'),
        ),
      (
        '圈内搜索',
        Icons.search_rounded,
        const Color(0xFF0EA5E9),
        () async {
          final q = await _prompt(c, '圈内搜索', hint: '关键词');
          if (q != null && q.isNotEmpty && mounted) {
            visit(
              SquarePage(
                title: '圈内搜索',
                channel: 'latest',
                hub: widget.hub,
                q: q,
              ),
            );
          }
        },
      ),
    ];

    final extraChips = <Widget>[
      if ((h['rules'] ?? '') != '')
        _chip(c, '圈规', () => _prompt(c, h['rules']), icon: Icons.gavel_rounded),
      if (_joined(h)) ...[
        for (final g in h['groups'] ?? [])
          _chip(c, '申请加入群 $g', () async {
            if (await _prompt(c, '向群主发送入群申请？') != null) {
              send('groupApply', val: g);
            }
          }, icon: Icons.groups_rounded),
        if (h['role'] != 'owner')
          _chip(c, '退出', () async {
            if (await _prompt(c, '确认退出星圈？', danger: true) != null) {
              send('leave');
            }
          }, icon: Icons.logout_rounded),
      ],
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _hubArt(c, h, large: true),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (ctx, box) {
            final count = quickTiles.length;
            final cols = box.maxWidth < 290 && count > 2 ? 2 : count;
            final tileW = (box.maxWidth - (cols - 1) * 8) / cols;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in quickTiles)
                  SizedBox(
                    width: tileW,
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: t.$4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            color: _sqFrostedFill(ctx),
                            border: Border.all(
                              color: t.$3.withValues(
                                alpha: p.isDark ? 0.30 : 0.22,
                              ),
                            ),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _sqGlowSquircle(
                                icon: t.$2,
                                tint: t.$3,
                                size: 36,
                                iconSize: 18,
                                radius: 11,
                              ),
                              const SizedBox(height: 7),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  t.$1,
                                  maxLines: 1,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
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
        if (extraChips.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 7, runSpacing: 6, children: extraChips),
        ],
        if ((h['notice'] ?? '') != '' ||
            (extra['pins'] as List? ?? []).isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: JadeGlassCard(
              radius: 16,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (h['notice'] != null && h['notice'] != '')
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          _sqBadge(
                            c,
                            '公告',
                            icon: Icons.campaign_rounded,
                            color: accent,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              h['notice'].toString(),
                              style: TextStyle(
                                color: p.textPrimary,
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  for (final pin in extra['pins'] ?? [])
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => visit(_Detail(pin['id'])),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            _sqBadge(
                              c,
                              '置顶',
                              icon: Icons.push_pin_rounded,
                              color: const Color(0xFFF59E0B),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                pin['body'] == '' ? '查看置顶帖子' : pin['body'],
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 17,
                              color: p.textSecondary,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: _sqSegmentedBar<String>(
            c,
            items: const [
              ('latest', '最新'),
              ('hot', '热门'),
              ('fine', '精华'),
            ],
            icons: const {
              'latest': Icons.schedule_rounded,
              'hot': Icons.local_fire_department_rounded,
              'fine': Icons.workspace_premium_rounded,
            },
            selected: channel,
            onSelect: switchTab,
          ),
        ),
        const SizedBox(height: 6),
      ],
    );
  }
}

Future<void> _flashDiscussion(
  BuildContext c,
  Sq post,
  VoidCallback reload,
) async {
  try {
    await flash.bind();
    if (!c.mounted) return;
    int? id = post['flash'];
    if (post['author']['user'] == _me) {
      if (id != null &&
          flash.rooms[id]?['state'] == 'live' &&
          await _prompt(c, '刷新本帖的 10 分钟入群邀请？原二维码将失效') == null) {
        return;
      }
      if (!c.mounted) return;
      if (id == null || flash.rooms[id]?['state'] != 'live') {
        final user = await _prompt(
          c,
          '发起 24 小时闪聊 · 读者可在 10 分钟内加入',
          hint: '输入首位好友账号，将邀请好友并开放读者加入',
        );
        if (user == null || user.isEmpty || !c.mounted) return;
        final created = await flash.action('create', {
          'name': '星圈讨论',
          'users': [user],
        });
        id = created['room']['id'];
      }
      if (!c.mounted) return;
      await flash.action('ticket', {'id': id});
      await _api('thread', {'id': post['id'], 'kind': 'flash', 'room': id});
      if (c.mounted) _toast(c, '已开放 10 分钟入群邀请，群有效期 24 小时');
    } else {
      if (post['ticket'] == null || await _prompt(c, '确认加入本帖闪聊群？') == null) {
        return;
      }
      await flash.action('join', {'id': id, 'ticket': post['ticket']});
    }
    if (c.mounted) reload();
  } catch (e) {
    if (c.mounted) _toast(c, e);
  }
}

part of 'square.dart';

class _Profile extends StatelessWidget {
  const _Profile(this.a, this.reload);
  final Sq a;
  final VoidCallback reload;
  @override
  Widget build(BuildContext c) {
    final u = a['user'];
    final p = _p(c);
    final suiteId = _authorSuiteId(a);
    final accent = _sqAccentFg(c);
    final grad = _sqActionGradient(c);
    final statEntries = const [
      ('following', '关注'),
      ('fans', '粉丝'),
      ('posts', '帖子'),
      ('likes', '获赞'),
    ];
    return _SuiteCardShell(
      suiteId: suiteId,
      seed: u.hashCode,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _banner(c, a),
          const SizedBox(height: 10),
          Center(
            child: suiteId > 0
                ? FriendSuiteNameText(
                    name: a['name'].toString(),
                    suiteId: suiteId,
                    isDark: p.isDark,
                    fontSize: 20,
                  )
                : Text(
                    a['name'].toString(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
          ),
          const SizedBox(height: 3),
          Center(
            child: Text(
              '@$u',
              style: TextStyle(color: p.textSecondary, fontSize: 12.5),
            ),
          ),
          const SizedBox(height: 8),
          Center(child: _signature(c, a)),
          if ((a['verified'] ?? '') != '')
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Center(
                child: _sqBadge(c, '✓ ${a['verified']}', color: accent),
              ),
            ),
          if ((a['bio'] ?? '') != '')
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 2),
              child: Text(
                a['bio'].toString(),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: p.textPrimary.withValues(alpha: 0.90),
                  fontSize: 13.5,
                  height: 1.5,
                ),
              ),
            ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              color: _sqFrostedFill(c),
              border: Border.all(color: _sqFrostedBorder(c)),
            ),
            child: Row(
              children: [
                for (var i = 0; i < statEntries.length; i++) ...[
                  if (i > 0)
                    Container(width: 1, height: 24, color: p.divider),
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: statEntries[i].$1 == 'following' ||
                              statEntries[i].$1 == 'fans'
                          ? () => _open(c, _People(statEntries[i].$1, u))
                          : null,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Column(
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                '${a[statEntries[i].$1] ?? 0}',
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              statEntries[i].$2,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (u == _me)
            JadePrimaryButton(
              gradientColors: grad,
              height: 44,
              borderRadius: 14,
              onPressed: () async {
                if (await _open<bool>(c, _EditProfile(a)) == true &&
                    c.mounted) {
                  reload();
                }
              },
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.tune_rounded, size: 17),
                  SizedBox(width: 6),
                  Text('装扮主页'),
                ],
              ),
            )
          else
            Row(
              children: [
                Expanded(
                  child: _followButton(c, a, reload, expand: true),
                ),
                const SizedBox(width: 10),
                JadeGlassCircleButton(
                  icon: Icons.more_horiz_rounded,
                  size: 42,
                  iconSize: 20,
                  tooltip: '更多操作',
                  onPressed: () async {
                    final action = await _menu(c, a['name'].toString(), [
                      '举报',
                      '屏蔽',
                    ]);
                    if (!c.mounted || action == null) return;
                    if (action == '举报') {
                      await _report(c, user: u);
                    } else if (action == '屏蔽') {
                      if (await _prompt(
                                c,
                                '屏蔽该作者并取消双方关注？',
                                danger: true,
                              ) !=
                              null &&
                          c.mounted &&
                          await _edge(c, 'block', u) &&
                          c.mounted) {
                        Navigator.pop(c);
                      }
                    }
                  },
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _People extends StatefulWidget {
  const _People(this.kind, this.name);
  final String kind, name;
  @override
  State<_People> createState() => _PeopleState();
}

class _PeopleState extends State<_People> {
  final people = <Sq>[];
  String error = '';
  bool busy = false;
  String? after;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load({bool more = false}) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final r = await _api('people', {
        'kind': widget.kind,
        if (widget.kind == 'search')
          'q': widget.name
        else
          'target': widget.name,
        if (more) 'after': after,
      });
      if (!more) people.clear();
      people.addAll((r['rows'] as List).cast<Sq>());
      after = r['after'];
    } catch (e) {
      error = e.toString();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext c) {
    final p = _p(c);
    return _SquarePulseScope(
      child: JadeGlassPageScaffold(
        title: switch (widget.kind) {
          'fans' => '粉丝',
          'search' => '搜索用户',
          _ => '关注',
        },
        body: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            for (final a in people)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _SuiteCardShell(
                  suiteId: _authorSuiteId(a),
                  seed: a['user'].hashCode,
                  borderRadius: 18,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () async {
                      await _open(
                        c,
                        SquarePage(
                          title: '作者主页',
                          user: a['user'],
                          channel: 'author',
                        ),
                      );
                      if (mounted) load();
                    },
                    child: Row(
                      children: [
                        _avatar(c, a, size: 42),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _authorSuiteId(a) > 0
                                  ? FriendSuiteNameText(
                                      name: a['name'].toString(),
                                      suiteId: _authorSuiteId(a),
                                      isDark: p.isDark,
                                      fontSize: 15.5,
                                    )
                                  : Text(
                                      a['name'].toString(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: p.textPrimary,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 15.5,
                                      ),
                                    ),
                              const SizedBox(height: 2),
                              Text(
                                '@${a['user']}',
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
                        if (a['user'] != _me) ...[
                          const SizedBox(width: 8),
                          _followButton(c, a, load),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            if (busy)
              const Center(child: CircularProgressIndicator())
            else if (error.isNotEmpty)
              _empty(c, error, retry: load)
            else if (people.isEmpty)
              _empty(c, '没有找到用户')
            else if (after != null)
              TextButton(
                onPressed: () => load(more: true),
                child: const Text('加载更多'),
              ),
          ],
        ),
      ),
    );
  }
}

const _types = [
  '更新',
  '星圈',
  '连载更新',
  '采纳',
  '打赏',
  '赞',
  '评论',
  '回复',
  '转载',
  '粉丝',
  '提及',
  '系统',
];

const _inboxGroups = {
  '全部': <String>{},
  '互动': {'赞', '评论', '回复', '转载', '提及', '采纳'},
  '打赏': {'打赏'},
  '星圈': {'星圈', '连载更新'},
  '关注': {'更新', '粉丝', '系统'},
};

class _Preferences extends StatefulWidget {
  const _Preferences({
    required this.data,
    this.first = false,
    this.notifications = false,
  });
  final Sq data;
  final bool first, notifications;
  @override
  State<_Preferences> createState() => _PreferenceState();
}

class _PreferenceState extends State<_Preferences> {
  late Sq prefs = Sq.from(widget.data['prefs']);
  late Set<String> chosen = (prefs['chosen'] as List? ?? [])
      .cast<String>()
      .toSet();
  late List<Sq> filters = (widget.data['filters'] as List).cast<Sq>().toList();
  bool has(String k, String t) =>
      filters.any((e) => e['kind'] == k && e['target'] == t);
  Future<void> edge(String k, String t, bool add) async {
    if (await _edge(context, k, t, add ? '1' : '')) {
      setState(() {
        filters.removeWhere((e) => e['kind'] == k && e['target'] == t);
        if (add) filters.add({'kind': k, 'target': t});
      });
    }
  }

  Future<void> save({bool skip = false}) async {
    if (await _do(context, 'prefs', {
          ...prefs,
          'chosen': skip ? [] : chosen.toList(),
        }) &&
        mounted) {
      Navigator.pop(context, true);
    }
  }

  (IconData, Color) _typeMeta(String type, Color fallback) => switch (type) {
    '赞' => (Icons.favorite_rounded, const Color(0xFFEC4899)),
    '打赏' => (Icons.workspace_premium_rounded, const Color(0xFFF59E0B)),
    '粉丝' => (Icons.person_add_alt_1_rounded, const Color(0xFF0EA5E9)),
    '采纳' => (Icons.check_circle_rounded, const Color(0xFF10B981)),
    '星圈' => (Icons.hub_rounded, const Color(0xFF8B5CF6)),
    '连载更新' => (Icons.auto_stories_rounded, const Color(0xFF6366F1)),
    '转载' => (Icons.repeat_rounded, const Color(0xFF14B8A6)),
    '提及' => (Icons.alternate_email_rounded, const Color(0xFF3B82F6)),
    '系统' => (Icons.campaign_rounded, const Color(0xFFF97316)),
    '更新' => (Icons.bolt_rounded, const Color(0xFFEAB308)),
    _ => (Icons.chat_bubble_rounded, fallback),
  };

  @override
  Widget build(BuildContext c) {
    final p = _p(c);
    final accent = _sqAccentFg(c);
    final grad = _sqActionGradient(c);
    return JadeGlassPageScaffold(
      title: widget.first
          ? '发现你的兴趣'
          : widget.notifications
          ? '通知设置'
          : '兴趣与隐私',
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 60),
        children: [
          if (widget.notifications) ...[
            JadeGlassCard(
              radius: 18,
              padding: const EdgeInsets.all(13),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(9),
                      color: accent.withValues(alpha: p.isDark ? 0.22 : 0.12),
                    ),
                    child: Icon(
                      Icons.notifications_active_rounded,
                      size: 16,
                      color: accent,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '站内提醒保存在广场消息中心。系统推送还需要手机允许通知。特别关注的作者默认发送系统提醒。',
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
            const SizedBox(height: 12),
            JadeGlassCard(
              radius: 22,
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '提醒类别',
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 60,
                          child: Text(
                            '站内',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 60,
                          child: Text(
                            '推送',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: p.divider),
                  for (var idx = 0; idx < _types.length; idx++) ...[
                    Builder(
                      builder: (_) {
                        final type = _types[idx];
                        final muted = has('mute', type);
                        final push = has('push', type);
                        final meta = _typeMeta(type, accent);
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(
                            children: [
                              Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(9),
                                  color: meta.$2.withValues(
                                    alpha: p.isDark ? 0.22 : 0.13,
                                  ),
                                ),
                                child: Icon(meta.$1, size: 15, color: meta.$2),
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Text(
                                  type,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 60,
                                child: Transform.scale(
                                  scale: 0.82,
                                  child: Switch.adaptive(
                                    activeThumbColor: grad.first,
                                    value: !muted,
                                    onChanged: (v) => edge('mute', type, !v),
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 60,
                                child: Transform.scale(
                                  scale: 0.82,
                                  child: Switch.adaptive(
                                    activeThumbColor: grad.first,
                                    value: push,
                                    onChanged: muted
                                        ? null
                                        : (v) => edge('push', type, v),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    if (idx < _types.length - 1)
                      Divider(height: 1, color: p.divider),
                  ],
                ],
              ),
            ),
          ] else ...[
            JadeGlassCard(
              radius: 22,
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      gradient: LinearGradient(colors: grad),
                    ),
                    child: const Icon(
                      Icons.auto_awesome_rounded,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '你想多看些什么？',
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 21,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '可多选，随时可以调整。仅使用广场内的互动与浏览记录推荐内容。',
                    style: TextStyle(
                      height: 1.55,
                      color: p.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final t in widget.data['categories'])
                        _chip(
                          c,
                          t,
                          () => setState(() {
                            if (!chosen.add(t)) chosen.remove(t);
                          }),
                          active: chosen.contains(t),
                          icon: chosen.contains(t) ? Icons.check_rounded : null,
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeThumbColor: grad.first,
                    title: Text(
                      '个性化推荐',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    subtitle: Text(
                      '关闭后按发布时间排列',
                      style: TextStyle(color: p.textSecondary, fontSize: 12.5),
                    ),
                    value: prefs['personal'] != false,
                    onChanged: (v) => setState(() => prefs['personal'] = v),
                  ),
                ],
              ),
            ),
            if (!widget.first) ...[
              const SizedBox(height: 12),
              JadeGlassCard(
                radius: 22,
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    ListTile(
                      leading: Icon(Icons.location_city_rounded, color: accent),
                      title: Text(
                        '同城浏览',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        (prefs['city'] ?? '') == '' ? '未选择城市' : prefs['city'],
                        style: TextStyle(color: p.textSecondary),
                      ),
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        color: p.textSecondary,
                      ),
                      onTap: () async {
                        final city = await _prompt(
                          c,
                          '选择浏览城市',
                          hint: '输入城市名，留空清除',
                          initial: prefs['city'] ?? '',
                        );
                        if (city != null && mounted) {
                          setState(() => prefs['city'] = city);
                        }
                      },
                    ),
                    Divider(height: 1, color: p.divider),
                    SwitchListTile(
                      activeThumbColor: grad.first,
                      title: Text(
                        '限制陌生人互动',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        '只允许我关注的人新增关注或评论',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.5,
                        ),
                      ),
                      value: prefs['restricted'] == true,
                      onChanged: (v) => setState(() => prefs['restricted'] = v),
                    ),
                    for (final e in const {
                      'topic': '已关注话题',
                      'hideTag': '屏蔽话题',
                      'word': '屏蔽关键词',
                      'block': '已屏蔽作者',
                    }.entries) ...[
                      Divider(height: 1, color: p.divider),
                      ListTile(
                        title: Text(
                          e.value,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            for (final f in filters.where(
                              (v) => v['kind'] == e.key,
                            ))
                              InputChip(
                                label: Text(f['target']),
                                onDeleted: () =>
                                    edge(e.key, f['target'], false),
                              ),
                          ],
                        ),
                        trailing: e.key == 'block'
                            ? null
                            : JadeGlassCircleButton(
                                icon: Icons.add_rounded,
                                size: 30,
                                iconSize: 17,
                                onPressed: () async {
                                  final t = await _prompt(
                                    c,
                                    e.value,
                                    hint: '输入名称',
                                  );
                                  if (mounted && t != null && t.isNotEmpty) {
                                    edge(e.key, t, true);
                                  }
                                },
                              ),
                      ),
                    ],
                    Divider(height: 1, color: p.divider),
                    ListTile(
                      leading: Icon(
                        Icons.restart_alt_rounded,
                        color: p.dangerFg,
                      ),
                      title: Text(
                        '重置推荐兴趣',
                        style: TextStyle(
                          color: p.dangerFg,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      onTap: () async {
                        if (await _prompt(
                                  c,
                                  '清除推荐偏好、关注话题和浏览记录？',
                                  danger: true,
                                ) !=
                                null &&
                            c.mounted &&
                            await _do(c, 'reset', {}) &&
                            c.mounted) {
                          Navigator.pop(c);
                        }
                      },
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 18),
            JadePrimaryButton(
              gradientColors: grad,
              onPressed: save,
              child: Text(widget.first ? '开启探索' : '保存偏好'),
            ),
            if (widget.first)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Center(
                  child: TextButton(
                    onPressed: () => save(skip: true),
                    child: const Text('暂时跳过'),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class SquareInbox extends StatefulWidget {
  const SquareInbox({super.key});
  @override
  State<SquareInbox> createState() => _InboxState();
}

class _InboxState extends State<SquareInbox> {
  final rows = <Sq>[];
  String filter = '全部', error = '';
  int? before;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load({bool more = false}) async {
    if (busy || !mounted) return;
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final r = await _api('inbox', {if (more) 'before': before});
      if (!more) rows.clear();
      rows.addAll((r['rows'] as List).cast<Sq>());
      before = r['before'];
      await refreshSquareBadge();
    } catch (e) {
      error = e.toString();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  (IconData, Color) _inboxMeta(String type, Color accent) => switch (type) {
    '赞' => (Icons.favorite_rounded, const Color(0xFFEC4899)),
    '打赏' => (Icons.workspace_premium_rounded, const Color(0xFFF59E0B)),
    '粉丝' => (Icons.person_add_alt_1_rounded, const Color(0xFF0EA5E9)),
    '采纳' => (Icons.check_circle_rounded, const Color(0xFF10B981)),
    '星圈' => (Icons.hub_rounded, const Color(0xFF8B5CF6)),
    '转载' => (Icons.repeat_rounded, const Color(0xFF14B8A6)),
    '提及' => (Icons.alternate_email_rounded, const Color(0xFF6366F1)),
    '系统' => (Icons.campaign_rounded, const Color(0xFFF97316)),
    _ => (Icons.chat_bubble_rounded, accent),
  };

  @override
  Widget build(BuildContext c) {
    final p = _p(c);
    final accent = _sqAccentFg(c);
    final groupTypes = _inboxGroups[filter] ?? const <String>{};
    final visible = rows
        .where(
          (v) =>
              filter == '全部' ||
              groupTypes.contains((v['type'] ?? '').toString()),
        )
        .toList();
    return _SquarePulseScope(
      child: JadeGlassPageScaffold(
        title: '广场消息',
        trailing: JadeGlassCircleButton(
          icon: Icons.tune_rounded,
          tooltip: '通知设置',
          onPressed: () async {
            try {
              final i = await _api('init');
              if (c.mounted) {
                await _open(c, _Preferences(data: i, notifications: true));
              }
            } catch (e) {
              if (c.mounted) _toast(c, e);
            }
          },
        ),
        body: RefreshIndicator(
          onRefresh: load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 48),
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final g in _inboxGroups.keys)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: _sqChannelTab(
                          c,
                          label: g,
                          icon: switch (g) {
                            '全部' => Icons.auto_awesome_rounded,
                            '互动' => Icons.chat_bubble_rounded,
                            '打赏' => Icons.workspace_premium_rounded,
                            '星圈' => Icons.hub_rounded,
                            _ => Icons.person_add_alt_1_rounded,
                          },
                          tint: switch (g) {
                            '互动' => const Color(0xFFEC4899),
                            '打赏' => const Color(0xFFF59E0B),
                            '星圈' => const Color(0xFF8B5CF6),
                            '关注' => const Color(0xFF0EA5E9),
                            _ => accent,
                          },
                          active: filter == g,
                          onTap: () => setState(() => filter = g),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${visible.length} 条通知',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(44, 32),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () async {
                        if (await _do(c, 'read', {})) load();
                      },
                      icon: const Icon(Icons.done_all_rounded, size: 16),
                      label: const Text('全部已读'),
                    ),
                  ],
                ),
              ),
              for (final n in visible)
                Builder(
                  builder: (_) {
                    final type = (n['type'] ?? '').toString();
                    final meta = _inboxMeta(type, accent);
                    final unread = n['read'] != true;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: JadeGlassCard(
                        radius: 18,
                        padding: const EdgeInsets.all(12),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () async {
                            if (!await _do(c, 'read', {'id': n['id']}) ||
                                !c.mounted) {
                              return;
                            }
                            if (n['hub'] != null && n['post'] == 0) {
                              await _open(c, const HubDirectory());
                            } else if (n['post'] > 0) {
                              await _open(c, _Detail(n['post']));
                            } else if (n['type'] == '粉丝') {
                              await _open(
                                c,
                                SquarePage(
                                  title: '作者主页',
                                  user: n['from'],
                                  channel: 'author',
                                ),
                              );
                            }
                            load();
                          },
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  _avatar(c, n['author'], size: 42),
                                  Positioned(
                                    right: -2,
                                    bottom: -2,
                                    child: Container(
                                      width: 19,
                                      height: 19,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: meta.$2,
                                        border: Border.all(
                                          color: p.glassCardBg,
                                          width: 1.5,
                                        ),
                                      ),
                                      child: Icon(
                                        meta.$1,
                                        size: 11,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      n['message'] ??
                                          "${n['author']['name']} · ${switch (type) {
                                            '更新' => '发布了新帖子',
                                            '采纳' => '采纳了你的回答',
                                            '连载更新' => '更新了你订阅的连载',
                                            '粉丝' => '关注了你',
                                            '赞' => '赞了你的内容',
                                            '转载' => '转载了你的帖子',
                                            '回复' => '回复了你的评论',
                                            '提及' => '提到了你',
                                            _ => '评论了你的帖子',
                                          }}",
                                      style: TextStyle(
                                        color: p.textPrimary,
                                        fontWeight: unread
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        height: 1.45,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        if (type.isNotEmpty) ...[
                                          _sqBadge(c, type, color: meta.$2),
                                          const SizedBox(width: 6),
                                        ],
                                        Expanded(
                                          child: Text(
                                            _time(n['stamp']),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: p.textSecondary,
                                              fontSize: 11.5,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              if (unread)
                                Padding(
                                  padding: const EdgeInsets.only(
                                    left: 8,
                                    top: 6,
                                  ),
                                  child: Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: accent,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              if (busy)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(18),
                    child: CircularProgressIndicator(),
                  ),
                )
              else if (error != '')
                _empty(c, error, retry: load)
              else if (before != null)
                TextButton(
                  onPressed: () => load(more: true),
                  child: const Text('查看更多'),
                )
              else if (visible.isEmpty)
                _empty(c, '还没有新消息'),
            ],
          ),
        ),
      ),
    );
  }
}

part of 'square.dart';

class _Profile extends StatelessWidget {
  const _Profile(this.a, this.reload);
  final Sq a;
  final VoidCallback reload;
  @override
  Widget build(BuildContext c) {
    final u = a['user'];
    final p = _p(c);
    return JadeGlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          _banner(c, a),
          const SizedBox(height: 8),
          Text(
            a['name'],
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text('@$u', style: TextStyle(color: p.textSecondary)),
          _signature(c, a),
          if ((a['bio'] ?? '') != '')
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(a['bio'], textAlign: TextAlign.center),
            ),
          if (u == _me)
            TextButton.icon(
              icon: const Icon(Icons.tune_rounded),
              label: const Text('装扮主页'),
              onPressed: () async {
                if (await _open<bool>(c, _EditProfile(a)) == true &&
                    c.mounted) {
                  reload();
                }
              },
            ),
          if (a['verified'] != '')
            Text('✓ ${a['verified']}', style: TextStyle(color: p.accentIcon)),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final e in const {
                'following': '关注',
                'fans': '粉丝',
                'posts': '帖子',
                'likes': '获赞',
              }.entries)
                TextButton(
                  onPressed: e.key == 'following' || e.key == 'fans'
                      ? () => _open(c, _People(e.key, u))
                      : null,
                  child: Text(
                    '${a[e.key]}\n${e.value}',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: p.textPrimary),
                  ),
                ),
            ],
          ),
          if (u != _me)
            Wrap(
              children: [
                _followButton(c, a, reload),
                TextButton(
                  onPressed: () => _report(c, user: u),
                  child: const Text('举报'),
                ),
                TextButton(
                  onPressed: () async {
                    if (await _prompt(c, '屏蔽该作者并取消双方关注？', danger: true) !=
                            null &&
                        c.mounted &&
                        await _edge(c, 'block', u) &&
                        c.mounted) {
                      Navigator.pop(c);
                    }
                  },
                  child: const Text('屏蔽'),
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
  Widget build(BuildContext c) => JadeGlassPageScaffold(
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
            child: JadeGlassCard(
              child: ListTile(
                leading: _avatar(c, a),
                title: Text(a['name']),
                subtitle: Text('@${a['user']}'),
                trailing: a['user'] == _me ? null : _followButton(c, a, load),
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
  );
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

  @override
  Widget build(BuildContext c) {
    final p = _p(c);
    return JadeGlassPageScaffold(
      title: widget.first
          ? '发现你的兴趣'
          : widget.notifications
          ? '通知设置'
          : '兴趣与隐私',
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 60),
        children: [
          if (widget.notifications) ...[
            const Text('站内提醒保存在广场消息中心。系统推送还需要手机允许通知。特别关注的作者默认发送系统提醒。'),
            for (final type in _types)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: JadeGlassCard(
                  child: Column(
                    children: [
                      SwitchListTile(
                        title: Text('$type · 站内提醒'),
                        value: !has('mute', type),
                        onChanged: (v) => edge('mute', type, !v),
                      ),
                      SwitchListTile(
                        title: const Text('同时系统推送'),
                        value: has('push', type),
                        onChanged: has('mute', type)
                            ? null
                            : (v) => edge('push', type, v),
                      ),
                    ],
                  ),
                ),
              ),
          ] else ...[
            JadeGlassCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.auto_awesome_rounded,
                    color: p.accentIcon,
                    size: 34,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '你想多看些什么？',
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    '可多选，随时可以调整。仅使用广场内的互动与浏览记录推荐内容。',
                    style: TextStyle(height: 1.6, color: p.textSecondary),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 9,
                    runSpacing: 6,
                    children: [
                      for (final t in widget.data['categories'])
                        _chip(
                          c,
                          t,
                          () => setState(() {
                            if (!chosen.add(t)) chosen.remove(t);
                          }),
                          active: chosen.contains(t),
                          icon: chosen.contains(t) ? Icons.check : null,
                        ),
                    ],
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('个性化推荐'),
                    subtitle: const Text('关闭后按发布时间排列'),
                    value: prefs['personal'] != false,
                    onChanged: (v) => setState(() => prefs['personal'] = v),
                  ),
                ],
              ),
            ),
            if (!widget.first) ...[
              const SizedBox(height: 12),
              JadeGlassCard(
                child: Column(
                  children: [
                    ListTile(
                      title: const Text('同城浏览'),
                      subtitle: Text(
                        (prefs['city'] ?? '') == '' ? '未选择城市' : prefs['city'],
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
                    SwitchListTile(
                      title: const Text('限制陌生人互动'),
                      subtitle: const Text('只允许我关注的人新增关注或评论'),
                      value: prefs['restricted'] == true,
                      onChanged: (v) => setState(() => prefs['restricted'] = v),
                    ),
                    for (final e in const {
                      'topic': '已关注话题',
                      'hideTag': '屏蔽话题',
                      'word': '屏蔽关键词',
                      'block': '已屏蔽作者',
                    }.entries)
                      ListTile(
                        title: Text(e.value),
                        subtitle: Wrap(
                          spacing: 5,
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
                            : IconButton(
                                icon: const Icon(Icons.add),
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
                    ListTile(
                      title: Text(
                        '重置推荐兴趣',
                        style: TextStyle(color: p.dangerFg),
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
            FilledButton(
              onPressed: save,
              child: Text(widget.first ? '开启探索' : '保存偏好'),
            ),
            if (widget.first)
              TextButton(
                onPressed: () => save(skip: true),
                child: const Text('暂时跳过'),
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

  @override
  Widget build(BuildContext c) {
    final p = _p(c);
    return JadeGlassPageScaffold(
      title: '广场消息',
      trailing: IconButton(
        tooltip: '通知设置',
        icon: const Icon(Icons.tune_rounded),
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
          padding: const EdgeInsets.all(14),
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final t in ['全部', ..._types])
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: _chip(
                        c,
                        t,
                        () => setState(() => filter = t),
                        active: filter == t,
                      ),
                    ),
                ],
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () async {
                  if (await _do(c, 'read', {})) load();
                },
                child: const Text('全部已读'),
              ),
            ),
            for (final n in rows.where(
              (v) => filter == '全部' || v['type'] == filter,
            ))
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: JadeGlassCard(
                  child: ListTile(
                    leading: _avatar(c, n['author']),
                    title: Text(
                      n['message'] ??
                          "${n['author']['name']} · ${switch (n['type']) {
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
                    ),
                    subtitle: Text(_time(n['stamp'])),
                    trailing: n['read'] == true
                        ? null
                        : Icon(Icons.circle, size: 10, color: p.accentIcon),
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
                  ),
                ),
              ),
            if (busy)
              const Center(child: CircularProgressIndicator())
            else if (error != '')
              _empty(c, error, retry: load)
            else if (before != null)
              TextButton(
                onPressed: () => load(more: true),
                child: const Text('查看更多'),
              )
            else if (rows.isEmpty)
              _empty(c, '还没有新消息'),
          ],
        ),
      ),
    );
  }
}

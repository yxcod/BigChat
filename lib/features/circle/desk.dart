part of 'circle.dart';

class _Desk extends StatefulWidget {
  const _Desk(this.api, this.announce, {this.initial});
  final _Api api;
  final ValueChanged<String>? announce;
  final Data? initial;
  @override
  State<_Desk> createState() => _DeskState();
}

class _DeskState extends State<_Desk> {
  late final String kind = widget.initial?['kind'] ?? 'home';
  late final int? id = widget.initial?['id'];
  final q = TextEditingController(),
      sender = TextEditingController(),
      note = TextEditingController();
  DateTime? date;
  int type = 0;
  bool busy = false, more = false, dirty = false;
  Data? result;
  String? error;
  Set<int> choices = {};
  Timer? timer;
  Data filters = {};
  bool get collection =>
      id == null && !['home', 'rank', 'search', 'marks'].contains(kind);
  bool get admin => result?['admin'] == true;
  bool get muted => result?['muted'] == true;
  _Api get api => widget.api;
  @override
  void initState() {
    super.initState();
    refresh();
    if (id != null || collection) {
      timer = Timer.periodic(const Duration(seconds: 6), (_) {
        if (ModalRoute.of(context)?.isCurrent == true &&
            WidgetsBinding.instance.lifecycleState ==
                AppLifecycleState.resumed &&
            result?['item']?['ended'] != true &&
            !['dice', 'wheel', 'truth'].contains(result?['item']?['kind'])) {
          refresh(quiet: true);
        }
      });
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    q.dispose();
    sender.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> refresh({bool quiet = false, bool append = false}) async {
    if (append) timer?.cancel();
    final key = collection ? 'items' : 'messages';
    final before = append
        ? (result?['next'] ?? _rows(result?[key]).last['id'])
        : null;
    await run(
      id != null
          ? 'item'
          : collection
          ? 'feed'
          : kind == 'home'
          ? 'rank'
          : kind,
      {
        if (id != null) 'id': id,
        if (collection) 'kind': kind,
        if (kind == 'search') ...filters,
        if (before != null) 'before': before,
      },
      quiet,
      append,
    );
  }

  Future<void> run(
    String op, [
    Data body = const {},
    bool quiet = false,
    bool append = false,
  ]) async {
    if (busy) {
      if (!quiet) _toast(context, '正在同步，请稍后再试');
      return;
    }
    busy = true;
    try {
      final data = await api.call(op, body);
      if (!mounted) return;
      if (op == 'mark') {
        busy = false;
        await refresh();
        return;
      }
      final Data? item = data['item'];
      if (item != null) {
        if (!dirty || op == 'vote') {
          choices = (item['mine'] as List? ?? []).cast<int>().toSet();
        }
        if (op == 'vote') {
          dirty = false;
          _toast(context, '投票已记录');
        }
        if ((op == 'join' &&
                (body['note'] == '' || note.text == body['note'])) ||
            (op == 'guess' && note.text == body['guess'])) {
          note.clear();
        }
        if (op == 'remind') {
          _toast(context, '已在未确认成员的群聊顶部提醒');
        }
      }
      if (collection || kind == 'search') {
        final key = collection ? 'items' : 'messages';
        final list = _rows(data[key]);
        more = data['next'] != null || list.length == (collection ? 12 : 30);
        if (append) data[key] = [..._rows(result?[key]), ...list];
      }
      setState(() {
        result = data;
        error = null;
      });
    } catch (e) {
      if (!mounted) return;
      if (result == null ||
          _me != api.actor ||
          '$e'.contains('权限') ||
          '$e'.contains('失效')) {
        setState(() {
          error = '$e';
          result = null;
        });
      } else if (!quiet) {
        _toast(context, '$e');
      }
    } finally {
      busy = false;
    }
  }

  void share(Data item) {
    final label = _tools[item['kind']]!.$1;
    final title = ['dice', 'wheel', 'truth'].contains(item['kind'])
        ? '点击查看结果'
        : (item['title'] as String).replaceAll(RegExp(r'[\r\n]+'), ' ');
    widget.announce?.call('【群互动 #${item['id']}】$label · $title');
  }

  Future<void> go(Data route) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => _Desk(api, widget.announce, initial: route),
      ),
    );
    if (mounted) refresh();
  }

  Future<void> create() async {
    final item = await Navigator.push<Data>(
      context,
      MaterialPageRoute(builder: (_) => _Editor(api, kind)),
    );
    if (item == null || !mounted) return;
    share(item);
    await go(item);
  }

  String label(String user) {
    for (final m in GlobalUtil().getGroupMembers(api.group!)) {
      if (m.userId == user && m.groupNickName.isNotEmpty) {
        return m.groupNickName;
      }
    }
    return user;
  }

  @override
  Widget build(BuildContext c) {
    final Data? item = result?['item'];
    final title = _tools[item?['kind'] ?? kind]?.$1 ?? '群互动';
    return JadeGlassPageScaffold(
      title: title,
      trailing: IconButton(
        tooltip: '刷新',
        onPressed: () => refresh(),
        icon: const Icon(Icons.refresh_rounded),
      ),
      body: result == null
          ? Center(
              child: error == null
                  ? const CircularProgressIndicator()
                  : TextButton(
                      onPressed: () => refresh(),
                      child: Text('$error · 点击重试'),
                    ),
            )
          : RefreshIndicator(
              onRefresh: refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 36),
                children: [
                  if (item != null)
                    ...detail(item)
                  else if (kind == 'home' || kind == 'rank')
                    ...growth()
                  else if (kind == 'marks') ...[
                    for (final k in ['pin', 'star']) ...[
                      _Heading(k == 'pin' ? '置顶消息' : '群精华'),
                      if (_rows(result![k]).isEmpty)
                        _Empty('群主或管理员可长按消息，选择「互动」添加'),
                      for (final m in _rows(result![k])) message(m, k),
                    ],
                  ] else if (kind == 'search')
                    ...search()
                  else ...[
                    if (!muted && (kind != 'notice' || admin))
                      _Panel(
                        child: ListTile(
                          leading: _Badge(_tools[kind]!.$2),
                          title: Text(
                            kind == 'dice'
                                ? '掷一次骰子'
                                : kind == 'notice'
                                ? '发布图文公告'
                                : '发起$title',
                          ),
                          subtitle: Text(
                            _games.contains(kind)
                                ? '全群可见 · 结果自动保存'
                                : '群成员可在这里查看与参与',
                          ),
                          trailing: const Icon(Icons.add_circle_rounded),
                          onTap: create,
                        ),
                      ),
                    _Heading('$title记录'),
                    if (_rows(result!['items']).isEmpty) const _Empty('还没有记录'),
                    for (final a in _rows(result!['items']))
                      _Panel(
                        child: ListTile(
                          onTap: () => go(a),
                          title: Text(
                            a['title'],
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            '${label(a["owner"])} · ${_date(a["at"])}',
                          ),
                          trailing: kind == 'notice'
                              ? Text(a['ack'] == true ? '已确认' : '待确认')
                              : a['ended'] == true
                              ? const Text('已结束')
                              : const Icon(Icons.chevron_right),
                        ),
                      ),
                  ],
                  if (more)
                    TextButton(
                      onPressed: () => refresh(append: true),
                      child: const Text('加载更多'),
                    ),
                ],
              ),
            ),
    );
  }

  List<Widget> growth() {
    final d = result!, users = _rows(d['users']);
    final me = users.firstWhere(
      (u) => u['account'] == _me,
      orElse: () => {'xp': 0},
    );
    final Data s = d['sign'];
    final xp = d['xp'] as int;
    final p = JadeGlassPalette.of(context);
    List<Data> sorted(String key) =>
        users.where((u) => (u[key] ?? 0) > 0).toList()
          ..sort((a, b) => (b[key] as int).compareTo(a[key]));
    final checked = sorted('signed').reversed.toList();
    return [
      _Panel(
        child: Padding(
          padding: const EdgeInsets.all(17),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const _Badge(Icons.auto_awesome_rounded),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      '群等级  Lv.${1 + xp ~/ 500}',
                      style: TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        color: p.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 15),
              LinearProgressIndicator(
                value: (xp % 500) / 500,
                borderRadius: BorderRadius.circular(8),
                minHeight: 7,
                color: p.accentIcon,
                backgroundColor: p.softChipBg,
              ),
              const SizedBox(height: 8),
              Text('全群 $xp 经验  ·  距升级还差 ${500 - xp % 500}'),
              const Divider(height: 28),
              Text('我的等级  Lv.${1 + me["xp"] ~/ 100}   ·   ${me["xp"]} 经验'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed: s['done'] == true ? null : () => run('sign'),
                    icon: const Icon(Icons.verified_rounded),
                    label: Text(s['done'] == true ? '今日已签到' : '签到 +10'),
                  ),
                  Text('连续 ${s['streak'] ?? 0} 天 · 今日 ${checked.length} 人'),
                ],
              ),
            ],
          ),
        ),
      ),
      if (kind == 'home') ...[
        for (final section in [false, true]) ...[
          _Heading(section ? '一起玩' : '群工具'),
          LayoutBuilder(
            builder: (c, b) {
              final cols =
                  b.maxWidth < 340 || MediaQuery.textScalerOf(c).scale(14) > 18
                  ? 2
                  : section
                  ? 4
                  : 3;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final e in _tools.entries.where(
                    (e) => _games.contains(e.key) == section,
                  ))
                    SizedBox(
                      width: (b.maxWidth - 8 * (cols - 1)) / cols,
                      child: _Panel(
                        child: InkWell(
                          onTap: () => go({'kind': e.key}),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 16,
                              horizontal: 3,
                            ),
                            child: Column(
                              children: [
                                _Badge(e.value.$2),
                                const SizedBox(height: 9),
                                Text(
                                  e.value.$1,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: p.textPrimary,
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
        ],
        _Panel(
          child: ListTile(
            onTap: () => go({'kind': 'rank'}),
            leading: const _Badge(Icons.emoji_events_rounded),
            title: const Text('群游戏排行榜'),
            subtitle: const Text('消灭 BUG · 你画我猜'),
            trailing: const Icon(Icons.chevron_right),
          ),
        ),
      ] else ...[
        const _Heading('群荣誉墙'),
        for (final badge in [
          ('talk', '昨日活跃之星'),
          ('streak', '连续签到达人'),
          ('wins', '猜画高手'),
          ('score', '消灭 BUG 冠军'),
        ])
          if (sorted(badge.$1).isNotEmpty)
            _Panel(
              child: ListTile(
                leading: const _Badge(Icons.military_tech_rounded),
                title: Text(badge.$2),
                subtitle: Text(sorted(badge.$1).first['name']),
              ),
            ),
        for (final table in [
          ('score', '消灭 BUG · 历史最高分'),
          ('wins', '你画我猜 · 猜中次数'),
          ('xp', '成员等级榜'),
          ('signed', '今日签到顺序'),
        ]) ...[
          _Heading(table.$2),
          Builder(
            builder: (c) {
              final members = table.$1 == 'signed' ? checked : sorted(table.$1);
              if (members.isEmpty) return const _Empty('等待第一位上榜成员');
              return _Panel(
                child: Column(
                  children: [
                    for (final (i, u) in members.indexed)
                      ListTile(
                        leading: Text(
                          '${i + 1}',
                          style: TextStyle(
                            color: p.accentIcon,
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        title: Text(u['name']),
                        subtitle: Text(
                          table.$1 == 'signed'
                              ? _date(u['signed'])
                              : table.$1 == 'xp'
                              ? 'Lv.${1 + u['xp'] ~/ 100}  ·  ${u['xp']} 经验'
                              : table.$1 == 'wins'
                              ? '${u['wins']} 次'
                              : '${u['score']} 分',
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ],
        const Text(
          '每天签到 +10 经验，发不同消息每天最多 +10，发起小游戏或猜中每次 +3、每天最多 +15。按北京时间结算，群经验为当前成员经验之和。群游戏榜展示现有成员的个人最高分。',
        ),
      ],
    ];
  }

  List<Widget> search() => [
    _Panel(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            _Field(q, '关键词'),
            _Field(sender, '发送人昵称或账号'),
            Wrap(
              spacing: 6,
              children: [
                for (int i = 0; i < _types.length; i++)
                  ChoiceChip(
                    label: Text(_types[i]),
                    selected: type == i,
                    onSelected: (_) => setState(() => type = i),
                  ),
              ],
            ),
            Wrap(
              spacing: 8,
              children: [
                TextButton.icon(
                  onPressed: () async {
                    final chosen = await showAppSheet<DateTime>(
                      context: context,
                      builder: (c) => AppSheet(
                        title: const Text('选择日期'),
                        content: CalendarDatePicker(
                          initialDate: date ?? DateTime.now(),
                          firstDate: DateTime(2000),
                          lastDate: DateTime.now(),
                          onDateChanged: (v) => Navigator.pop(c, v),
                        ),
                      ),
                    );
                    if (mounted && chosen != null) {
                      setState(() => date = chosen);
                    }
                  },
                  icon: const Icon(Icons.event),
                  label: Text(
                    date == null
                        ? '选择日期'
                        : DateFormat('yyyy-MM-dd').format(date!),
                  ),
                ),
                if (date != null)
                  IconButton(
                    onPressed: () => setState(() => date = null),
                    icon: const Icon(Icons.clear),
                  ),
                FilledButton(
                  onPressed: () {
                    filters = {
                      'q': q.text,
                      'sender': sender.text,
                      if (type != 0) 'type': type,
                      if (date != null) 'from': date!.millisecondsSinceEpoch,
                    };
                    refresh();
                  },
                  child: const Text('搜索'),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
    const _Heading('聊天记录'),
    if (_rows(result!['messages']).isEmpty) const _Empty('没有符合条件的消息'),
    for (final m in _rows(result!['messages'])) message(m, null),
  ];
  Widget message(Data m, String? mark) => _Panel(
    child: ListTile(
      title: Text(_summary(m), maxLines: 3, overflow: TextOverflow.ellipsis),
      subtitle: Text('${label(m["sender"])} · ${_date(m["at"])}'),
      onTap: () async {
        try {
          final d = await api.call('search', {'around': m['id']});
          if (!mounted) return;
          final target = GlobalKey();
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (target.currentContext != null) {
              Scrollable.ensureVisible(target.currentContext!, alignment: .45);
            }
          });
          await showAppSheet<void>(
            context: context,
            builder: (c) => AppSheet(
              title: const Text('原消息与上下文'),
              content: Column(
                children: [
                  for (final row in _rows(d['messages']).reversed)
                    ListTile(
                      key: row['id'] == m['id'] ? target : null,
                      selected: row['id'] == m['id'],
                      selectedTileColor: JadeGlassPalette.of(c).softChipBg,
                      title: Text(
                        '${label(row["sender"])} · ${_date(row["at"])}',
                      ),
                      subtitle: row['type'] == 2
                          ? _Picture(row)
                          : SelectableText(_summary(row)),
                    ),
                ],
              ),
            ),
          );
        } catch (e) {
          if (mounted) _toast(context, '$e');
        }
      },
      trailing: admin && mark != null
          ? IconButton(
              tooltip: '移除',
              icon: const Icon(Icons.remove_circle_outline),
              onPressed: () =>
                  run('mark', {'id': m['id'], 'kind': mark, 'on': false}),
            )
          : null,
    ),
  );
  List<Widget> detail(Data v) {
    final k = v['kind'], ended = v['ended'] == true;
    final options = (v['options'] as List? ?? []).cast<String>();
    final entries = _rows(v['entries']);
    final joined = entries.any((e) => e['user'] == _me);
    final owner = v['owner'] == _me;
    final act = !muted && !ended;
    return [
      _Panel(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${label(v['owner'])}  ·  ${_date(v['at'])}',
                style: TextStyle(
                  color: JadeGlassPalette.of(context).textSecondary,
                ),
              ),
              const SizedBox(height: 12),
              if (_games.contains(k)) ...[_Game(v), const SizedBox(height: 12)],
              if (k == 'draw' || !_games.contains(k))
                Text(
                  v['title'],
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              if (v['until'] != null)
                Text(ended ? '已结束' : '截止 ${_date(v["until"])}'),
              if (k == 'notice') ...[
                const SizedBox(height: 14),
                SelectableText(v['body']),
                if (v['photo'] != null) _Picture(v['photo']),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: v['ack'] == true
                      ? null
                      : () => run('ack', {'id': id}),
                  child: Text(v['ack'] == true ? '已确认' : '我已阅读并确认'),
                ),
                if (admin) ...[
                  Text(
                    '已确认 ${v["confirmed"].length} 人 · 待确认 ${v["pending"].length} 人',
                  ),
                  for (final key in ['confirmed', 'pending'])
                    if (v[key].isNotEmpty)
                      Text(
                        '${key == 'pending' ? '待确认' : '已确认'}  ${(v[key] as List).cast<String>().map(label).join('、')}',
                      ),
                  if (v['pending'].isNotEmpty && !muted)
                    OutlinedButton(
                      onPressed: () => run('remind', {'id': id}),
                      child: const Text('提醒未确认成员'),
                    ),
                ],
              ],
              if (k == 'poll') ...[
                const Divider(height: 28),
                Text(
                  '${v['multi'] ? '多选' : '单选'} · ${v['anonymous'] ? '匿名' : '公开'} · ${v['total']} 人参与',
                ),
                for (final (i, t) in options.indexed) ...[
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('$t  ·  ${v["counts"][i]} 票'),
                    value: choices.contains(i),
                    onChanged: !act
                        ? null
                        : (yes) => setState(() {
                            dirty = true;
                            if (!v['multi']) choices.clear();
                            if (yes == true) {
                              choices.add(i);
                            } else {
                              choices.remove(i);
                            }
                          }),
                  ),
                  LinearProgressIndicator(
                    value: v['counts'][i] / math.max(1, v['total']),
                    minHeight: 6,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  if (v['votes'] != null)
                    Text(
                      [
                        for (final e in (v['votes'] as Data).entries)
                          if (e.value.contains(i)) label(e.key),
                      ].join('、'),
                    ),
                ],
                const SizedBox(height: 18),
                if (act)
                  FilledButton(
                    onPressed: choices.isEmpty
                        ? null
                        : () => run('vote', {
                            'id': id,
                            'choices': choices.toList(),
                          }),
                    child: Text(v['mine'].isEmpty ? '提交投票' : '更新投票'),
                  ),
              ],
              if (k == 'chain') ...[
                _Heading('已有 ${entries.length} 人接龙'),
                for (final (i, e) in entries.indexed)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('${i + 1}. ${label(e['user'])}'),
                    subtitle: Text(e['note']),
                  ),
                if (act) ...[
                  _Field(note, '填写接龙内容'),
                  FilledButton(
                    onPressed: () {
                      if (note.text.trim().isNotEmpty) {
                        run('join', {'id': id, 'note': note.text});
                      }
                    },
                    child: Text(joined ? '更新内容' : '参加接龙'),
                  ),
                  if (joined)
                    TextButton(
                      onPressed: () => run('join', {'id': id, 'note': ''}),
                      child: const Text('退出接龙'),
                    ),
                ],
              ],
              if (k == 'draw') ...[
                if (v['word'] != null) Text('谜底 · ${v["word"]}'),
                if (v['winner'] != null)
                  Text('🎉 ${label(v["winner"])} 猜对了！')
                else if (v['last'] != null)
                  Text('${label(v["player"])} 猜了「${v["last"]}」'),
                if (act && !owner) ...[
                  _Field(note, '你的答案'),
                  FilledButton(
                    onPressed: () =>
                        run('guess', {'id': id, 'guess': note.text}),
                    child: const Text('猜一猜'),
                  ),
                ] else if (!ended)
                  const Text('等待群友猜中，5 分钟后揭晓'),
              ],
              if (act &&
                  (owner || admin) &&
                  ['poll', 'chain', 'draw'].contains(k))
                TextButton(
                  onPressed: () async {
                    if (await showAppDialog<bool>(
                              context: context,
                              builder: (c) => AppDialog(
                                title: const Text('提前结束活动？'),
                                content: const Text('结束后无法再参与。'),
                                actions: [
                                  AppModalAction(
                                    secondary: true,
                                    onPressed: () => Navigator.pop(c),
                                    child: const Text('取消'),
                                  ),
                                  AppModalAction(
                                    onPressed: () => Navigator.pop(c, true),
                                    child: const Text('结束'),
                                  ),
                                ],
                              ),
                            ) ==
                            true &&
                        mounted) {
                      run('close', {'id': id});
                    }
                  },
                  child: const Text('提前结束'),
                ),
            ],
          ),
        ),
      ),
      if (_games.contains(k) && !muted)
        OutlinedButton.icon(
          onPressed: () async {
            final item = await Navigator.push<Data>(
              context,
              MaterialPageRoute(builder: (_) => _Editor(api, k, seed: v)),
            );
            if (!mounted || item == null) return;
            share(item);
            await go(item);
          },
          icon: const Icon(Icons.replay_rounded),
          label: const Text('再玩一局'),
        ),
    ];
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext c) {
    final p = JadeGlassPalette.of(c);
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: JadeGlassCard(
        child: Material(
          color: Colors.transparent,
          child: Ink(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  p.accentIcon.withValues(alpha: .09),
                  Colors.transparent,
                  p.softChipBg.withValues(alpha: .28),
                ],
              ),
              border: Border(
                top: BorderSide(
                  color: Colors.white.withValues(alpha: p.isDark ? .15 : .65),
                ),
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.icon);
  final IconData icon;
  @override
  Widget build(BuildContext c) {
    final spec = ShopSkin.of(c).spec;
    final ink = Color.lerp(spec.accentLight, Colors.black, .18)!;
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(15),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(ink, Colors.white, .32)!, ink, spec.deep],
        ),
        border: Border.all(color: Colors.white38),
        boxShadow: [
          BoxShadow(
            color: ink.withValues(alpha: .28),
            blurRadius: 9,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Icon(icon, color: Colors.white, size: 24),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;
  @override
  Widget build(BuildContext c) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 13, 4, 12),
    child: Text(
      text,
      style: TextStyle(
        color: JadeGlassPalette.of(c).textPrimary,
        fontWeight: FontWeight.w800,
        fontSize: 18,
      ),
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);
  final String text;
  @override
  Widget build(BuildContext c) => _Panel(
    child: Padding(
      padding: const EdgeInsets.all(22),
      child: Center(child: Text(text)),
    ),
  );
}

class _Field extends StatelessWidget {
  const _Field(
    this.controller,
    this.title, {
    this.lines = 1,
    this.hide = false,
  });
  final TextEditingController controller;
  final String title;
  final int lines;
  final bool hide;
  @override
  Widget build(BuildContext c) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 9),
    child: TextField(
      controller: controller,
      minLines: lines,
      maxLines: lines == 1 ? 1 : 12,
      obscureText: hide,
      decoration: InputDecoration(
        labelText: title,
        filled: true,
        fillColor: JadeGlassPalette.of(c).softChipBg,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
  );
}

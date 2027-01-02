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
  final cover = h['cover'] ?? 0;
  final hue = [p.jadeTileBg, p.tealTileBg, p.slateTileBg, p.tealTileBg][cover];
  return Container(
    padding: EdgeInsets.all(large ? 20 : 13),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(20),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [hue, p.jadeTileBg, p.accentIcon.withValues(alpha: .13)],
      ),
      border: Border.all(color: p.accentIcon.withValues(alpha: .22)),
    ),
    child: Stack(
      children: [
        if (large)
          Positioned.fill(
            child: IgnorePointer(
              child: Opacity(
                opacity: .42,
                child: ShopSuiteAmbientLayer(suite: ShopSkin.of(c).suite),
              ),
            ),
          ),
        Positioned(
          right: -20,
          bottom: -32,
          child: Icon(
            [
              Icons.filter_drama,
              Icons.waves,
              Icons.blur_circular,
              Icons.rocket_launch,
            ][cover],
            size: 130,
            color: p.accentIcon.withValues(alpha: .09),
          ),
        ),
        Row(
          children: [
            Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [p.accentIcon.withValues(alpha: .22), p.jadeTileBg],
                ),
                border: Border.all(color: p.softChipBorder),
                boxShadow: [
                  BoxShadow(
                    color: p.accentIcon.withValues(alpha: .13),
                    blurRadius: 9,
                  ),
                ],
              ),
              child: Icon(
                h['closed'] == true
                    ? Icons.lock_rounded
                    : h['category'] == '游戏'
                    ? Icons.sports_esports_rounded
                    : Icons.hub_rounded,
                color: p.accentIcon,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${h['name']}${h['official'] == true ? '  · 官方' : ''}',
                    style: TextStyle(
                      fontSize: large ? 21 : 17,
                      fontWeight: FontWeight.w800,
                      color: p.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [
                      h['category'],
                      if (h['members'] != null) '${h['members']} 人',
                      if (h['closed'] == true) '私密',
                      if (_roles[h['role']] != null) _roles[h['role']],
                      if (h['state'] == 1) '审核中',
                      if (h['state'] == 2) '已冻结',
                    ].join(' · '),
                    style: TextStyle(color: p.textSecondary, fontSize: 12),
                  ),
                  const SizedBox(height: 5),
                  if ((h['bio'] ?? '') != '')
                    Text(
                      h['bio'],
                      maxLines: large ? 8 : 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.textPrimary, height: 1.4),
                    ),
                ],
              ),
            ),
            if (!large) Icon(Icons.chevron_right, color: p.accentIcon),
          ],
        ),
      ],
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
    return JadeGlassPageScaffold(
      title: '星圈',
      body: RefreshIndicator(
        onRefresh: load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(14),
          children: [
            JadeGlassCard(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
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
                            fontWeight: FontWeight.w800,
                            fontSize: 21,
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
                  TextFormField(
                    initialValue: query,
                    style: TextStyle(color: p.textPrimary),
                    onChanged: (s) => setState(() => query = s.trim()),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: '搜索圈名、标签或编号',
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
                            padding: const EdgeInsets.only(right: 7),
                            child: _chip(
                              c,
                              f,
                              () => setState(() => filter = f),
                              active: f == filter,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (busy) const LinearProgressIndicator(),
            if (error.isNotEmpty)
              TextButton(onPressed: load, child: Text('$error · 重试')),
            if (filter == '推荐' && query.isEmpty) ...[
              const SizedBox(height: 12),
              JadeGlassCard(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '七日话题榜',
                            style: TextStyle(
                              color: p.textPrimary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () async {
                            final t = await _prompt(c, '创建或参与话题', hint: '话题名称');
                            if (mounted && t != null && t.isNotEmpty) {
                              visit(SquareComposer(tag: t, initial: ''));
                            }
                          },
                          child: const Text('发起话题'),
                        ),
                      ],
                    ),
                    for (final x in (data['topics'] as List? ?? []).take(6))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        leading: Icon(
                          Icons.trending_up_rounded,
                          color: p.accentIcon,
                        ),
                        title: Text(
                          '#${x['tag']}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Text('${x['authors']} 人发帖'),
                        onTap: () => visit(
                          SquarePage(
                            title: '#${x['tag']}',
                            channel: 'topic',
                            tag: x['tag'],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
            if (!busy && rows.isEmpty)
              const Padding(
                padding: EdgeInsets.all(22),
                child: Center(child: Text('暂无匹配星圈，试试其他分类')),
              ),
            for (final h in rows)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => enter(h),
                  child: _hubArt(c, h),
                ),
              ),
          ],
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
    Widget field(String k, String label, int n, {bool list = false}) =>
        TextFormField(
          initialValue: list ? (d[k] as List? ?? []).join(' ') : d[k] ?? '',
          maxLength: n,
          minLines: 1,
          maxLines: 3,
          style: TextStyle(color: p.textPrimary),
          decoration: InputDecoration(labelText: label),
          onChanged: (v) => setState(
            () => d[k] = list
                ? v
                      .split(RegExp(r'[，,\s]+'))
                      .where((s) => s.isNotEmpty)
                      .toSet()
                      .toList()
                : v.trim(),
          ),
        );
    Widget flag(String k, String label) => SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      value: d[k] == true,
      onChanged: (v) => setState(() => d[k] = v),
    );
    return JadeGlassPageScaffold(
      title: widget.h == null ? '创建星圈' : '星圈设置',
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _hubArt(c, {...d, 'name': d['name'] ?? '你的星圈'}, large: true),
          const SizedBox(height: 12),
          JadeGlassCard(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              children: [
                Wrap(
                  spacing: 6,
                  children: [
                    for (int i = 0; i < 4; i++)
                      _chip(
                        c,
                        _covers[i],
                        () => setState(() => d['cover'] = i),
                        active: d['cover'] == i,
                      ),
                  ],
                ),
                if (widget.h == null) ...[
                  field('name', '星圈名称', 16),
                  field('tags', '兴趣标签 · 空格分隔，最多 5 个', 60, list: true),
                  ListTile(
                    title: const Text('兴趣分类'),
                    trailing: Text(d['category'] ?? '加载中'),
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
                    field('groups', '关联自己创建的群号 · 最多 6 个，空格分隔', 100, list: true),
                  flag('staffOnly', '仅圈主和管理员可发帖'),
                ],
                if (d['closed'] != true) flag('approval', '加入需要审核'),
                if (d['closed'] == true)
                  const Text('圈名、分类、简介和成员数量公开。帖子、附件与成员列表仅成员可见。'),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: busy ? null : submit,
            child: Text(widget.h == null ? '创建星圈' : '保存设置'),
          ),
        ],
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
    final members = rows.where(_joined).toList();
    return JadeGlassPageScaffold(
      title: '成员与活跃榜',
      body: RefreshIndicator(
        onRefresh: load,
        child: ListView(
          padding: const EdgeInsets.all(14),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            if (busy) const LinearProgressIndicator(),
            if (error != '')
              TextButton(onPressed: load, child: Text('$error · 重试')),
            if (mine != null)
              JadeGlassCard(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Lv.${mine['level']}   ${mine['xp']} 经验   ${mine['medal']}',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: p.accentIcon,
                        fontSize: 18,
                      ),
                    ),
                    Text(
                      "连续签到 ${mine['sign']?['streak'] ?? 0} 天 · 累计 ${mine['sign']?['total'] ?? 0} 天",
                    ),
                    const Text('每连续签到 7 天额外奖励 20 经验。有效发帖、评论、获赞和精华帖可提升等级。'),
                    Wrap(
                      spacing: 10,
                      children: [
                        FilledButton(
                          onPressed: mine['checked'] == true || busy
                              ? null
                              : () => act('sign'),
                          child: Text(
                            mine['checked'] == true ? '今天已签到' : '每日签到',
                          ),
                        ),
                        if (_staff(h))
                          TextButton(
                            onPressed: () async {
                              final u = await _prompt(
                                c,
                                '邀请加入星圈',
                                hint: '全信账号',
                              );
                              if (u != null && u != '') act('invite', user: u);
                            },
                            child: const Text('邀请成员'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            for (final x in [...rows.where((x) => !_joined(x)), ...members])
              ListTile(
                leading: _avatar(c, x),
                title: Text("${x['name']} · ${_roles[x['role']]}"),
                subtitle: Text(
                  _joined(x)
                      ? "第 ${members.indexOf(x) + 1} 名 · Lv.${x['level']} · ${x['xp']} 经验  ${x['hubTitle'] ?? ''} ${x['medal']}"
                      : x['user'],
                ),
                trailing: _staff(h) && x['user'] != _me && x['role'] != 'owner'
                    ? IconButton(
                        icon: const Icon(Icons.more_horiz),
                        onPressed: () => manage(x),
                      )
                    : null,
                onTap: () => _open(
                  c,
                  SquarePage(
                    title: x['name'],
                    channel: 'author',
                    user: x['user'],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

extension _CircleHeader on _SquareState {
  Widget hubHeader(BuildContext c, Sq h) {
    final p = _p(c);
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _hubArt(c, h, large: true),
        for (final pin in extra['pins'] ?? [])
          ListTile(
            dense: true,
            leading: Icon(Icons.push_pin_rounded, color: p.accentIcon),
            title: Text(
              pin['body'] == '' ? '查看置顶帖子' : pin['body'],
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            onTap: () => visit(_Detail(pin['id'])),
          ),
        if (h['notice'] != null && h['notice'] != '')
          ListTile(
            leading: Icon(Icons.campaign, color: p.accentIcon),
            title: Text(h['notice']),
          ),
        Wrap(
          spacing: 7,
          children: [
            if (_joined(h)) ...[
              if (h['staffOnly'] != true || _staff(h))
                _chip(c, '发帖', compose, active: true, icon: Icons.edit),
              _chip(c, '签到 · 成员榜', () => visit(_Roster(widget.hub!))),
              if (_staff(h))
                _chip(c, '管理', () => visit(_HubEditor(const [], h: h))),
              if (h['role'] != 'owner')
                _chip(c, '退出', () async {
                  if (await _prompt(c, '确认退出星圈？', danger: true) != null) {
                    send('leave');
                  }
                }),
              for (final g in h['groups'] ?? [])
                _chip(c, '申请加入群 $g', () async {
                  if (await _prompt(c, '向群主发送入群申请？') != null) {
                    send('groupApply', val: g);
                  }
                }),
            ] else if (h['role'] != 'request')
              _chip(
                c,
                h['approval'] == true ? '申请加入' : '加入星圈',
                () => send('join'),
                active: true,
              ),
            if ((h['rules'] ?? '') != '')
              _chip(c, '圈规', () => _prompt(c, h['rules'])),
            _chip(c, '圈内搜索', () async {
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
            }),
          ],
        ),
        Wrap(
          spacing: 7,
          children: [
            for (final e in const {
              'latest': '最新',
              'hot': '热门',
              'fine': '精华',
            }.entries)
              _chip(
                c,
                e.value,
                () => switchTab(e.key),
                active: channel == e.key,
              ),
          ],
        ),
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

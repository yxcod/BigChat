part of 'plans.dart';

const _prefix = '[计划导图] ';
bool isPlanCard(String? text) =>
    text != null &&
    text.startsWith(_prefix) &&
    RegExp(r'^[a-f0-9]{32}$').hasMatch(text.substring(_prefix.length));

class PlanCard extends StatelessWidget {
  final String content;
  const PlanCard(this.content, {super.key});
  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 286),
    child: _banner(
      context,
      '全信工具',
      '计划导图',
      '查看节点与完成进度',
      onTap: () =>
          _push(context, _Detail(token: content.substring(_prefix.length))),
    ),
  );
}

class _Contacts extends StatefulWidget {
  final bool groups;
  final List<String> exclude;
  const _Contacts({required this.groups, this.exclude = const []});
  @override
  State<_Contacts> createState() => _ContactsState();
}

class _ContactsState extends State<_Contacts> {
  String query = '';
  late List<InviteTarget> choices;
  @override
  void initState() {
    super.initState();
    choices = _friends();
    if (widget.groups) {
      final me = _me;
      void fill(Iterable groups) {
        choices = [
          ..._friends(),
          for (final g in groups)
            if (g.isActive == 1)
              InviteTarget('${g.groupId}', g.groupName, true, 0),
        ];
      }

      fill(GroupDataCache().loadGroups(me));
      getGroups(me)
          .then((list) {
            if (mounted && me == _me) setState(() => fill(list));
          })
          .catchError((_) {});
    }
  }

  @override
  Widget build(BuildContext c) {
    final targets = choices
        .where(
          (t) =>
              !widget.exclude.contains(t.id) &&
              (t.name.contains(query) || t.id.contains(query)),
        )
        .toList();
    return _page(widget.groups ? '选择聊天' : '邀请好友', [
      _card(
        TextField(
          decoration: _inputDecoration(
            c,
            hint: widget.groups ? '搜索好友或群聊' : '搜索好友',
            icon: Icons.search_rounded,
          ),
          onChanged: (v) => setState(() => query = v.trim()),
        ),
      ),
      _gap,
      if (targets.isEmpty) _small(c, '没有可选的联系人'),
      for (final t in targets) ...[
        JadeGlassCard(
          child: ListTile(
            leading: _planIconBadge(
              c,
              t.group ? Icons.groups_outlined : Icons.person_outline,
              themedKind: t.group
                  ? ShopThemedIconKind.groups
                  : ShopThemedIconKind.friends,
              size: 38,
              iconSize: 19,
            ),
            title: Text(t.name),
            subtitle: _small(c, '${t.group ? "群聊" : "好友"} · ${t.id}'),
            trailing: Icon(
              Icons.chevron_right_rounded,
              color: _p(c).textSecondary,
            ),
            onTap: () => Navigator.pop(c, t),
          ),
        ),
        _gap,
      ],
    ]);
  }
}

class _Share extends StatefulWidget {
  final PlanData plan;
  const _Share(this.plan);
  @override
  State<_Share> createState() => _ShareState();
}

class _ShareState extends State<_Share> {
  bool frozen = false, busy = false;
  final options = {
    'time': false,
    'place': false,
    'detail': false,
    'photos': false,
    'copy': false,
  };
  Future<void> send(bool moment) async {
    final c = context;
    final t = moment
        ? null
        : await _push<InviteTarget>(c, const _Contacts(groups: true));
    if (!c.mounted || (!moment && t == null)) return;
    final p = widget.plan;
    if (!await _confirm(
          c,
          '分享至${moment ? "好友动态" : t!.name}？',
          '${p["title"]} · ${frozen ? "当前快照" : "实时进度"}\n${moment ? "所有可见好友" : "该聊天的接收者"}可查看计划名称、节点标题和已勾选内容。',
          '确认分享',
        ) ||
        !mounted) {
      return;
    }
    setState(() => busy = true);
    String? token;
    try {
      final r = await _call('share', {
        'id': p['id'],
        'version': p['version'],
        'scope': moment
            ? 'moment'
            : t!.group
            ? 'group'
            : 'friend',
        'target': t?.id ?? '',
        'snapshot': frozen,
        ...options,
      });
      token = r['token'];
      final text = '$_prefix$token';
      if (moment) {
        await ServerMomentsRepository.instance.publish(
          MomentDraft(
            authorId: _me,
            authorName: _me,
            authorAvatarUrl: '',
            content: text,
            mediaPaths: const [],
            visibility: MomentVisibility.friendsOnly,
          ),
        );
      } else {
        await sendConversationCard(text, t!);
      }
      if (c.mounted) {
        _tip(c, '计划已分享');
        Navigator.pop(c);
      }
    } catch (e) {
      if (c.mounted) {
        _tip(c, token == null ? _error(e) : '未确认发送结果，请检查会话或动态，必要时在分享管理中撤回');
        if (token != null) Navigator.pop(c);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext c) {
    final p = widget.plan;
    return PopScope(
      canPop: !busy,
      child: AbsorbPointer(
        absorbing: busy,
        child: _page(
          '分享计划',
          [
            _tabs(
              c,
              ['实时进度', '当前快照'],
              frozen ? 1 : 0,
              (i) => setState(() {
                frozen = i == 1;
                if (frozen) options['photos'] = false;
              }),
              icons: const [Icons.sync_rounded, Icons.photo_camera_rounded],
            ),
            _gap,
            _small(c, frozen ? '只保留此刻的完成情况，之后的补记不会同步。' : '接收人打开卡片时可查看最新进度。'),
            _gap,
            _heading('公开内容预览'),
            _banner(
              c,
              frozen ? '当前快照' : '实时进度',
              p['title'],
              '完成 ${_progress(p)} / ${_nodes(p).length} 站',
              progress: _progress(p) / _nodes(p).length,
            ),
            _gap,
            _card(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final n in _nodes(p))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${n["title"]} · ${_status(n)}'),
                          if (options['time']!) _small(c, _date(n['due'])),
                          if (options['place']!) _small(c, n['place']),
                          if (options['detail']!) _small(c, n['detail']),
                          if (options['photos']! &&
                              n['marks'][_me]?['photo'] != null)
                            _small(c, '含我的打卡照片'),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            _heading('分享范围'),
            _card(
              Column(
                children: [
                  for (final e in {
                    'time': '截止时间',
                    'place': '地点与路线坐标',
                    'detail': '事项内容',
                    if (!frozen) 'photos': '我的打卡照片',
                    'copy': '允许复制为新计划',
                  }.entries)
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: Text(e.value),
                      value: options[e.key]!,
                      activeTrackColor: _p(c).accentIcon,
                      onChanged: (v) => setState(() => options[e.key] = v),
                    ),
                  _small(c, '默认不公开成员名单和个人记录。分享后可在计划详情底部撤回。'),
                ],
              ),
            ),
            _gap,
            _secondaryButton(
              c,
              '发布到好友动态',
              Icons.public_rounded,
              () => send(true),
              themedKind: ShopThemedIconKind.space,
            ),
          ],
          bottom: _button(
            c,
            busy ? '正在分享…' : '发送给好友或群聊',
            Icons.send_rounded,
            () => send(false),
            themedKind: ShopThemedIconKind.send,
          ),
        ),
      ),
    );
  }
}

part of 'plans.dart';

List<InviteTarget> _friends() {
  final items = <InviteTarget>[];
  for (final f in GlobalUtil().userInfoModel.friendListData ?? []) {
    final String id = f.userName ?? '';
    if (id.isEmpty || id == _me) continue;
    final name = [
      f.remarks,
      f.nickName,
      id,
    ].whereType<String>().firstWhere((v) => v.trim().isNotEmpty);
    items.add(InviteTarget(id, name, false, 0));
  }
  return items;
}

String _name(String account) => account == _me
    ? '我'
    : account == '*'
    ? '全员各自完成'
    : _friends().where((f) => f.id == account).firstOrNull?.name ?? account;

class _Editor extends StatefulWidget {
  final PlanData? draft;
  const _Editor({this.draft});
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late final title = TextEditingController(text: widget.draft?['title']);
  late final List<PlanData> nodes = [
    for (final n in widget.draft?['nodes'] ?? []) PlanData.from(n),
  ];
  late final List<String> invite = List<String>.from(
    widget.draft?['invite'] ?? [],
  );
  final owner = _me;
  final keyName = _draftKey;
  late String request = widget.draft?['request'] ?? _nonce();
  bool busy = false;
  String _nonce() => List.generate(
    4,
    (_) =>
        math.Random.secure().nextInt(1 << 30).toRadixString(16).padLeft(8, '0'),
  ).join();
  PlanData get data => {
    'request': request,
    'title': title.text.trim(),
    'invite': invite,
    'nodes': nodes,
  };
  void changed() {
    request = _nonce();
    StorageUtil.setString(keyName, jsonEncode(data));
    setState(() {});
  }

  @override
  void dispose() {
    title.dispose();
    super.dispose();
  }

  Future<void> add([int? index]) async {
    if (index == null && nodes.length >= 50) {
      _tip(context, '每个计划最多 50 站');
      return;
    }
    final item = await _push<PlanData>(
      context,
      _NodeEditor(
        original: index == null ? null : nodes[index],
        previous: nodes.lastOrNull?['due'],
        members: [owner, ...invite],
      ),
    );
    if (!mounted || item == null) return;
    if (index != null) nodes.removeAt(index);
    nodes.add(item);
    nodes.sort((a, b) => (a['due'] as int).compareTo(b['due']));
    changed();
  }

  Future<void> publish() async {
    if (title.text.trim().isEmpty || nodes.isEmpty) {
      _tip(context, '请填写计划名并添加至少一个节点');
      return;
    }
    int last = DateTime.now().millisecondsSinceEpoch;
    for (final node in nodes) {
      if (node['due'] <= last) {
        _tip(context, '请修改「${node["title"]}」的时间，各站需在未来且时间不能重复');
        return;
      }
      last = node['due'];
    }
    if (owner != _me) return;
    if (invite.isNotEmpty &&
        !await _confirm(
          context,
          '发出共同计划邀请？',
          '将通过系统通知邀请 ${invite.length} 位好友。加入后可查看全部节点、地点和打卡照片。',
          '创建并邀请',
        )) {
      return;
    }
    if (!mounted || busy) return;
    setState(() => busy = true);
    try {
      final r = await _call('create', data);
      await StorageUtil.remove(keyName);
      if (mounted) Navigator.pop(context, r['id']);
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        _tip(context, _error(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context;
    return PopScope(
      canPop: !busy,
      child: AbsorbPointer(
        absorbing: busy,
        child: _page(
          '新建计划',
          [
            _banner(
              c,
              '我的行程 · ${nodes.length} 站',
              title.text.trim().isEmpty ? '这次想做什么？' : title.text.trim(),
              invite.isEmpty
                  ? '个人计划 · 自动保存到本机'
                  : '共同计划 · 将邀请 ${invite.length} 人',
            ),
            _gap,
            _card(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: title,
                    maxLength: 40,
                    decoration: _inputDecoration(
                      c,
                      label: '计划名称',
                      hint: '例如，周末环湖骑行',
                      icon: Icons.edit_rounded,
                    ),
                    onChanged: (_) => changed(),
                  ),
                  const SizedBox(height: 6),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: _planIconBadge(
                      c,
                      Icons.group_add_outlined,
                      themedKind: ShopThemedIconKind.addFriend,
                      size: 38,
                      iconSize: 19,
                    ),
                    title: const Text('邀请好友一起完成'),
                    subtitle: _small(c, '最多邀请 12 位，接受后可参与'),
                    trailing: Icon(
                      Icons.chevron_right_rounded,
                      color: _p(c).textSecondary,
                    ),
                    onTap: () async {
                      if (invite.length >= 12) {
                        _tip(c, '已达邀请上限');
                        return;
                      }
                      final t = await _push<InviteTarget>(
                        c,
                        _Contacts(groups: false, exclude: invite),
                      );
                      if (mounted && t != null) {
                        invite.add(t.id);
                        changed();
                      }
                    },
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final a in invite)
                        InputChip(
                          backgroundColor: _p(c).tealTileBg,
                          side: BorderSide(
                            color: ShopSkin.of(c).spec
                                .accent(
                                  Theme.of(c).brightness == Brightness.dark,
                                )
                                .withValues(alpha: 0.30),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          label: Text(_name(a)),
                          onDeleted: () {
                            invite.remove(a);
                            for (final n in nodes) {
                              if (n['who'] == a) n['who'] = owner;
                            }
                            changed();
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),
            _heading('计划节点'),
            _small(c, '按截止时间自动排列 · 点击节点可编辑'),
            _gap,
            for (int i = 0; i < nodes.length; i++) ...[
              JadeGlassCard(
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  leading: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: ShopSkin.of(c).spec.balanceGradient,
                      ),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: ShopSkin.of(
                            c,
                          ).spec.balanceGradient.last.withValues(alpha: 0.30),
                          blurRadius: 6,
                        ),
                      ],
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '${i + 1}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  title: Text(nodes[i]['title']),
                  subtitle: _small(
                    c,
                    '${_date(nodes[i]["due"])} · ${_name(nodes[i]["who"])}\n${nodes[i]["place"]}',
                  ),
                  onTap: () => add(i),
                  trailing: _circleIconBtn(
                    c,
                    Icons.delete_outline_rounded,
                    () async {
                      if (await _confirm(
                            c,
                            '移除节点？',
                            nodes[i]['title'],
                            '移除',
                            danger: true,
                          ) &&
                          mounted) {
                        nodes.removeAt(i);
                        changed();
                      }
                    },
                    tooltip: '移除节点',
                    danger: true,
                  ),
                ),
              ),
              _gap,
            ],
            _secondaryButton(
              c,
              '添加节点',
              Icons.add_circle_outline_rounded,
              () => add(),
            ),
            _gap,
            _small(c, '创建后将按各站时间提醒。最后一站到期后自动归档，仍可补记结果。'),
          ],
          bottom: _button(
            c,
            busy ? '正在创建…' : '生成计划导图',
            Icons.auto_awesome_outlined,
            busy ? null : publish,
          ),
        ),
      ),
    );
  }
}

class _NodeEditor extends StatefulWidget {
  final PlanData? original;
  final int? previous;
  final List<String> members;
  const _NodeEditor({this.original, this.previous, required this.members});
  @override
  State<_NodeEditor> createState() => _NodeState();
}

class _NodeState extends State<_NodeEditor> {
  late final title = TextEditingController(text: widget.original?['title']);
  late final place = TextEditingController(text: widget.original?['place']);
  late final detail = TextEditingController(text: widget.original?['detail']);
  late int due =
      widget.original?['due'] ??
      ((math.max(DateTime.now().millisecondsSinceEpoch, widget.previous ?? 0) ~/
                  60000 +
              60) *
          60000);
  late String who =
      widget.original?['who'] ?? (widget.members.length > 1 ? '*' : _me);
  late int lead = widget.original?['lead'] ?? 0;
  late PlanData? point = widget.original?['lat'] == null
      ? null
      : widget.original;
  @override
  void dispose() {
    title.dispose();
    place.dispose();
    detail.dispose();
    super.dispose();
  }

  Future<void> pickDate() async {
    final now = DateTime.now();
    final current = DateTime.fromMillisecondsSinceEpoch(due);
    final day = await showDatePicker(
      context: context,
      firstDate: now,
      lastDate: now.add(const Duration(days: 1825)),
      initialDate: current.isBefore(now) ? now : current,
      helpText: '截止日期',
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
      helpText: '截止时间',
    );
    if (time != null && mounted) {
      setState(
        () => due = DateTime(
          day.year,
          day.month,
          day.day,
          time.hour,
          time.minute,
        ).millisecondsSinceEpoch,
      );
    }
  }

  void save() {
    if (title.text.trim().isEmpty) {
      _tip(context, '请填写节点名称');
      return;
    }
    if (due <= DateTime.now().millisecondsSinceEpoch) {
      _tip(context, '截止时间需晚于现在');
      return;
    }
    Navigator.pop(context, <String, dynamic>{
      'title': title.text.trim(),
      'due': due,
      'lead': lead,
      'place': place.text.trim(),
      'detail': detail.text.trim(),
      'who': who,
      if (point != null) ...{'lat': point!['lat'], 'lng': point!['lng']},
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context;
    return _page(
      widget.original == null ? '添加节点' : '编辑节点',
      [
        _card(
          Column(
            children: [
              TextField(
                controller: title,
                maxLength: 40,
                decoration: _inputDecoration(
                  c,
                  label: '节点名称',
                  hint: '例如，在湖边集合',
                  icon: Icons.flag_rounded,
                ),
              ),
              const SizedBox(height: 6),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: _planIconBadge(
                  c,
                  Icons.schedule_rounded,
                  size: 38,
                  iconSize: 19,
                ),
                title: const Text('截止时间'),
                subtitle: Text(_date(due, 'yyyy年MM月dd日 HH:mm')),
                onTap: pickDate,
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: _p(c).textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<int>(
                initialValue: lead,
                isExpanded: true,
                borderRadius: BorderRadius.circular(16),
                decoration: _inputDecoration(
                  c,
                  label: '提醒时间',
                  icon: Icons.notifications_active_outlined,
                ),
                items: [
                  for (final t in [0, 10, 30, 60, 1440])
                    DropdownMenuItem(
                      value: t,
                      child: Text(
                        t == 0 ? '到期时' : '提前${t == 1440 ? "一天" : " $t 分钟"}及到期时',
                      ),
                    ),
                ],
                onChanged: (v) => lead = v!,
              ),
              if (widget.members.length > 1) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: who,
                  isExpanded: true,
                  borderRadius: BorderRadius.circular(16),
                  decoration: _inputDecoration(
                    c,
                    label: '由谁完成',
                    icon: Icons.people_outline_rounded,
                  ),
                  items: [
                    for (final a in ['*', ...widget.members])
                      DropdownMenuItem(
                        value: a,
                        child: Text(_name(a), overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => who = v!,
                ),
              ],
            ],
          ),
        ),
        _gap,
        _card(
          Column(
            children: [
              TextField(
                controller: place,
                maxLength: 100,
                onChanged: (_) => setState(() => point = null),
                decoration: _inputDecoration(
                  c,
                  label: '地点（选填）',
                  hint: '输入文字或在下方选点',
                  icon: Icons.place_outlined,
                ),
              ),
              const SizedBox(height: 4),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: _planIconBadge(
                  c,
                  Icons.map_outlined,
                  themedKind: ShopThemedIconKind.nearby,
                  size: 38,
                  iconSize: 19,
                ),
                title: Text(point == null ? '从百度地图选点' : '已加入地图路线'),
                subtitle: point == null
                    ? null
                    : const Text('查看地图路线时，会将所选站点坐标发给百度地图进行规划。'),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: _p(c).textSecondary,
                ),
                onTap: () async {
                  final value = await _push<PlanData>(
                    c,
                    _PointSearch(place.text),
                  );
                  if (value != null && mounted) {
                    setState(() {
                      place.text = value['place'];
                      point = value;
                    });
                  }
                },
              ),
              const SizedBox(height: 8),
              TextField(
                controller: detail,
                minLines: 3,
                maxLines: 6,
                maxLength: 500,
                decoration: _inputDecoration(
                  c,
                  label: '事项内容（选填）',
                  hint: '写下要完成的事，或需要携带的物品',
                ),
              ),
            ],
          ),
        ),
      ],
      bottom: _button(c, '保存节点', Icons.check, save),
    );
  }
}

part of 'plans.dart';

class _Detail extends StatefulWidget {
  final String? id, token;
  final int? station;
  const _Detail({this.id, this.token, this.station});
  @override
  State<_Detail> createState() => _DetailState();
}

class _DetailState extends State<_Detail> {
  PlanData? plan;
  String? error;
  int mode = 0;
  // Keep only the current plan's route in memory across tabs and status refreshes.
  TripPlanner? route;
  void syncRoute() {
    final data = plan;
    final stops = data == null || data['pending'] == true
        ? <StopPoint>[]
        : mappedStops(_nodes(data));
    if (route?.matches(stops) == true) return;
    route?.dispose();
    route = TripPlanner(stops, lookup: planMapOverride?.lookup);
  }

  Timer? timer;
  bool busy = false;
  bool get shared => widget.token != null;
  PlanData get key => shared ? {'token': widget.token} : {'id': widget.id};
  @override
  void initState() {
    super.initState();
    load();
    timer = Timer.periodic(const Duration(seconds: 25), (_) {
      if (ModalRoute.of(context)?.isCurrent == true &&
          !busy &&
          plan?['snapshot'] != true &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        load();
      }
    });
  }

  @override
  void dispose() {
    route?.dispose();
    timer?.cancel();
    super.dispose();
  }

  int epoch = 0;
  bool openedStation = false;
  Future<void> load() async {
    final g = ++epoch;
    try {
      final result = await _call(shared ? 'view' : 'get', key);
      if (mounted && g == epoch) {
        setState(() {
          plan = result['plan'];
          syncRoute();
          error = null;
        });
        final index = (widget.station ?? 0) - 1;
        if (!openedStation &&
            index >= 0 &&
            plan?['pending'] != true &&
            index < _nodes(plan!).length) {
          openedStation = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted &&
                plan != null &&
                ModalRoute.of(context)?.isCurrent == true) {
              node(index);
            }
          });
        }
      }
    } catch (e) {
      if (mounted && g == epoch) {
        setState(() {
          error = _error(e);
          if (e is _Failure || shared) {
            plan = null;
            syncRoute();
          }
        });
      }
    }
  }

  Future<void> change(String op, [PlanData extra = const {}]) async {
    if (busy || !mounted) return;
    setState(() => busy = true);
    try {
      await _call(op, {...key, 'version': plan?['version'], ...extra});
      if (!mounted) return;
      if (op == 'decline') {
        Navigator.pop(context);
        return;
      }
      await load();
    } catch (e) {
      if (mounted) {
        _tip(context, _error(e));
        await load();
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> duplicate() async {
    if (_draft() != null &&
        !await _confirm(
          context,
          '替换草稿？',
          '将复制节点内容并重新安排时间，不复制成员、照片与打卡。',
          '继续',
        )) {
      return;
    }
    if (!mounted) return;
    final copy = plan!;
    final nodes = _nodes(copy);
    final start =
        DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
        60000 *
        60000;
    final newPlan = <String, dynamic>{
      'title': copy['title'],
      'nodes': [
        for (int i = 0; i < nodes.length; i++)
          {
            'title': nodes[i]['title'],
            'detail': nodes[i]['detail'] ?? '',
            'place': nodes[i]['place'] ?? '',
            'lead': 0,
            'who': _me,
            if (nodes[i]['lat'] != null) ...{
              'lat': nodes[i]['lat'],
              'lng': nodes[i]['lng'],
            },
            'due':
                start +
                (nodes.first['due'] == null
                    ? i * 3600000
                    : (nodes[i]['due'] as int) - (nodes.first['due'] as int)),
          },
      ],
    };
    final id = await _push<String>(context, _Editor(draft: newPlan));
    if (mounted && id != null) await openPlan(context, id);
  }

  Future<void> preview(String file) async {
    try {
      final r = await _call(shared ? 'image' : 'photo', {...key, 'file': file});
      if (!mounted) return;
      await _push(
        context,
        Scaffold(
          backgroundColor: const Color(0xFF0A0D12),
          body: Stack(
            children: [
              Positioned.fill(
                child: InteractiveViewer(
                  maxScale: 5,
                  child: Center(
                    child: Image.memory(
                      base64Decode(r['photo']),
                      errorBuilder: (_, _, _) => const Text(
                        '照片无法显示',
                        style: TextStyle(color: Colors.white70),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                    child: Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.14),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.24),
                            ),
                          ),
                          child: IconButton(
                            onPressed: () => Navigator.pop(context),
                            padding: EdgeInsets.zero,
                            icon: const Icon(
                              Icons.arrow_back_ios_new_rounded,
                              size: 17,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.20),
                            ),
                          ),
                          child: const Text(
                            '打卡照片',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    } catch (e) {
      if (mounted) _tip(context, _error(e));
    }
  }

  Future<void> shift() async {
    const options = [
      ('半小时', '轻度微调', 30),
      ('1 小时', '堵车 / 等位', 60),
      ('1 天', '改日再行', 1440),
      ('1 周', '下周顺延', 10080),
    ];
    final minutes = await showAppSheet<int>(
      context: context,
      builder: (ctx) {
        final p = _p(ctx);
        return AppSheet(
          title: const Text('顺延后续节点'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _small(ctx, '统一调整所有尚未到期的截止时间，已到期的节点保持不变。'),
              const SizedBox(height: 14),
              GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 2,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 2.15,
                children: [
                  for (final (label, hint, value) in options)
                    Material(
                      color: p.softChipBg,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(color: p.softChipBorder, width: 1),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => Navigator.pop(ctx, value),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                label,
                                style: TextStyle(
                                  color: p.accentIcon,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                hint,
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
    if (minutes != null) await change('shift', {'minutes': minutes});
  }

  Future<void> node(int index) async {
    final p = plan!, n = _nodes(p)[index];
    final canMark = !shared && (n['assigned'] as List).contains(_me);
    final mine = n['marks']?[_me];
    final action = await showAppSheet<String>(
      context: context,
      builder: (ctx) => AppSheet(
        title: Text('${index + 1} · ${n['title']}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _small(
              ctx,
              '${_status(n)}${n["due"] == null ? "" : " · ${_date(n['due'], 'yyyy.MM.dd HH:mm')}"}',
            ),
            if ((n['place'] ?? '').isNotEmpty) ...[
              _gap,
              Text('地点 · ${n["place"]}'),
            ],
            if ((n['detail'] ?? '').isNotEmpty) ...[_gap, Text(n['detail'])],
            if (!shared) ...[
              _heading('打卡情况'),
              if (n['count'] == 0) _small(ctx, '等待 ${_name(n["who"])} 接受邀请'),
              for (final id in n['assigned']) _checkin(ctx, n, id),
            ] else ...[
              _gap,
              _small(ctx, '${n["done"]} / ${n["count"]} 人完成'),
              for (final f in n['photos'])
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: _actionPill(
                      ctx,
                      '查看打卡照片',
                      Icons.photo_library_outlined,
                      () => preview(f),
                      compact: true,
                    ),
                  ),
                ),
            ],
            if (canMark) ...[
              _gap,
              _small(ctx, '照片对参与者可见。发起人仅能分享自己的照片。'),
              const SizedBox(height: 6),
              for (final e in {
                'gallery': ('从相册选照片并完成', Icons.photo_library_outlined),
                'camera': ('拍照并完成', Icons.photo_camera_outlined),
                'miss': ('标记未完成', Icons.cancel_outlined),
                if (mine != null) 'undo': ('撤销打卡', Icons.undo_rounded),
                if (mine?['photo'] != null)
                  'remove': ('移除照片', Icons.delete_outline_rounded),
              }.entries)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => Navigator.pop(ctx, e.key),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: _p(ctx).glassCardBg.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: _p(ctx).glassCardBorder,
                            width: 0.9,
                          ),
                        ),
                        child: Row(
                          children: [
                            _planIconBadge(
                              ctx,
                              e.value.$2,
                              size: 32,
                              iconSize: 16,
                              color: e.key == 'miss' || e.key == 'remove'
                                  ? _p(ctx).dangerFg
                                  : null,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                e.value.$1,
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 18,
                              color: _p(ctx).textSecondary,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ],
        ),
        actions: [
          AppModalAction(
            onPressed: () => Navigator.pop(ctx, canMark ? 'done' : null),
            child: Text(
              canMark ? (n['status'] == 'late' ? '补记完成' : '标记完成') : '知道了',
            ),
          ),
        ],
      ),
    );
    if (!mounted || action == null || !canMark) return;
    String? photo;
    if (action == 'gallery' || action == 'camera') {
      try {
        final selected = await ImagePicker().pickImage(
          source: action == 'gallery'
              ? ImageSource.gallery
              : ImageSource.camera,
          maxWidth: 1280,
          maxHeight: 1280,
          imageQuality: 74,
          requestFullMetadata: false,
        );
        if (selected == null) return;
        final bytes = planJpeg(await selected.readAsBytes());
        if (bytes.length > 750000) throw const _Failure('照片较大，请选择较小的照片');
        photo = base64Encode(bytes);
      } catch (e) {
        if (mounted) {
          _tip(context, e is _Failure ? e.message : '无法读取照片，请检查相机或相册权限');
        }
        return;
      }
    }
    if (!mounted) return;
    if (mine?['photo'] != null &&
        action != 'done' &&
        !await _confirm(context, '更新打卡记录？', '原打卡照片会被移除。', '继续')) {
      return;
    }
    await change('mark', {
      'index': index,
      'version': p['version'],
      'status': ['miss', 'undo'].contains(action) ? action : 'done',
      if (photo != null) 'photo': photo,
      if (action == 'remove') 'removePhoto': true,
    });
  }

  Widget _checkin(BuildContext ctx, PlanData n, String id) {
    final mark = n['marks'][id];
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(_name(id)),
      subtitle: _small(
        ctx,
        mark == null
            ? '尚未打卡'
            : '${mark["status"] == "done" ? "已完成" : "未完成"} · ${mark["at"] > n["due"] ? "补记 " : ""}${_date(mark["at"])}',
      ),
      trailing: mark?['photo'] == null
          ? null
          : _circleIconBtn(
              ctx,
              Icons.photo_outlined,
              () => preview(mark['photo']),
              tooltip: '查看打卡照片',
            ),
    );
  }

  Widget tile(BuildContext c, int i, PlanData n, bool last) {
    final skin = ShopSkin.of(c);
    final dark = Theme.of(c).brightness == Brightness.dark;
    final done = n['status'] == 'done';
    final active = done || n['status'] == 'todo';
    final ink = active ? skin.spec.accent(dark) : _p(c).dangerFg;
    final hi = active ? skin.spec.highlight : _p(c).dangerFg;
    final due = n['due'];
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (due != null)
            SizedBox(
              width: 61,
              child: Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      child: Text(
                        _date(due, 'HH:mm'),
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: done ? ink : null,
                        ),
                      ),
                    ),
                    FittedBox(child: _small(c, _date(due, 'MM.dd'))),
                  ],
                ),
              ),
            ),
          SizedBox(
            width: 30,
            child: Column(
              children: [
                Container(
                  width: 2.2,
                  height: 14,
                  decoration: i == 0
                      ? null
                      : BoxDecoration(
                          borderRadius: BorderRadius.circular(2),
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              _p(c).divider,
                              ink.withValues(alpha: 0.55),
                            ],
                          ),
                        ),
                ),
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: done
                        ? LinearGradient(colors: skin.spec.balanceGradient)
                        : null,
                    color: done
                        ? null
                        : ink.withValues(alpha: dark ? 0.22 : 0.12),
                    border: Border.all(
                      color: done ? hi.withValues(alpha: 0.75) : ink,
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: ink.withValues(alpha: done ? 0.36 : 0.18),
                        blurRadius: 8,
                      ),
                    ],
                  ),
                  child: Icon(
                    done
                        ? Icons.check_rounded
                        : active
                        ? Icons.flag_rounded
                        : Icons.access_time_filled_rounded,
                    size: 13.5,
                    color: done ? Colors.white : ink,
                  ),
                ),
                Expanded(
                  child: Container(
                    width: 2.2,
                    decoration: last
                        ? null
                        : BoxDecoration(
                            borderRadius: BorderRadius.circular(2),
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                ink.withValues(alpha: 0.55),
                                _p(c).divider,
                              ],
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12, left: 5),
              child: GestureDetector(
                onTap: () => node(i),
                child: _card(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        n['title'],
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if ((n['place'] ?? '').isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Icon(
                              Icons.place_outlined,
                              size: 14,
                              color: ink.withValues(alpha: 0.85),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                n['place'],
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: _p(c).textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (!shared && plan!['people'].length > 1)
                        _small(
                          c,
                          '${_name(n["who"])} · ${n["done"]}/${n["count"]}',
                        ),
                      const SizedBox(height: 9),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 7,
                        runSpacing: 6,
                        children: [
                          _statusPill(
                            c,
                            _status(n),
                            ink,
                            icon: done
                                ? Icons.check_circle_rounded
                                : active
                                ? Icons.schedule_rounded
                                : Icons.error_outline_rounded,
                          ),
                          if (n['photos'].isNotEmpty)
                            _statusPill(
                              c,
                              '照片',
                              ink,
                              icon: Icons.image_outlined,
                            ),
                          if (!shared &&
                              n['assigned'].contains(_me) &&
                              n['marks'][_me] == null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3.5,
                              ),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    ink.withValues(alpha: dark ? 0.28 : 0.14),
                                    hi.withValues(alpha: dark ? 0.18 : 0.20),
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: ink.withValues(alpha: 0.36),
                                  width: 0.9,
                                ),
                              ),
                              child: Text(
                                n['status'] == 'late' ? '去补记 ›' : '去打卡 ›',
                                style: TextStyle(
                                  color: ink,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext c) {
    final p = plan;
    if (p == null) {
      return _page('计划详情', [
        if (error == null)
          const Center(child: CircularProgressIndicator())
        else
          _card(
            Column(
              children: [
                Text(error!),
                const SizedBox(height: 12),
                _actionPill(c, '重新加载', Icons.refresh_rounded, load),
              ],
            ),
          ),
      ]);
    }
    if (p['pending'] == true && p['ended'] == true) {
      return _page(
        '共同计划邀请',
        [_banner(c, '来自 ${_name(p["owner"])}', p['title'], '计划已结束，无法再加入')],
        bottom: _button(
          c,
          '移除邀请',
          Icons.clear,
          busy ? null : () => change('decline'),
        ),
      );
    }
    if (p['pending'] == true) {
      return _page(
        '共同计划邀请',
        [
          _banner(
            c,
            '${_name(p["owner"])} 邀请你参加',
            p['title'],
            '共 ${p["count"]} 个节点',
          ),
          _gap,
          _card(const Text('加入后，可查看计划内容与地点。你的打卡结果和照片将对计划参与者可见，普通分享卡仅展示汇总进度。')),
          _gap,
          Align(
            alignment: Alignment.centerLeft,
            child: _actionPill(
              c,
              '拒绝邀请',
              Icons.close_rounded,
              busy ? null : () => change('decline'),
              danger: true,
            ),
          ),
        ],
        bottom: _button(
          c,
          '加入计划',
          Icons.group_add_outlined,
          busy ? null : () => change('join'),
        ),
      );
    }
    final nodes = _nodes(p);
    final own = p['owner'] == _me && !shared;
    final done = _progress(p), ended = p['ended'] == true;
    final late = nodes.where((n) => n['status'] == 'late').length;
    final next = nodes.where((n) => n['status'] == 'todo').firstOrNull;
    return _page(
      ended ? '计划回顾' : '计划导图',
      [
        if (busy) const LinearProgressIndicator(),
        if (error != null) _small(c, error!),
        _banner(
          c,
          '${shared ? (p["snapshot"] == true ? "分享快照" : "实时分享") : "${p["people"].length} 人计划"} · ${ended ? "已结束" : "进行中"}',
          p['title'],
          '完成 $done / ${nodes.length} 站 · ${(done * 100 / nodes.length).round()}%',
          progress: done / nodes.length,
        ),
        _gap,
        if (ended || late > 0) ...[
          _card(
            Text(
              '已完成 $done 站  ·  未完成 ${nodes.length - done - late} 站  ·  超时 $late 站${shared ? "" : "\n点击任意一站可查看或补记结果。"}',
            ),
          ),
          _gap,
        ] else if (next != null) ...[
          _small(c, '下一站  ·  ${next["title"]}'),
          _gap,
        ],
        _tabs(
          c,
          ['时间轴', '旅程', '地图路线'],
          mode,
          (i) => setState(() => mode = i),
          icons: const [
            Icons.timeline_rounded,
            Icons.route_rounded,
            Icons.map_rounded,
          ],
        ),
        _gap,
        if (mode == 0)
          for (int i = 0; i < nodes.length; i++)
            tile(c, i, nodes[i], i == nodes.length - 1)
        else if (mode == 1)
          _RoutePlot(nodes, false, node)
        else
          _PlanMap(nodes, node, route!, key: ObjectKey(route)),
        if (!shared && p['people'].length > 1) ...[
          _heading('共同计划'),
          _card(
            Column(
              children: [
                for (final a in p['people'])
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: _planIconBadge(
                      c,
                      Icons.person_outline_rounded,
                      themedKind: ShopThemedIconKind.friends,
                      size: 36,
                      iconSize: 18,
                    ),
                    title: Text(_name(a['id'])),
                    subtitle: _small(
                      c,
                      a['id'] == p['owner']
                          ? '发起人'
                          : a['state'] == 'pending'
                          ? '待接受'
                          : '已加入',
                    ),
                  ),
              ],
            ),
          ),
        ],
        if ((own && !ended) || (!shared || p['copy'] == true)) ...[
          _gap,
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              if (own && !ended)
                _actionPill(
                  c,
                  '顺延后续节点',
                  Icons.more_time_rounded,
                  busy ? null : shift,
                ),
              if (!shared || p['copy'] == true)
                _actionPill(c, '复制为新计划', Icons.copy_rounded, duplicate),
            ],
          ),
        ],
        if (own && p['shares'] != null) ...[
          _heading('分享管理'),
          for (final s in p['shares'])
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: JadeGlassCard(
                child: ListTile(
                  leading: _planIconBadge(
                    c,
                    s['scope'] == 'moment'
                        ? Icons.public_rounded
                        : s['scope'] == 'group'
                        ? Icons.groups_rounded
                        : Icons.chat_bubble_outline_rounded,
                    size: 36,
                    iconSize: 17,
                  ),
                  title: Text(
                    '${s["scope"] == "moment"
                        ? "好友动态"
                        : s["scope"] == "group"
                        ? "群聊 ${s["target"]}"
                        : _name(s["target"])} · ${s["snapshot"] ? "快照" : "实时"}',
                  ),
                  trailing: _actionPill(
                    c,
                    '撤回',
                    Icons.undo_rounded,
                    () async {
                      if (await _confirm(
                        c,
                        '撤回分享？',
                        '已有卡片将无法再次打开。此前已复制的计划不受影响。',
                        '撤回',
                        danger: true,
                      )) {
                        await change('revoke', {'token': s['token']});
                      }
                    },
                    danger: true,
                    compact: true,
                  ),
                ),
              ),
            ),
        ],
      ],
      refresh: load,
      trailing: _circleIconBtn(c, Icons.refresh_rounded, load, tooltip: '刷新'),
      bottom: own
          ? _button(
              c,
              '分享计划',
              Icons.ios_share_rounded,
              busy
                  ? null
                  : () async {
                      await _push(c, _Share(p));
                      if (mounted) load();
                    },
              themedKind: ShopThemedIconKind.send,
            )
          : null,
    );
  }
}

// Drop EXIF (including GPS), IPTC, XMP and comments from picked JPEG files.
Uint8List planJpeg(Uint8List bytes) {
  const invalid = _Failure('请选择 JPEG 照片');
  if (bytes.length < 6 || bytes[0] != 255 || bytes[1] != 216) throw invalid;
  final out = BytesBuilder()..add([255, 216]);
  int offset = 2;
  while (offset + 4 <= bytes.length && bytes[offset] == 255) {
    final marker = bytes[offset + 1];
    if (marker == 218) {
      out.add(bytes.sublist(offset));
      return out.takeBytes();
    }
    final len = bytes[offset + 2] * 256 + bytes[offset + 3];
    if (len < 2 || offset + 2 + len > bytes.length) throw invalid;
    if (marker != 254 && (marker < 225 || marker > 239)) {
      out.add(bytes.sublist(offset, offset + 2 + len));
    }
    offset += 2 + len;
  }
  throw invalid;
}

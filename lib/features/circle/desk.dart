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
  int _marksTab = 0;
  String _gameFilter = 'all';
  bool busy = false, more = false, dirty = false;
  Data? result;
  String? error;
  Set<int> choices = {};
  Timer? timer;
  Data filters = {};

  bool get collection =>
      id == null && !['home', 'rank', 'games', 'search', 'marks'].contains(kind);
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
    final key = (collection || kind == 'games') ? 'items' : 'messages';
    final before = append
        ? (result?['next'] ??
              (_rows(result?[key]).isNotEmpty
                  ? _rows(result?[key]).last['id']
                  : null))
        : null;
    if (kind == 'games') {
      await _loadGameHistory(quiet: quiet, append: append, before: before);
      return;
    }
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

  Future<void> _loadGameHistory({
    bool quiet = false,
    bool append = false,
    dynamic before,
  }) async {
    if (busy) {
      if (!quiet) _toast(context, '正在同步，请稍后再试');
      return;
    }
    busy = true;
    try {
      Data data;
      try {
        data = await api.call('games', {
          if (_gameFilter != 'all') 'filter': _gameFilter,
          if (before != null) 'before': before,
        });
      } catch (_) {
        // Fallback for older server versions without op=games: aggregate only the 4 group games via feed.
        final targetKinds = _gameFilter == 'all' ? _games : [_gameFilter];
        final merged = <Data>[];
        final byKind = <String, int>{
          for (final g in _games) g: 0,
        };
        for (final g in targetKinds) {
          final resp = await api.call('feed', {'kind': g});
          final rows = _rows(resp['items']);
          byKind[g] = rows.length;
          for (final row in rows) {
            merged.add({
              ...row,
              'players': row['players'] ?? 1,
            });
          }
        }
        merged.sort((a, b) => ((b['at'] ?? 0) as int).compareTo((a['at'] ?? 0) as int));
        String topKind = '';
        int topCount = 0;
        for (final g in _games) {
          if ((byKind[g] ?? 0) > topCount) {
            topCount = byKind[g]!;
            topKind = g;
          }
        }
        final totalPlayers = merged.fold<int>(
          0,
          (sum, row) => sum + ((row['players'] as num?)?.toInt() ?? 1),
        );
        data = {
          'code': 100,
          'items': merged,
          'stats': {
            'totalGames': merged.length,
            'totalPlayers': totalPlayers,
            'topKind': topKind,
            'byKind': byKind,
          },
        };
      }
      if (!mounted) return;
      final list = _rows(data['items']);
      more = data['next'] != null;
      if (append) {
        data['items'] = [..._rows(result?['items']), ...list];
      }
      setState(() {
        result = data;
        error = null;
      });
    } catch (e) {
      if (!mounted) return;
      if (result == null) {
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
          _toast(context, '已向未确认成员发出提醒');
        }
        if (item['kind'] == 'notice' && item['ack'] == true) {
          final ackId = (item['id'] as num?)?.toInt();
          if (ackId != null) {
            unawaited(CircleNoticeAckStore.instance.markAcknowledged(ackId));
          }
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

  String label(dynamic user) {
    final uid = user?.toString() ?? '';
    if (uid.isEmpty) return '';
    for (final m in GlobalUtil().getGroupMembers(api.group!)) {
      if (m.userId == uid && m.groupNickName.isNotEmpty) {
        return m.groupNickName;
      }
    }
    return uid;
  }

  @override
  Widget build(BuildContext c) {
    final Data? item = result?['item'];
    final title = _tools[item?['kind'] ?? kind]?.$1 ?? '群互动';
    final p = JadeGlassPalette.of(c);
    final accent = ShopSkin.of(c).spec.accent(p.isDark);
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
                  ? CircularProgressIndicator(color: accent)
                  : Padding(
                      padding: const EdgeInsets.all(24),
                      child: _Panel(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.cloud_off_rounded,
                                size: 36,
                                color: p.textSecondary,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                error!,
                                textAlign: TextAlign.center,
                                style: TextStyle(color: p.textPrimary),
                              ),
                              const SizedBox(height: 14),
                              _PrimaryButton(
                                '点击重试',
                                icon: Icons.refresh_rounded,
                                onPressed: () => refresh(),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
            )
          : RefreshIndicator(
              color: accent,
              onRefresh: refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 36),
                children: [
                  if (item != null)
                    ...detail(item)
                  else if (kind == 'home' || kind == 'rank')
                    ...growth()
                  else if (kind == 'games')
                    ...gameHistoryView()
                  else if (kind == 'marks')
                    ...marksView()
                  else if (kind == 'search')
                    ...search()
                  else
                    ...collectionView(title),
                  if (more)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: _SecondaryButton(
                        '加载更多',
                        icon: Icons.expand_more_rounded,
                        onPressed: () => refresh(append: true),
                      ),
                    ),
                ],
              ),
            ),
    );
  }

  List<Widget> collectionView(String title) {
    final p = JadeGlassPalette.of(context);
    final grad = _toolGradients[kind] ?? [p.accentIcon, p.accentIcon];
    final items = _rows(result!['items']);
    final createTitle = kind == 'dice'
        ? '掷一次骰子'
        : kind == 'notice'
        ? '发布图文公告'
        : '发起$title';
    final createSub = _games.contains(kind)
        ? '全群可见 · 结果与游玩记录自动保存'
        : '群成员可在这里查看与参与';

    return [
      if (!muted && (kind != 'notice' || admin))
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(20),
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: create,
              child: Ink(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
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
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        color: Colors.white.withValues(alpha: 0.22),
                      ),
                      child: Icon(
                        _tools[kind]!.$2,
                        color: Colors.white,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            createTitle,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            createSub,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.88),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.22),
                      ),
                      child: const Icon(
                        Icons.add_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      _SectionHeader(
        '$title记录',
        trailing: items.isEmpty ? null : '共 ${items.length} 条',
      ),
      if (items.isEmpty) const _Empty('还没有记录，点击上方即可发起'),
      for (final a in items)
        _Panel(
          onTap: () => go(a),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                _ColorBadge(
                  _tools[kind]!.$2,
                  grad,
                  size: 40,
                  iconSize: 20,
                  radius: 13,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        a['title'],
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${label(a["owner"])} · ${_date(a["at"])}',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (kind == 'notice')
                  _StatusPill(
                    a['ack'] == true ? '已确认' : '待确认',
                    fg: a['ack'] == true
                        ? p.accentIcon
                        : const Color(0xFFD97706),
                    bg: a['ack'] == true
                        ? p.accentIcon.withValues(alpha: p.isDark ? 0.2 : 0.12)
                        : const Color(0xFFF59E0B).withValues(alpha: 0.15),
                  )
                else if (a['ended'] == true)
                  _StatusPill('已结束', fg: p.textSecondary, bg: p.softChipBg)
                else
                  Icon(
                    Icons.chevron_right_rounded,
                    color: p.textSecondary,
                  ),
              ],
            ),
          ),
        ),
    ];
  }

  Widget _buildGrowthHero({
    required Data me,
    required Data sign,
    required int xp,
    required int checkedCount,
  }) {
    final p = JadeGlassPalette.of(context);
    final spec = ShopSkin.of(context).spec;
    final dark = p.isDark;
    final accent = spec.accent(dark);
    final accentEnd = dark ? spec.accentEndDark : spec.accentEndLight;
    final onAccent =
        ThemeData.estimateBrightnessForColor(accent) == Brightness.dark
        ? Colors.white
        : Colors.black;
    final done = sign['done'] == true;
    final groupLv = 1 + xp ~/ 500;
    final remain = 500 - xp % 500;
    final myXp = (me['xp'] as num?)?.toInt() ?? 0;
    final myLv = 1 + myXp ~/ 100;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(accent, spec.deep, dark ? 0.35 : 0.16)!,
            accent,
            accentEnd,
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: dark ? 0.32 : 0.24),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      color: onAccent.withValues(alpha: 0.18),
                      border: Border.all(
                        color: onAccent.withValues(alpha: 0.28),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.auto_awesome_rounded,
                          size: 14,
                          color: onAccent,
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            '群等级 Lv.$groupLv',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: onAccent,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '我的等级 Lv.$myLv · $myXp 经验',
                    style: TextStyle(
                      color: onAccent.withValues(alpha: 0.92),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              Material(
                color: done ? onAccent.withValues(alpha: 0.22) : Colors.white,
                borderRadius: BorderRadius.circular(999),
                child: InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: done ? null : () => run('sign'),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          done
                              ? Icons.check_circle_rounded
                              : Icons.verified_rounded,
                          size: 16,
                          color: done ? onAccent : spec.accentLight,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          done ? '今日已签到' : '签到 +10',
                          style: TextStyle(
                            color: done ? onAccent : spec.accentLight,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text(
                '全群 $xp 经验',
                style: TextStyle(
                  color: onAccent.withValues(alpha: 0.92),
                  fontSize: 12,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Text(
                '距升级还差 $remain',
                style: TextStyle(
                  color: onAccent.withValues(alpha: 0.92),
                  fontSize: 12,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: (xp % 500) / 500,
              minHeight: 6.5,
              color: onAccent,
              backgroundColor: onAccent.withValues(alpha: 0.24),
            ),
          ),
          const SizedBox(height: 11),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.only(top: 9),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: onAccent.withValues(alpha: 0.18)),
              ),
            ),
            child: Wrap(
              spacing: 14,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.local_fire_department_rounded,
                      size: 15,
                      color: onAccent.withValues(alpha: 0.92),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '连续 ${sign['streak'] ?? 0} 天',
                      style: TextStyle(
                        color: onAccent.withValues(alpha: 0.95),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.people_alt_rounded,
                      size: 15,
                      color: onAccent.withValues(alpha: 0.92),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '今日已签 $checkedCount 人',
                      style: TextStyle(
                        color: onAccent.withValues(alpha: 0.95),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> growth() {
    final d = result!, users = _rows(d['users']);
    final me = users.firstWhere(
      (u) => u['account'] == _me,
      orElse: () => {'xp': 0},
    );
    final Data s = d['sign'] ?? {};
    final xp = (d['xp'] as num?)?.toInt() ?? 0;
    final p = JadeGlassPalette.of(context);
    List<Data> sorted(String key) =>
        users.where((u) => ((u[key] as num?)?.toInt() ?? 0) > 0).toList()..sort(
          (a, b) =>
              ((b[key] as num?)?.toInt() ?? 0).compareTo((a[key] as num?)?.toInt() ?? 0),
        );
    final checked = sorted('signed').reversed.toList();
    final Data? gameStats = d['gameStats'] is Map
        ? Data.from(d['gameStats'] as Map)
        : null;
    final totalGames = (gameStats?['totalGames'] as num?)?.toInt() ?? 0;
    final totalPlayers = (gameStats?['totalPlayers'] as num?)?.toInt() ?? 0;
    final Data? lastGame = gameStats?['lastGame'] is Map
        ? Data.from(gameStats!['lastGame'] as Map)
        : null;
    final lastGameName = lastGame != null
        ? _tools[lastGame['kind']]?.$1
        : null;
    final recordSub = totalGames > 0
        ? '累计 $totalGames 局 · $totalPlayers 人次${lastGameName != null ? ' · 最近：$lastGameName' : ''}'
        : '记录本群互动游戏游玩时间与人数';

    return [
      _buildGrowthHero(
        me: me,
        sign: s,
        xp: xp,
        checkedCount: checked.length,
      ),
      if (kind == 'home') ...[
        const _SectionHeader('群协作工具', trailing: '高效组织与管理'),
        LayoutBuilder(
          builder: (c, b) {
            final cols =
                b.maxWidth < 330 || MediaQuery.textScalerOf(c).scale(14) > 18
                ? 2
                : 3;
            final tileW = (b.maxWidth - 9 * (cols - 1)) / cols;
            return Wrap(
              spacing: 9,
              runSpacing: 9,
              children: [
                for (final key in _toolKeys)
                  SizedBox(
                    width: tileW,
                    child: _Panel(
                      marginBottom: 0,
                      onTap: () => go({'kind': key}),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 13,
                          horizontal: 6,
                        ),
                        child: Column(
                          children: [
                            _ColorBadge(
                              _tools[key]!.$2,
                              _toolGradients[key]!,
                              size: 40,
                              iconSize: 20,
                              radius: 13,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _tools[key]!.$1,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: p.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _toolSubtitles[key] ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.5,
                                color: p.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 6),
        const _SectionHeader('一起玩 · 群游戏', trailing: '4 款群内互动'),
        LayoutBuilder(
          builder: (c, b) {
            final cols = MediaQuery.textScalerOf(c).scale(14) > 20 ? 1 : 2;
            final cardW = (b.maxWidth - 9 * (cols - 1)) / cols;
            return Wrap(
              spacing: 9,
              runSpacing: 9,
              children: [
                for (final key in _games)
                  SizedBox(
                    width: cardW,
                    child: Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(18),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => go({'kind': key}),
                        child: Ink(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: _toolGradients[key]!,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: _toolGradients[key]!.first.withValues(
                                  alpha: 0.24,
                                ),
                                blurRadius: 12,
                                offset: const Offset(0, 5),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  color: Colors.white.withValues(alpha: 0.22),
                                ),
                                child: Icon(
                                  _tools[key]!.$2,
                                  color: Colors.white,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _tools[key]!.$1,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _toolSubtitles[key] ?? '',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: Colors.white.withValues(
                                          alpha: 0.88,
                                        ),
                                        fontSize: 10.5,
                                      ),
                                    ),
                                  ],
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
        _Panel(
          onTap: () => go({'kind': 'games'}),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              children: [
                _ColorBadge(
                  Icons.history_rounded,
                  _toolGradients['games']!,
                  size: 44,
                  iconSize: 22,
                  radius: 14,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '群游戏记录',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        recordSub,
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
                Icon(Icons.chevron_right_rounded, color: p.textSecondary),
              ],
            ),
          ),
        ),
      ] else ...[
        // 签到与荣誉页面（方案 A：无下划线独立悬浮微卡 + 经验进度条）
        const _SectionHeader('群荣誉墙', trailing: '群活跃与签到荣誉'),
        Builder(
          builder: (c) {
            final honors = [
              ('talk', '昨日活跃之星', Icons.star_rounded, const [Color(0xFFF59E0B), Color(0xFFD97706)]),
              ('streak', '连续签到达人', Icons.local_fire_department_rounded, const [Color(0xFF3B82F6), Color(0xFF2563EB)]),
            ];
            final activeHonors = [
              for (final h in honors)
                if (sorted(h.$1).isNotEmpty) (h, sorted(h.$1).first),
            ];
            if (activeHonors.isEmpty) {
              return const _Empty('签到与活跃发言后即可点亮群荣誉');
            }
            if (activeHonors.length == 1) {
              final (h, winner) = activeHonors.first;
              return _Panel(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      _ColorBadge(
                        h.$3,
                        h.$4,
                        size: 40,
                        iconSize: 20,
                        radius: 13,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              h.$2,
                              style: TextStyle(
                                color: h.$4.last,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${winner['name']}${h.$1 == 'streak' ? ' · ${winner['streak']}天' : ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      _StatusPill(
                        '荣誉持有人',
                        fg: h.$4.last,
                        bg: h.$4.first.withValues(alpha: p.isDark ? 0.22 : 0.12),
                      ),
                    ],
                  ),
                ),
              );
            }
            return LayoutBuilder(
              builder: (c, b) {
                final cols = b.maxWidth < 300 ? 1 : 2;
                final w = (b.maxWidth - 10 * (cols - 1)) / cols;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final (h, winner) in activeHonors)
                        SizedBox(
                          width: w,
                          child: _Panel(
                            marginBottom: 0,
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _ColorBadge(
                                    h.$3,
                                    h.$4,
                                    size: 36,
                                    iconSize: 19,
                                    radius: 11,
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    h.$2,
                                    style: TextStyle(
                                      color: h.$4.last,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '${winner['name']}${h.$1 == 'streak' ? ' · ${winner['streak']}天' : ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: p.textPrimary,
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            );
          },
        ),
        Builder(
          builder: (c) {
            final xpMembers = sorted('xp');
            final spec = ShopSkin.of(c).spec;
            final dark = p.isDark;
            final accent = spec.accent(dark);
            final accentEnd = dark ? spec.accentEndDark : spec.accentEndLight;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _SectionHeader(
                  '成员成长等级',
                  trailing: xpMembers.isEmpty
                      ? null
                      : '共 ${xpMembers.length} 名成员',
                ),
                if (xpMembers.isEmpty)
                  const _Empty('等待第一位成员上榜')
                else
                  for (final (i, u) in xpMembers.indexed)
                    Builder(
                      builder: (c) {
                        final int uXp = (u['xp'] as num?)?.toInt() ?? 0;
                        final int uLv = 1 + uXp ~/ 100;
                        final double progress = (uXp % 100) / 100.0;
                        final int pct = (progress * 100).round();
                        final bool signedToday =
                            ((u['signed'] as num?)?.toInt() ?? 0) > 0;
                        final bool isFirst = i == 0;
                        return Container(
                          key: ValueKey('rank_member_card_$i'),
                          margin: const EdgeInsets.only(bottom: 8),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            gradient: isFirst
                                ? LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: dark
                                        ? [
                                            Color.alphaBlend(
                                              const Color(
                                                0xFFF59E0B,
                                              ).withValues(alpha: 0.16),
                                              p.glassCardBg,
                                            ),
                                            p.glassCardBg,
                                          ]
                                        : [
                                            Colors.white.withValues(alpha: 0.96),
                                            const Color(
                                              0xFFFEF3C7,
                                            ).withValues(alpha: 0.52),
                                          ],
                                  )
                                : null,
                            color: isFirst ? null : p.glassCardBg,
                            border: Border.all(
                              color: isFirst
                                  ? const Color(
                                      0xFFF59E0B,
                                    ).withValues(alpha: dark ? 0.42 : 0.36)
                                  : p.glassCardBorder,
                              width: isFirst ? 1.15 : 0.9,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: isFirst
                                    ? const Color(
                                        0xFFF59E0B,
                                      ).withValues(alpha: dark ? 0.14 : 0.10)
                                    : p.glassShadow,
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 13,
                            vertical: 11,
                          ),
                          child: Row(
                            children: [
                              _RankBadge(i + 1),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            '${u['name'] ?? ''}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: p.textPrimary,
                                              fontSize: 14.5,
                                              fontWeight: isFirst
                                                  ? FontWeight.w800
                                                  : FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: accent.withValues(
                                              alpha: dark ? 0.22 : 0.12,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              999,
                                            ),
                                          ),
                                          child: Text(
                                            'Lv.$uLv',
                                            style: TextStyle(
                                              color: accent,
                                              fontSize: 11,
                                              fontWeight: FontWeight.w800,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                        ),
                                        if (signedToday) ...[
                                          const Spacer(),
                                          _StatusPill(
                                            '今日已签',
                                            fg: p.accentIcon,
                                            bg: p.accentIcon.withValues(
                                              alpha: dark ? 0.20 : 0.12,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 5),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            '$uXp 经验',
                                            style: TextStyle(
                                              color: p.textSecondary,
                                              fontSize: 11.5,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                        ),
                                        Text(
                                          '$pct%',
                                          style: TextStyle(
                                            color: isFirst
                                                ? const Color(0xFFD97706)
                                                : p.textSecondary,
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 5),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(999),
                                      child: SizedBox(
                                        height: 5,
                                        child: Stack(
                                          fit: StackFit.expand,
                                          children: [
                                            ColoredBox(
                                              color: accent.withValues(
                                                alpha: dark ? 0.16 : 0.11,
                                              ),
                                            ),
                                            FractionallySizedBox(
                                              alignment: Alignment.centerLeft,
                                              widthFactor: progress.clamp(
                                                uXp > 0 ? 0.04 : 0.0,
                                                1.0,
                                              ),
                                              child: DecoratedBox(
                                                decoration: BoxDecoration(
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                        999,
                                                      ),
                                                  gradient: LinearGradient(
                                                    colors: isFirst
                                                        ? [
                                                            const Color(
                                                              0xFFF59E0B,
                                                            ),
                                                            accent,
                                                          ]
                                                        : [accent, accentEnd],
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                const SizedBox(height: 4),
                _SectionHeader(
                  '今日签到顺序',
                  trailing: checked.isEmpty ? null : '${checked.length} 人已签',
                ),
                if (checked.isEmpty)
                  const _Empty('等待第一位成员签到')
                else
                  for (final (i, u) in checked.indexed)
                    _Panel(
                      marginBottom: 8,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 11,
                        ),
                        child: Row(
                          children: [
                            _RankBadge(i + 1),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Text(
                                '${u['name'] ?? ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              _date(u['signed']),
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 12,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
              ],
            );
          },
        ),
        _Panel(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '成长说明',
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '每天签到 +10 经验，发不同消息每天最多 +10，发起群互动小游戏或猜中每次 +3、每天最多 +15。按北京时间结算，群经验为当前成员经验之和。',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ];
  }

  List<Widget> gameHistoryView() {
    final p = JadeGlassPalette.of(context);
    final accent = ShopSkin.of(context).spec.accent(p.isDark);
    final Data stats = result?['stats'] is Map
        ? Data.from(result!['stats'] as Map)
        : {};
    final totalGames = (stats['totalGames'] as num?)?.toInt() ?? 0;
    final totalPlayers = (stats['totalPlayers'] as num?)?.toInt() ?? 0;
    final topKind = stats['topKind'] as String? ?? '';
    final topName = _tools[topKind]?.$1 ?? '暂无';
    final items = _rows(result?['items']);

    final filters = const [
      ('all', '全部'),
      ('draw', '你画我猜'),
      ('wheel', '幸运转盘'),
      ('truth', '真心话大冒险'),
      ('dice', '掷骰子'),
    ];

    Widget statTile(String value, String label, {bool compact = false}) =>
        Expanded(
          child: _Panel(
            marginBottom: 0,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
              child: Column(
                children: [
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: accent,
                      fontSize: compact ? 14 : 18,
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: p.textSecondary, fontSize: 11),
                  ),
                ],
              ),
            ),
          ),
        );

    return [
      Row(
        children: [
          statTile('$totalGames', '累计群游戏(局)'),
          const SizedBox(width: 8),
          statTile('$totalPlayers', '累计参与人次'),
          const SizedBox(width: 8),
          statTile(topName, '最常玩游戏', compact: true),
        ],
      ),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: p.isDark ? 0.14 : 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: accent.withValues(alpha: p.isDark ? 0.28 : 0.18),
          ),
        ),
        child: Row(
          children: [
            Icon(Icons.sports_esports_rounded, size: 16, color: accent),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                '仅记录本群互动小游戏（骰子/转盘/真心话/你画我猜），不计入软件内置游戏',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 11.5,
                  height: 1.35,
                ),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final (fKey, fLabel) in filters)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(fLabel),
                  selected: _gameFilter == fKey,
                  selectedColor: accent.withValues(
                    alpha: p.isDark ? 0.30 : 0.16,
                  ),
                  labelStyle: TextStyle(
                    color: _gameFilter == fKey ? accent : p.textPrimary,
                    fontWeight: _gameFilter == fKey
                        ? FontWeight.w700
                        : FontWeight.w500,
                    fontSize: 12.5,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                  onSelected: (_) {
                    if (_gameFilter == fKey) return;
                    setState(() => _gameFilter = fKey);
                    refresh();
                  },
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      if (items.isEmpty)
        const _Empty('暂无群游戏记录，快去发起一局群游戏吧')
      else
        for (final g in items) _buildGameHistoryCard(g),
    ];
  }

  Widget _buildGameHistoryCard(Data g) {
    final p = JadeGlassPalette.of(context);
    final accent = ShopSkin.of(context).spec.accent(p.isDark);
    final k = g['kind'] as String? ?? 'dice';
    final gameMeta = _tools[k] ?? ('群游戏', Icons.sports_esports_rounded);
    final grad = _toolGradients[k] ?? [accent, accent];
    final int players = (g['players'] as num?)?.toInt() ?? 1;
    final ended = g['ended'] == true;
    final winner = g['winner'] as String?;
    final word = g['word'] as String?;
    final mode = g['mode'] as String?;
    final optionCount = (g['optionCount'] as num?)?.toInt();

    final String statusText;
    final Color statusFg;
    final Color statusBg;
    if (k == 'draw') {
      if (winner != null && winner.isNotEmpty) {
        statusText = '已猜中';
        statusFg = p.accentIcon;
        statusBg = p.accentIcon.withValues(alpha: p.isDark ? 0.2 : 0.12);
      } else if (!ended) {
        statusText = '猜词中';
        statusFg = const Color(0xFFD97706);
        statusBg = const Color(0xFFF59E0B).withValues(alpha: 0.15);
      } else {
        statusText = '已揭晓';
        statusFg = p.textSecondary;
        statusBg = p.softChipBg;
      }
    } else if (k == 'dice' && g['result'] != null) {
      statusText = '${g['result']} 点';
      statusFg = grad.first;
      statusBg = grad.first.withValues(alpha: p.isDark ? 0.22 : 0.12);
    } else if (k == 'truth' && mode != null && mode.isNotEmpty) {
      statusText = mode;
      statusFg = grad.first;
      statusBg = grad.first.withValues(alpha: p.isDark ? 0.22 : 0.12);
    } else {
      statusText = '已完成';
      statusFg = p.accentIcon;
      statusBg = p.accentIcon.withValues(alpha: p.isDark ? 0.2 : 0.12);
    }

    final String summary;
    if (k == 'draw') {
      if (winner != null && winner.isNotEmpty) {
        summary =
            '🎉 ${label(winner)} 猜中了${word != null && word.isNotEmpty ? '「$word」' : ''}';
      } else if (ended && word != null && word.isNotEmpty) {
        summary = '时间到，谜底为「$word」';
      } else {
        summary = '正在等待群友猜出答案';
      }
    } else if (k == 'wheel') {
      summary =
          '结果：${g['title']}${optionCount != null ? '（共 $optionCount 项）' : ''}';
    } else if (k == 'truth') {
      summary = '抽中：${g['title']}';
    } else {
      summary = '${g['title']}';
    }

    final participants = (g['participants'] as List? ?? []).cast<String>();
    final namesPreview = participants.length > 1
        ? ' · ${participants.take(3).map(label).join('、')}${participants.length > 3 ? '等' : ''}'
        : '';

    return _Panel(
      onTap: () => go({'id': g['id']}),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _ColorBadge(
                  gameMeta.$2,
                  grad,
                  size: 38,
                  iconSize: 19,
                  radius: 12,
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        gameMeta.$1,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${_date(g['at'])} · 发起：${label(g['owner'])}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 11.5,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _StatusPill(statusText, fg: statusFg, bg: statusBg),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: BoxDecoration(
                color: p.softChipBg,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Text(
                summary,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  height: 1.35,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3.5,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: p.isDark ? 0.18 : 0.10),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.people_alt_rounded,
                          size: 13.5,
                          color: accent,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            '$players 人参与$namesPreview',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: accent,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '查看详情 ›',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> marksView() {
    final p = JadeGlassPalette.of(context);
    final accent = ShopSkin.of(context).spec.accent(p.isDark);
    final pins = _rows(result!['pin']);
    final stars = _rows(result!['star']);
    final activeKey = _marksTab == 0 ? 'pin' : 'star';
    final activeList = _marksTab == 0 ? pins : stars;

    Widget tabBtn(int idx, String text, int count) {
      final sel = _marksTab == idx;
      return Expanded(
        child: GestureDetector(
          onTap: () => setState(() => _marksTab = idx),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(11),
              color: sel ? accent : Colors.transparent,
            ),
            alignment: Alignment.center,
            child: Text(
              '$text ($count)',
              style: TextStyle(
                color: sel
                    ? (ThemeData.estimateBrightnessForColor(accent) ==
                              Brightness.dark
                          ? Colors.white
                          : Colors.black)
                    : p.textSecondary,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      );
    }

    return [
      _Panel(
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Row(
            children: [
              tabBtn(0, '置顶消息', pins.length),
              const SizedBox(width: 4),
              tabBtn(1, '群精华', stars.length),
            ],
          ),
        ),
      ),
      const SizedBox(height: 4),
      if (activeList.isEmpty)
        const _Empty('群主或管理员可长按消息，选择「互动」添加')
      else
        for (final m in activeList) message(m, activeKey),
    ];
  }

  int get _activeSearchFilterCount =>
      (sender.text.trim().isNotEmpty ? 1 : 0) +
      (type != 0 ? 1 : 0) +
      (date != null ? 1 : 0);

  void _executeSearch() {
    filters = {
      if (q.text.trim().isNotEmpty) 'q': q.text.trim(),
      if (sender.text.trim().isNotEmpty) 'sender': sender.text.trim(),
      if (type != 0) 'type': type,
      if (date != null) 'from': date!.millisecondsSinceEpoch,
    };
    refresh();
  }

  Future<void> _pickSearchDate() async {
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
      _executeSearch();
    }
  }

  Future<void> _openSearchFilterSheet() async {
    final members = GlobalUtil().getGroupMembers(api.group!);
    int draftType = type;
    DateTime? draftDate = date;
    final draftSender = TextEditingController(text: sender.text);
    final applied = await showAppSheet<bool>(
      context: context,
      builder: (sheetCtx) {
        final sp = JadeGlassPalette.of(sheetCtx);
        final sAccent = ShopSkin.of(sheetCtx).spec.accent(sp.isDark);
        return StatefulBuilder(
          builder: (sheetCtx, setSheet) => AppSheet(
            title: const Text('按条件筛选'),
            content: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Field(
                  draftSender,
                  '发送人昵称或账号',
                  icon: Icons.person_search_rounded,
                ),
                if (members.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final m in members.take(10))
                        ActionChip(
                          visualDensity: VisualDensity.compact,
                          label: Text(
                            m.groupNickName.isNotEmpty
                                ? m.groupNickName
                                : m.userId,
                            style: TextStyle(
                              fontSize: 12,
                              color: sp.textPrimary,
                            ),
                          ),
                          backgroundColor: sp.softChipBg,
                          onPressed: () {
                            setSheet(() {
                              draftSender.text = m.groupNickName.isNotEmpty
                                  ? m.groupNickName
                                  : m.userId;
                            });
                          },
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  '消息类型',
                  style: TextStyle(
                    color: sp.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (int i = 0; i < _types.length; i++)
                      ChoiceChip(
                        label: Text(_types[i]),
                        selected: draftType == i,
                        selectedColor: sAccent.withValues(
                          alpha: sp.isDark ? 0.28 : 0.16,
                        ),
                        labelStyle: TextStyle(
                          color: draftType == i ? sAccent : sp.textPrimary,
                          fontSize: 12.5,
                          fontWeight: draftType == i
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999),
                        ),
                        onSelected: (_) => setSheet(() => draftType = i),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(42),
                    foregroundColor: sp.textPrimary,
                    side: BorderSide(color: sp.softChipBorder),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                  onPressed: () async {
                    final picked = await showAppSheet<DateTime>(
                      context: sheetCtx,
                      builder: (c) => AppSheet(
                        title: const Text('选择日期'),
                        content: CalendarDatePicker(
                          initialDate: draftDate ?? DateTime.now(),
                          firstDate: DateTime(2000),
                          lastDate: DateTime.now(),
                          onDateChanged: (v) => Navigator.pop(c, v),
                        ),
                      ),
                    );
                    if (picked != null) {
                      setSheet(() => draftDate = picked);
                    }
                  },
                  icon: Icon(Icons.event_rounded, size: 17, color: sAccent),
                  label: Text(
                    draftDate == null
                        ? '选择起始日期'
                        : '起始日期：${DateFormat('yyyy-MM-dd').format(draftDate!)}',
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _SecondaryButton(
                        '重置',
                        onPressed: () {
                          setSheet(() {
                            draftSender.clear();
                            draftType = 0;
                            draftDate = null;
                          });
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: _PrimaryButton(
                        '应用筛选',
                        height: 44,
                        onPressed: () => Navigator.pop(sheetCtx, true),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
    if (mounted && applied == true) {
      setState(() {
        sender.text = draftSender.text.trim();
        type = draftType;
        date = draftDate;
      });
      _executeSearch();
    }
    draftSender.dispose();
  }

  Widget _senderMiniAvatar(String user, {double size = 36, bool circle = false}) {
    final name = label(user);
    final glyph = name.isNotEmpty
        ? String.fromCharCode(name.runes.first).toUpperCase()
        : '?';
    const palettes = <List<Color>>[
      [Color(0xFFA855F7), Color(0xFFEC4899)],
      [Color(0xFF3B82F6), Color(0xFF06B6D4)],
      [Color(0xFF10B981), Color(0xFF0D9488)],
      [Color(0xFFF59E0B), Color(0xFFEA580C)],
      [Color(0xFF6366F1), Color(0xFF8B5CF6)],
    ];
    final grad = palettes[user.hashCode.abs() % palettes.length];
    final avatarUrl = UserAvatar.resolveUserAvatarUrl(
      user,
      groupId: api.group,
    );
    final fallbackTile = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: grad,
        ),
      ),
      child: Center(
        child: Text(
          glyph,
          style: TextStyle(
            color: Colors.white,
            fontSize: size * 0.40,
            fontWeight: FontWeight.w800,
            height: 1,
          ),
        ),
      ),
    );
    if (circle) {
      return UserAvatar(
        imageUrl: avatarUrl,
        radius: size / 2,
        fallback: fallbackTile,
      );
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.34),
        boxShadow: [
          BoxShadow(
            color: grad.first.withValues(alpha: 0.24),
            blurRadius: 7,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.34),
        child: avatarUrl.isEmpty
            ? fallbackTile
            : PhotoPreview(
                image: AppImageCache.provider(avatarUrl),
                placeholder: fallbackTile,
                thumbnailSide: 128,
                maxDecodeSide: 256,
                fit: BoxFit.cover,
                frameBuilder: (_, child, frame, _) =>
                    frame == null ? fallbackTile : child,
                errorBuilder: (_, _, _) => fallbackTile,
              ),
      ),
    );
  }

  String _formatReadableMessage(Data m) {
    final raw = _summary(m);
    final invite = RegExp(
      r'^【群互动 #[1-9][0-9]{0,14}】(.+)$',
    ).firstMatch(raw.trim());
    if (invite != null) {
      return '群互动 · ${invite.group(1)!.trim()}';
    }
    return raw;
  }

  Widget _highlightedPreview(String text, String query, JadeGlassPalette p) {
    final accent = ShopSkin.of(context).spec.accent(p.isDark);
    final needle = query.trim();
    if (needle.isEmpty) {
      return Text(
        text,
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: p.textPrimary,
          fontSize: 13.5,
          height: 1.45,
        ),
      );
    }
    final lower = text.toLowerCase();
    final target = needle.toLowerCase();
    final spans = <InlineSpan>[];
    int start = 0;
    while (true) {
      final idx = lower.indexOf(target, start);
      if (idx < 0) {
        if (start < text.length) {
          spans.add(TextSpan(text: text.substring(start)));
        }
        break;
      }
      if (idx > start) {
        spans.add(TextSpan(text: text.substring(start, idx)));
      }
      spans.add(
        TextSpan(
          text: text.substring(idx, idx + needle.length),
          style: TextStyle(
            color: accent,
            fontWeight: FontWeight.w800,
            backgroundColor: accent.withValues(alpha: p.isDark ? 0.24 : 0.14),
          ),
        ),
      );
      start = idx + needle.length;
    }
    return Text.rich(
      TextSpan(children: spans),
      maxLines: 3,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: p.textPrimary,
        fontSize: 13.5,
        height: 1.45,
      ),
    );
  }

  List<Widget> search() {
    final p = JadeGlassPalette.of(context);
    final spec = ShopSkin.of(context).spec;
    final dark = p.isDark;
    final accent = spec.accent(dark);
    final accentEnd = dark ? spec.accentEndDark : spec.accentEndLight;
    final onAccent =
        ThemeData.estimateBrightnessForColor(accent) == Brightness.dark
        ? Colors.white
        : Colors.black;
    final msgs = _rows(result!['messages']);
    final filterCount = _activeSearchFilterCount;
    final bool hasAnyQuery =
        q.text.trim().isNotEmpty || filterCount > 0 || filters.isNotEmpty;

    Widget chipPill({
      required String text,
      required VoidCallback onTap,
      bool active = false,
      IconData? trailingIcon,
    }) => Material(
      color: active
          ? accent.withValues(alpha: dark ? 0.24 : 0.13)
          : p.glassCardBg,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10.5, vertical: 5.5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: active
                  ? accent.withValues(alpha: dark ? 0.45 : 0.30)
                  : p.softChipBorder,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                text,
                style: TextStyle(
                  color: active ? accent : p.textSecondary,
                  fontSize: 12,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
              if (trailingIcon != null) ...[
                const SizedBox(width: 4),
                Icon(
                  trailingIcon,
                  size: 13.5,
                  color: active ? accent : p.textSecondary,
                ),
              ],
            ],
          ),
        ),
      ),
    );

    final quickCategories = <(IconData, String, VoidCallback)>[
      (Icons.person_search_rounded, '群成员', _openSearchFilterSheet),
      (Icons.calendar_month_rounded, '选择日期', _pickSearchDate),
      (
        Icons.image_outlined,
        '图片',
        () {
          setState(() => type = 2);
          _executeSearch();
        },
      ),
      (
        Icons.smart_display_outlined,
        '视频',
        () {
          setState(() => type = 4);
          _executeSearch();
        },
      ),
      (
        Icons.folder_outlined,
        '文件',
        () {
          setState(() => type = 5);
          _executeSearch();
        },
      ),
      (
        Icons.mic_none_rounded,
        '语音',
        () {
          setState(() => type = 3);
          _executeSearch();
        },
      ),
    ];

    return [
      // Scheme A: Unified sleek pill search bar + filter trigger
      Container(
        height: 46,
        padding: const EdgeInsets.fromLTRB(14, 0, 6, 0),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(23),
          color: p.glassCardBg,
          border: Border.all(
            color: accent.withValues(alpha: dark ? 0.36 : 0.24),
            width: 1.15,
          ),
          boxShadow: [
            BoxShadow(
              color: accent.withValues(alpha: dark ? 0.14 : 0.08),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Row(
          children: [
            Icon(Icons.search_rounded, size: 20, color: accent),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: q,
                textInputAction: TextInputAction.search,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _executeSearch(),
                style: TextStyle(color: p.textPrimary, fontSize: 14.5),
                decoration: InputDecoration(
                  hintText: '搜索关键词查找聊天内容',
                  hintStyle: TextStyle(color: p.textSecondary, fontSize: 13.5),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
            if (q.text.isNotEmpty)
              IconButton(
                tooltip: '清空关键词',
                constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                padding: EdgeInsets.zero,
                onPressed: () {
                  setState(() => q.clear());
                  _executeSearch();
                },
                icon: Icon(
                  Icons.cancel_rounded,
                  size: 17,
                  color: p.textSecondary,
                ),
              ),
            const SizedBox(width: 4),
            Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(999),
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: q.text.trim().isNotEmpty && filterCount == 0
                    ? _executeSearch
                    : _openSearchFilterSheet,
                child: Ink(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6.5,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    gradient: LinearGradient(colors: [accent, accentEnd]),
                  ),
                  child: Text(
                    filterCount > 0
                        ? '筛选 · $filterCount'
                        : q.text.trim().isNotEmpty
                        ? '搜索'
                        : '筛选',
                    style: TextStyle(
                      color: onAccent,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      // Active removable filter chips + compact quick filter row
      Wrap(
        spacing: 7,
        runSpacing: 7,
        children: [
          if (sender.text.trim().isNotEmpty)
            chipPill(
              text: '发送人：${sender.text.trim()}',
              active: true,
              trailingIcon: Icons.close_rounded,
              onTap: () {
                setState(() => sender.clear());
                _executeSearch();
              },
            ),
          if (type != 0)
            chipPill(
              text: '类型：${_types[type]}',
              active: true,
              trailingIcon: Icons.close_rounded,
              onTap: () {
                setState(() => type = 0);
                _executeSearch();
              },
            ),
          if (date != null)
            chipPill(
              text: '日期：${DateFormat('yyyy-MM-dd').format(date!)}',
              active: true,
              trailingIcon: Icons.close_rounded,
              onTap: () {
                setState(() => date = null);
                _executeSearch();
              },
            ),
          if (hasAnyQuery) ...[
            if (sender.text.trim().isEmpty)
              chipPill(text: '+ 按成员', onTap: _openSearchFilterSheet),
            if (date == null)
              chipPill(text: '+ 选择日期', onTap: _pickSearchDate),
            if (type == 0)
              chipPill(text: '+ 按类型', onTap: _openSearchFilterSheet),
          ],
        ],
      ),
      if (!hasAnyQuery) ...[
        const SizedBox(height: 4),
        _Panel(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
            child: Column(
              children: [
                Text(
                  '快速按分类查找',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (c, b) {
                    final cols =
                        b.maxWidth < 250 ||
                            MediaQuery.textScalerOf(c).scale(14) > 20
                        ? 2
                        : 3;
                    final itemW = (b.maxWidth - 8 * (cols - 1)) / cols;
                    return Wrap(
                      spacing: 8,
                      runSpacing: 12,
                      children: [
                        for (final (icon, text, onTap) in quickCategories)
                          SizedBox(
                            width: itemW,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: onTap,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 6,
                                ),
                                child: Column(
                                  children: [
                                    Container(
                                      width: 38,
                                      height: 38,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(12),
                                        color: accent.withValues(
                                          alpha: dark ? 0.18 : 0.10,
                                        ),
                                      ),
                                      child: Icon(
                                        icon,
                                        size: 20,
                                        color: accent,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      text,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: p.textPrimary,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ],
      _SectionHeader(
        hasAnyQuery ? '找到 ${msgs.length} 条相关消息' : '最近聊天记录',
        trailing: msgs.isEmpty ? null : '点按查看上下文',
      ),
      if (msgs.isEmpty) const _Empty('没有符合条件的消息'),
      for (final m in msgs) message(m, null, highlightQuery: q.text),
    ];
  }

  Widget message(Data m, String? mark, {String highlightQuery = ''}) {
    final p = JadeGlassPalette.of(context);
    final senderId = m['sender']?.toString() ?? '';
    return _Panel(
      onTap: () => _openContextSheet(m),
      child: Padding(
        padding: const EdgeInsets.all(13),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _senderMiniAvatar(senderId, size: 36),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          label(senderId),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _date(m['at']),
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 11,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  _highlightedPreview(
                    _formatReadableMessage(m),
                    highlightQuery,
                    p,
                  ),
                ],
              ),
            ),
            if (admin && mark != null)
              IconButton(
                tooltip: '移除',
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                padding: EdgeInsets.zero,
                icon: Icon(
                  Icons.remove_circle_outline_rounded,
                  color: p.dangerFg,
                  size: 19,
                ),
                onPressed: () =>
                    run('mark', {'id': m['id'], 'kind': mark, 'on': false}),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _openContextSheet(Data m) async {
    try {
      final d = await api.call('search', {'around': m['id']});
      if (!mounted) return;
      final rows = _rows(d['messages']).reversed.toList();
      final target = GlobalKey();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (target.currentContext != null) {
          Scrollable.ensureVisible(target.currentContext!, alignment: .45);
        }
      });
      await showAppSheet<void>(
        context: context,
        builder: (c) {
          final cp = JadeGlassPalette.of(c);
          final spec = ShopSkin.of(c).spec;
          final dark = cp.isDark;
          final accent = spec.accent(dark);
          final accentEnd = dark ? spec.accentEndDark : spec.accentEndLight;
          final maxBubbleWidth = MediaQuery.sizeOf(c).width * 0.66;

          final children = <Widget>[];
          int? prevAt;
          for (final row in rows) {
            final int at = (row['at'] as num?)?.toInt() ?? 0;
            if (prevAt == null || (at - prevAt).abs() >= 300000) {
              children.add(
                Padding(
                  padding: EdgeInsets.only(
                    top: prevAt == null ? 2 : 12,
                    bottom: 10,
                  ),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: cp.softChipBg,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        _date(at),
                        style: TextStyle(
                          color: cp.textSecondary,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }
            prevAt = at;

            final isTarget = row['id'] == m['id'];
            final senderId = row['sender']?.toString() ?? '';
            final isMe = senderId == _me;
            final bubbleRadius = BorderRadius.only(
              topLeft: Radius.circular(isMe ? 16 : 5),
              topRight: Radius.circular(isMe ? 5 : 16),
              bottomLeft: const Radius.circular(16),
              bottomRight: const Radius.circular(16),
            );
            final bubble = Container(
              constraints: BoxConstraints(maxWidth: maxBubbleWidth),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                borderRadius: bubbleRadius,
                color: isTarget
                    ? (dark ? cp.glassCardBg : Colors.white)
                    : isMe
                    ? accent.withValues(alpha: dark ? 0.24 : 0.13)
                    : cp.softChipBg,
                border: Border.all(
                  color: isTarget
                      ? accent.withValues(alpha: dark ? 0.55 : 0.38)
                      : isMe
                      ? accent.withValues(alpha: dark ? 0.32 : 0.22)
                      : cp.softChipBorder,
                  width: isTarget ? 1.2 : 0.85,
                ),
              ),
              child: row['type'] == 2
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: _Picture(row),
                    )
                  : SelectableText(
                      _formatReadableMessage(row),
                      style: TextStyle(
                        color: cp.textPrimary,
                        fontSize: 13.5,
                        fontWeight: isTarget ? FontWeight.w600 : FontWeight.w400,
                        height: 1.45,
                      ),
                    ),
            );

            final bubbleRow = Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: isMe
                  ? MainAxisAlignment.end
                  : MainAxisAlignment.start,
              children: [
                if (!isMe) ...[
                  _senderMiniAvatar(senderId, size: 32, circle: true),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Column(
                    crossAxisAlignment: isMe
                        ? CrossAxisAlignment.end
                        : CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(
                          left: 3,
                          right: 3,
                          bottom: 3,
                        ),
                        child: Text(
                          label(senderId),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: cp.textSecondary,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      bubble,
                    ],
                  ),
                ),
                if (isMe) ...[
                  const SizedBox(width: 8),
                  _senderMiniAvatar(senderId, size: 32, circle: true),
                ],
              ],
            );

            if (isTarget) {
              children.add(
                Container(
                  key: target,
                  margin: const EdgeInsets.symmetric(vertical: 6),
                  padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        accent.withValues(alpha: dark ? 0.22 : 0.11),
                        accentEnd.withValues(alpha: dark ? 0.16 : 0.08),
                      ],
                    ),
                    border: Border.all(
                      color: accent.withValues(alpha: dark ? 0.55 : 0.40),
                      width: 1.4,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: accent.withValues(alpha: dark ? 0.20 : 0.12),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 7),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2.5,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            gradient: LinearGradient(colors: [accent, accentEnd]),
                          ),
                          child: const Text(
                            '✦ 当前定位消息',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              height: 1.15,
                            ),
                          ),
                        ),
                      ),
                      bubbleRow,
                    ],
                  ),
                ),
              );
            } else {
              children.add(
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: bubbleRow,
                ),
              );
            }
          }

          return AppSheet(
            title: Row(
              children: [
                const Expanded(child: Text('原消息与上下文')),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: dark ? 0.22 : 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '共 ${rows.length} 条',
                    style: TextStyle(
                      color: accent,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
            content: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          );
        },
      );
    } catch (e) {
      if (mounted) _toast(context, '$e');
    }
  }

  List<Widget> detail(Data v) {
    final p = JadeGlassPalette.of(context);
    final accent = ShopSkin.of(context).spec.accent(p.isDark);
    final k = v['kind'], ended = v['ended'] == true;
    final options = (v['options'] as List? ?? []).cast<String>();
    final entries = _rows(v['entries']);
    final joined = entries.any((e) => e['user'] == _me);
    final owner = v['owner'] == _me;
    final act = !muted && !ended;
    final int pollTotal = (v['total'] as num?)?.toInt() ?? 0;

    return [
      _Panel(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${label(v['owner'])} · ${_date(v['at'])}',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.5,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  if (k == 'notice')
                    _StatusPill(
                      v['ack'] == true ? '已确认' : '待确认',
                      fg: v['ack'] == true ? accent : const Color(0xFFD97706),
                      bg: v['ack'] == true
                          ? accent.withValues(alpha: p.isDark ? 0.2 : 0.12)
                          : const Color(0xFFF59E0B).withValues(alpha: 0.15),
                    )
                  else
                    _StatusPill(
                      const {'dice', 'wheel', 'truth'}.contains(k)
                          ? '已完成'
                          : ended
                          ? '已结束'
                          : '进行中',
                      fg: ended ? p.textSecondary : accent,
                      bg: ended
                          ? p.softChipBg
                          : accent.withValues(alpha: p.isDark ? 0.2 : 0.12),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (_games.contains(k)) ...[
                _Game(v),
                const SizedBox(height: 12),
              ],
              if (k == 'draw' || !_games.contains(k))
                Text(
                  v['title'],
                  style: TextStyle(
                    fontSize: 19.5,
                    fontWeight: FontWeight.w800,
                    color: p.textPrimary,
                    height: 1.3,
                  ),
                ),
              if (v['until'] != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (k == 'poll') ...[
                        _MiniTag(v['multi'] == true ? '多选' : '单选'),
                        _MiniTag(v['anonymous'] == true ? '匿名投票' : '公开投票'),
                        _MiniTag('$pollTotal 人参与'),
                      ],
                      _MiniTag(ended ? '已结束' : '截止 ${_date(v["until"])}'),
                    ],
                  ),
                ),
              if (k == 'notice') ...[
                const SizedBox(height: 14),
                SelectableText(
                  v['body'],
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 14.5,
                    height: 1.6,
                  ),
                ),
                if (v['photo'] != null) ...[
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: _Picture(v['photo']),
                  ),
                ],
                const SizedBox(height: 18),
                _PrimaryButton(
                  v['ack'] == true ? '已确认' : '我已阅读并确认',
                  icon: Icons.check_circle_outline_rounded,
                  onPressed: v['ack'] == true
                      ? null
                      : () => run('ack', {'id': id}),
                ),
                if (admin) ...[
                  const SizedBox(height: 16),
                  Builder(
                    builder: (c) {
                      final conf = (v['confirmed'] as List).cast<String>();
                      final pend = (v['pending'] as List).cast<String>();
                      final sum = math.max(1, conf.length + pend.length);
                      return Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: p.softChipBg,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              '已确认 ${conf.length} 人 · 待确认 ${pend.length} 人',
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 8),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: LinearProgressIndicator(
                                value: conf.length / sum,
                                minHeight: 6,
                                color: accent,
                                backgroundColor: p.dangerFg.withValues(
                                  alpha: 0.18,
                                ),
                              ),
                            ),
                            for (final key in ['confirmed', 'pending'])
                              if ((v[key] as List).isNotEmpty) ...[
                                const SizedBox(height: 7),
                                Text(
                                  '${key == 'pending' ? '待确认' : '已确认'}：${(v[key] as List).cast<String>().map(label).join('、')}',
                                  style: TextStyle(
                                    color: p.textSecondary,
                                    fontSize: 12,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            if (pend.isNotEmpty && !muted) ...[
                              const SizedBox(height: 10),
                              _SecondaryButton(
                                '提醒未确认成员',
                                icon: Icons.notifications_active_outlined,
                                onPressed: () => run('remind', {'id': id}),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ],
              if (k == 'poll') ...[
                const SizedBox(height: 16),
                for (final (i, t) in options.indexed) ...[
                  Builder(
                    builder: (c) {
                      final count = (v['counts'][i] as num?)?.toInt() ?? 0;
                      final ratio = count / math.max(1, pollTotal);
                      final pct = (ratio * 100).round();
                      final sel = choices.contains(i);
                      final voters = v['votes'] != null
                          ? [
                              for (final e in (v['votes'] as Data).entries)
                                if ((e.value as List).contains(i)) label(e.key),
                            ]
                          : <String>[];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Material(
                          color: Colors.transparent,
                          borderRadius: BorderRadius.circular(15),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(15),
                            onTap: !act
                                ? null
                                : () => setState(() {
                                    dirty = true;
                                    if (v['multi'] != true) choices.clear();
                                    if (sel) {
                                      choices.remove(i);
                                    } else {
                                      choices.add(i);
                                    }
                                  }),
                            child: Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(15),
                                color: sel
                                    ? accent.withValues(
                                        alpha: p.isDark ? 0.16 : 0.08,
                                      )
                                    : p.softChipBg,
                                border: Border.all(
                                  color: sel ? accent : p.softChipBorder,
                                  width: sel ? 1.5 : 1,
                                ),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(14),
                                child: Stack(
                                  children: [
                                    Positioned.fill(
                                      child: FractionallySizedBox(
                                        alignment: Alignment.centerLeft,
                                        widthFactor: ratio.clamp(0.0, 1.0),
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(
                                            color: accent.withValues(
                                              alpha: p.isDark ? 0.22 : 0.12,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 11,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Container(
                                                width: 19,
                                                height: 19,
                                                decoration: BoxDecoration(
                                                  shape: v['multi'] == true
                                                      ? BoxShape.rectangle
                                                      : BoxShape.circle,
                                                  borderRadius:
                                                      v['multi'] == true
                                                      ? BorderRadius.circular(5)
                                                      : null,
                                                  color: sel
                                                      ? accent
                                                      : Colors.transparent,
                                                  border: Border.all(
                                                    color: sel
                                                        ? accent
                                                        : p.textSecondary
                                                              .withValues(
                                                                alpha: 0.45,
                                                              ),
                                                    width: 1.6,
                                                  ),
                                                ),
                                                child: sel
                                                    ? const Icon(
                                                        Icons.check_rounded,
                                                        size: 13,
                                                        color: Colors.white,
                                                      )
                                                    : null,
                                              ),
                                              const SizedBox(width: 10),
                                              Expanded(
                                                child: Text(
                                                  t,
                                                  style: TextStyle(
                                                    color: p.textPrimary,
                                                    fontSize: 14,
                                                    fontWeight: sel
                                                        ? FontWeight.w700
                                                        : FontWeight.w600,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Text(
                                                '$count 票 · $pct%',
                                                style: TextStyle(
                                                  color: sel
                                                      ? accent
                                                      : p.textSecondary,
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w700,
                                                  fontFeatures: const [
                                                    FontFeature.tabularFigures(),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                          if (voters.isNotEmpty) ...[
                                            const SizedBox(height: 5),
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                left: 29,
                                              ),
                                              child: Text(
                                                voters.join('、'),
                                                style: TextStyle(
                                                  color: p.textSecondary,
                                                  fontSize: 11.5,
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
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
                const SizedBox(height: 8),
                if (act)
                  _PrimaryButton(
                    (v['mine'] as List).isEmpty ? '提交投票' : '更新投票',
                    icon: Icons.how_to_vote_rounded,
                    onPressed: choices.isEmpty
                        ? null
                        : () => run('vote', {
                            'id': id,
                            'choices': choices.toList(),
                          }),
                  ),
              ],
              if (k == 'chain') ...[
                const SizedBox(height: 14),
                _SectionHeader('已有 ${entries.length} 人接龙'),
                if (entries.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text(
                      '还没有成员参加，快来抢占第 1 位',
                      style: TextStyle(color: p.textSecondary, fontSize: 13),
                    ),
                  )
                else
                  for (final (i, e) in entries.indexed)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      decoration: i == entries.length - 1
                          ? null
                          : BoxDecoration(
                              border: Border(
                                bottom: BorderSide(
                                  color: p.softChipBorder.withValues(
                                    alpha: 0.6,
                                  ),
                                ),
                              ),
                            ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              color: accent.withValues(
                                alpha: p.isDark ? 0.22 : 0.12,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              '${i + 1}'.padLeft(2, '0'),
                              style: TextStyle(
                                color: accent,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  label(e['user']),
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  e['note'],
                                  style: TextStyle(
                                    color: p.textSecondary,
                                    fontSize: 13,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                if (act) ...[
                  const SizedBox(height: 8),
                  _Field(note, '填写接龙内容', icon: Icons.edit_note_rounded),
                  _PrimaryButton(
                    joined ? '更新内容' : '参加接龙',
                    icon: Icons.check_rounded,
                    onPressed: () {
                      if (note.text.trim().isNotEmpty) {
                        run('join', {'id': id, 'note': note.text});
                      }
                    },
                  ),
                  if (joined) ...[
                    const SizedBox(height: 8),
                    _SecondaryButton(
                      '退出接龙',
                      danger: true,
                      onPressed: () => run('join', {'id': id, 'note': ''}),
                    ),
                  ],
                ],
              ],
              if (k == 'draw') ...[
                const SizedBox(height: 10),
                if (v['word'] != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: p.isDark ? 0.18 : 0.10),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '谜底 · ${v["word"]}',
                      style: TextStyle(
                        color: accent,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ),
                if (v['winner'] != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      '🎉 ${label(v["winner"])} 猜对了！',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  )
                else if (v['last'] != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      '${label(v["player"])} 猜了「${v["last"]}」',
                      style: TextStyle(color: p.textSecondary, fontSize: 13),
                    ),
                  ),
                if (act && !owner) ...[
                  const SizedBox(height: 8),
                  _Field(note, '输入你的答案', icon: Icons.lightbulb_outline_rounded),
                  _PrimaryButton(
                    '猜一猜',
                    icon: Icons.send_rounded,
                    onPressed: () =>
                        run('guess', {'id': id, 'guess': note.text}),
                  ),
                ] else if (!ended)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      '等待群友猜中，5 分钟后自动揭晓谜底',
                      style: TextStyle(color: p.textSecondary, fontSize: 13),
                    ),
                  ),
              ],
              if (act &&
                  (owner || admin) &&
                  ['poll', 'chain', 'draw'].contains(k)) ...[
                const SizedBox(height: 10),
                _SecondaryButton(
                  '提前结束',
                  danger: true,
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
                ),
              ],
            ],
          ),
        ),
      ),
      if (_games.contains(k) && !muted)
        _SecondaryButton(
          '再玩一局',
          icon: Icons.replay_rounded,
          onPressed: () async {
            final item = await Navigator.push<Data>(
              context,
              MaterialPageRoute(builder: (_) => _Editor(api, k, seed: v)),
            );
            if (!mounted || item == null) return;
            share(item);
            await go(item);
          },
        ),
    ];
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.onTap, this.marginBottom = 10});
  final Widget child;
  final VoidCallback? onTap;
  final double marginBottom;
  @override
  Widget build(BuildContext c) {
    final card = JadeGlassCard(
      padding: EdgeInsets.zero,
      child: Material(
        color: Colors.transparent,
        child: onTap != null
            ? InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: onTap,
                child: child,
              )
            : child,
      ),
    );
    if (marginBottom <= 0) return card;
    return Padding(
      padding: EdgeInsets.only(bottom: marginBottom),
      child: card,
    );
  }
}

class _ColorBadge extends StatelessWidget {
  const _ColorBadge(
    this.icon,
    this.colors, {
    this.size = 42,
    this.iconSize = 21,
    this.radius = 14,
  });
  final IconData icon;
  final List<Color> colors;
  final double size;
  final double iconSize;
  final double radius;
  @override
  Widget build(BuildContext c) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: colors,
      ),
      boxShadow: [
        BoxShadow(
          color: colors.first.withValues(alpha: 0.28),
          blurRadius: 10,
          offset: const Offset(0, 4),
        ),
      ],
    ),
    child: Icon(icon, color: Colors.white, size: iconSize),
  );
}

class _RankBadge extends StatelessWidget {
  const _RankBadge(this.rank);
  final int rank;
  @override
  Widget build(BuildContext c) {
    final p = JadeGlassPalette.of(c);
    final List<Color>? grad = switch (rank) {
      1 => const [Color(0xFFFBBF24), Color(0xFFF59E0B)],
      2 => const [Color(0xFF94A3B8), Color(0xFF64748B)],
      3 => const [Color(0xFFFB923C), Color(0xFFEA580C)],
      _ => null,
    };
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(9),
        color: grad == null ? p.softChipBg : null,
        gradient: grad != null
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: grad,
              )
            : null,
      ),
      alignment: Alignment.center,
      child: Text(
        '$rank',
        style: TextStyle(
          color: grad != null ? Colors.white : p.textSecondary,
          fontSize: 13,
          fontWeight: FontWeight.w800,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill(this.text, {required this.fg, required this.bg});
  final String text;
  final Color fg;
  final Color bg;
  @override
  Widget build(BuildContext c) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      text,
      style: TextStyle(
        color: fg,
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
        height: 1.15,
      ),
    ),
  );
}

class _MiniTag extends StatelessWidget {
  const _MiniTag(this.text);
  final String text;
  @override
  Widget build(BuildContext c) {
    final p = JadeGlassPalette.of(c);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8.5, vertical: 3.5),
      decoration: BoxDecoration(
        color: p.softChipBg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: p.textSecondary,
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton(
    this.label, {
    this.icon,
    this.onPressed,
    this.height = 48,
  });
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final double height;
  @override
  Widget build(BuildContext c) {
    final p = JadeGlassPalette.of(c);
    final spec = ShopSkin.of(c).spec;
    final dark = p.isDark;
    final accent = spec.accent(dark);
    final accentEnd = dark ? spec.accentEndDark : spec.accentEndLight;
    final onAccent =
        ThemeData.estimateBrightnessForColor(accent) == Brightness.dark
        ? Colors.white
        : Colors.black;
    final disabled = onPressed == null;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(15),
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: disabled
              ? [
                  accent.withValues(alpha: 0.35),
                  accentEnd.withValues(alpha: 0.35),
                ]
              : [accent, accentEnd],
        ),
        boxShadow: disabled
            ? null
            : [
                BoxShadow(
                  color: accent.withValues(alpha: dark ? 0.30 : 0.24),
                  blurRadius: 12,
                  offset: const Offset(0, 5),
                ),
              ],
      ),
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: Colors.transparent,
          disabledBackgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          foregroundColor: onAccent,
          disabledForegroundColor: onAccent.withValues(alpha: 0.72),
          minimumSize: Size.fromHeight(height),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        onPressed: onPressed,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 18),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      ),
    );
  }
}

class _SecondaryButton extends StatelessWidget {
  const _SecondaryButton(
    this.label, {
    this.icon,
    this.onPressed,
    this.danger = false,
  });
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool danger;
  @override
  Widget build(BuildContext c) {
    final p = JadeGlassPalette.of(c);
    final accent = danger
        ? p.dangerFg
        : ShopSkin.of(c).spec.accent(p.isDark);
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(44),
        backgroundColor: danger
            ? p.dangerFg.withValues(alpha: p.isDark ? 0.14 : 0.08)
            : p.softChipBg,
        foregroundColor: accent,
        side: BorderSide(
          color: accent.withValues(alpha: p.isDark ? 0.38 : 0.26),
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
      ),
      onPressed: onPressed,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 17),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.text, {this.trailing});
  final String text;
  final String? trailing;
  @override
  Widget build(BuildContext c) {
    final p = JadeGlassPalette.of(c);
    return Padding(
      padding: const EdgeInsets.fromLTRB(3, 10, 3, 9),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: p.textPrimary,
                fontWeight: FontWeight.w800,
                fontSize: 15.5,
              ),
            ),
          ),
          if (trailing != null)
            Text(
              trailing!,
              style: TextStyle(color: p.textSecondary, fontSize: 11.5),
            ),
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;
  @override
  Widget build(BuildContext c) => _SectionHeader(text);
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);
  final String text;
  @override
  Widget build(BuildContext c) {
    final p = JadeGlassPalette.of(c);
    return _Panel(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
        child: Column(
          children: [
            Icon(
              Icons.inbox_rounded,
              size: 32,
              color: p.textSecondary.withValues(alpha: 0.55),
            ),
            const SizedBox(height: 8),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 13,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field(
    this.controller,
    this.title, {
    this.lines = 1,
    this.hide = false,
    this.icon,
  });
  final TextEditingController controller;
  final String title;
  final int lines;
  final bool hide;
  final IconData? icon;
  @override
  Widget build(BuildContext c) {
    final p = JadeGlassPalette.of(c);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: TextField(
        controller: controller,
        minLines: lines,
        maxLines: lines == 1 ? 1 : 12,
        obscureText: hide,
        style: TextStyle(color: p.textPrimary, fontSize: 14.5),
        decoration: InputDecoration(
          labelText: title,
          prefixIcon: icon != null
              ? Icon(icon, size: 19, color: p.textSecondary)
              : null,
          filled: true,
          fillColor: p.softChipBg,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 12,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: p.softChipBorder),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: p.softChipBorder),
          ),
        ),
      ),
    );
  }
}

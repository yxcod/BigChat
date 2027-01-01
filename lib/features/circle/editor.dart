part of 'circle.dart';

const _prompts = {
  '幸运转盘': ['火锅', '烤肉', '披萨', '寿司', '面馆', '家常菜'],
  '真心话': ['最近一次笑到停不下来是因为什么？', '小时候最想成为什么人？', '哪件小事会让你特别开心？', '如果能立刻飞去任何地方，你想去哪？'],
  '大冒险': ['用三个表情符号在群里讲一个故事', '模仿一种动物的叫声发语音到群里', '给群友送一句押韵的彩虹屁祝福', '用播音腔朗读上一条群消息'],
};

const _wheelTemplates = <(String, IconData, List<String>)>[
  ('今天吃什么', Icons.restaurant_rounded, ['火锅', '烤肉', '披萨', '寿司', '面馆', '家常菜']),
  ('周末去哪玩', Icons.explore_rounded, ['看电影', '密室逃脱', '露营野餐', '剧本杀', '逛展打卡', '电玩城']),
  ('聚会惩罚', Icons.celebration_rounded, ['真心话', '唱首歌', '发小红包', '模仿表情', '讲冷笑话', '夸右桌']),
  ('谁买单', Icons.payments_rounded, ['发起人请', 'AA平摊', '猜拳决定', '下次再请', '点数最小', '群主赞助']),
  ('下班干嘛', Icons.nightlife_rounded, ['去健身', '回家躺平', '开黑两把', '约顿宵夜', '早点睡觉', '散步听歌']),
];

const _truthPacks = <String, List<(String, IconData, List<String>)>>{
  '真心话': [
    (
      '破冰暖场',
      Icons.local_fire_department_rounded,
      ['最近一次笑到停不下来是因为什么？', '小时候最想成为什么人？', '哪件小事会让你特别开心？', '如果能立刻飞去任何地方，你想去哪？'],
    ),
    (
      '走心八卦',
      Icons.favorite_rounded,
      ['手机里最舍不得删的一张照片是什么？', '做过最冲动但最不后悔的一件事？', '如果能回到三年前，最想对自己说什么？', '最近一次被一个人暖到是什么时候？'],
    ),
    (
      '社死糗事',
      Icons.sentiment_very_satisfied_rounded,
      ['发错群最尴尬的一次消息是什么？', '当众叫错人名字或认错人的名场面？', '小时候干过最离谱的一件调皮事？', '有没有哪次装懂结果当场翻车？'],
    ),
    (
      '职场吐槽',
      Icons.work_outline_rounded,
      ['如果明天突然不用上班，第一件事干嘛？', '听过最离谱的一句“画大饼”是什么？', '上班摸鱼时最常干的一件事？', '最想和哪位同事互换一天身份？'],
    ),
  ],
  '大冒险': [
    (
      '社牛演技',
      Icons.theater_comedy_rounded,
      ['用三个表情符号在群里讲一个故事', '模仿一种动物的叫声发语音到群里', '给群友送一句押韵的彩虹屁祝福', '用播音腔朗读上一条群消息'],
    ),
    (
      '声音挑战',
      Icons.mic_rounded,
      ['用夹子音说一句“大家辛苦啦”发语音', '清唱 5 秒最近单曲循环的一首歌', '用方言念一段今天看到的趣闻', '深情朗诵一句外卖评价发语音'],
    ),
    (
      '群聊整活',
      Icons.forum_rounded,
      ['把群昵称改成群友投票决定的称号 10 分钟', '晒出手机最近使用过的 3 个表情包', '用倒装句连续回复接下来的 3 条群消息', '拍一张手边离你最近的物品发到群里'],
    ),
    (
      '豪爽惩罚',
      Icons.card_giftcard_rounded,
      ['发一个拼手气小红包给群友沾沾喜气', '点名夸奖群里上一位发言的朋友 3 个优点', '给下一次群聚餐承包第一轮饮料', '手写一张“今天也很棒”纸条拍照发群'],
    ),
  ],
};

class _Editor extends StatefulWidget {
  const _Editor(this.api, this.kind, {this.seed});
  final _Api api;
  final String kind;
  final Data? seed;
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  final title = TextEditingController(), body = TextEditingController();
  final options = <String, TextEditingController>{};
  final TextEditingController _wheelInput = TextEditingController();
  final FocusNode _wheelFocus = FocusNode();
  final TextEditingController _truthInput = TextEditingController();
  final FocusNode _truthFocus = FocusNode();
  late List<String> _wheelItems;
  late Map<String, List<String>> _truthDecks;
  double _wheelPreviewTurns = 0;
  int _truthPreviewIdx = 0;
  List<Data> _serverTemplates = [];
  int? _selectedServerTplId;
  bool _savingTpl = false;
  String get k => widget.kind;
  late String mode = widget.seed?['mode'] ?? (k == 'wheel' ? '幸运转盘' : '真心话');
  bool busy = false, anonymous = false, multi = false;
  int minutes = 1440;
  Data? photo;
  final strokes = <List<int>>[];
  int color = 0;
  String token = '';

  @override
  void initState() {
    super.initState();
    for (final e in _prompts.entries) {
      options[e.key] = TextEditingController(text: e.value.join('\n'));
    }
    if (widget.seed?['options'] != null) {
      options[mode]!.text = widget.seed!['options'].join('\n');
    }
    final seedList = widget.seed?['options'];
    if (k == 'wheel' && seedList is List && seedList.isNotEmpty) {
      final seen = <String>{};
      _wheelItems = [
        for (final raw in seedList)
          if (raw.toString().trim().isNotEmpty &&
              seen.add(raw.toString().trim()))
            raw.toString().trim(),
      ].take(12).toList();
      if (_wheelItems.isEmpty) {
        _wheelItems = List<String>.from(_wheelTemplates.first.$3);
      }
    } else {
      _wheelItems = List<String>.from(_wheelTemplates.first.$3);
    }

    _truthDecks = {
      '真心话': List<String>.from(_truthPacks['真心话']!.first.$3),
      '大冒险': List<String>.from(_truthPacks['大冒险']!.first.$3),
    };
    if (k == 'truth' && seedList is List && seedList.isNotEmpty) {
      final seen = <String>{};
      final cleaned = [
        for (final raw in seedList)
          if (raw.toString().trim().isNotEmpty &&
              seen.add(raw.toString().trim()))
            raw.toString().trim(),
      ].take(12).toList();
      if (cleaned.isNotEmpty && _truthDecks.containsKey(mode)) {
        _truthDecks[mode] = cleaned;
      }
    }

    if (k == 'wheel' || k == 'truth') {
      _loadServerTemplates();
    }
  }

  @override
  void dispose() {
    title.dispose();
    body.dispose();
    _wheelInput.dispose();
    _wheelFocus.dispose();
    _truthInput.dispose();
    _truthFocus.dispose();
    for (final t in options.values) {
      t.dispose();
    }
    super.dispose();
  }

  // -------------------- Server Templates (Wheel & Truth) --------------------

  List<String> _extractOptions(Data tpl) {
    final raw = tpl['options'];
    if (raw is! List) return const [];
    return [
      for (final e in raw)
        if (e.toString().trim().isNotEmpty) e.toString().trim(),
    ];
  }

  bool _sameList(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  List<Data> get _visibleServerTemplates {
    return [
      for (final tpl in _serverTemplates)
        if (tpl['kind'] == k && (k != 'truth' || tpl['mode'] == mode)) tpl,
    ];
  }

  int? get _activeServerTemplateId {
    final current = k == 'wheel' ? _wheelItems : _currentTruthDeck;
    for (final tpl in _visibleServerTemplates) {
      if (_sameList(_extractOptions(tpl), current)) {
        return (tpl['id'] as num?)?.toInt();
      }
    }
    return null;
  }

  Data? get _selectedEditableServerTemplate {
    final targetId = _selectedServerTplId ?? _activeServerTemplateId;
    if (targetId == null) return null;
    for (final tpl in _visibleServerTemplates) {
      if ((tpl['id'] as num?)?.toInt() == targetId &&
          tpl['canDelete'] == true) {
        return tpl;
      }
    }
    return null;
  }

  Future<void> _loadServerTemplates() async {
    try {
      final resp = await widget.api.call('tpl_list', {'kind': k});
      if (!mounted) return;
      final rows = _rows(resp['templates']);
      setState(() {
        _serverTemplates = rows;
      });
    } catch (_) {
      // Gracefully ignore if backend does not yet support custom templates.
    }
  }

  void _applyServerTemplate(Data tpl) {
    final opts = _extractOptions(tpl);
    if (opts.isEmpty) return;
    final id = (tpl['id'] as num?)?.toInt();
    setState(() {
      _selectedServerTplId = id;
      if (k == 'wheel') {
        _wheelItems = List<String>.from(opts);
        _wheelPreviewTurns += 0.12;
      } else if (k == 'truth') {
        _truthDecks[mode] = List<String>.from(opts);
        _truthPreviewIdx = 0;
      }
    });
    if (k == 'wheel') {
      _wheelInput.clear();
    } else if (k == 'truth') {
      _truthInput.clear();
    }
  }

  Future<void> _saveCurrentAsTemplate() async {
    if (_savingTpl) return;
    if (k == 'wheel' && _wheelInput.text.trim().isNotEmpty) {
      _addWheelOption(silentIfEmpty: true);
    } else if (k == 'truth' && _truthInput.text.trim().isNotEmpty) {
      _addTruthOption(silentIfEmpty: true);
    }
    final items = k == 'wheel' ? _wheelItems : _currentTruthDeck;
    if (items.length < 2 ||
        items.length > 12 ||
        items.toSet().length != items.length) {
      _toast(context, '请先准备 2 至 12 个不同选项再保存模板');
      return;
    }

    final existing = _selectedEditableServerTemplate;
    final result = await showDialog<({String name, bool overwrite})>(
      context: context,
      builder: (ctx) => _SaveTemplateDialog(
        kindLabel: k == 'wheel' ? '幸运转盘' : mode,
        itemCount: items.length,
        existingName: existing?['name']?.toString(),
      ),
    );
    if (!mounted || result == null) return;
    final name = result.name.trim();
    if (name.isEmpty) {
      _toast(context, '请输入模板名称');
      return;
    }

    setState(() => _savingTpl = true);
    try {
      final payload = <String, dynamic>{
        'kind': k,
        if (k == 'truth') 'mode': mode,
        'name': name,
        'options': List<String>.from(items),
        if (result.overwrite && existing != null) 'id': existing['id'],
      };
      final resp = await widget.api.call('tpl_save', payload);
      if (!mounted) return;
      final saved = resp['template'];
      if (saved is Map) {
        final savedData = Data.from(saved);
        final savedId = (savedData['id'] as num?)?.toInt();
        setState(() {
          _serverTemplates = [
            savedData,
            for (final t in _serverTemplates)
              if ((t['id'] as num?)?.toInt() != savedId) t,
          ];
          _selectedServerTplId = savedId;
        });
      }
      _toast(context, result.overwrite ? '模板「$name」已更新' : '模板「$name」已保存到服务器');
    } catch (e) {
      if (mounted) _toast(context, '$e');
    } finally {
      if (mounted) setState(() => _savingTpl = false);
    }
  }

  Future<bool> _deleteServerTemplate(Data tpl) async {
    final id = (tpl['id'] as num?)?.toInt();
    if (id == null) return false;
    try {
      await widget.api.call('tpl_del', {'id': id});
      if (!mounted) return false;
      setState(() {
        _serverTemplates.removeWhere((t) => (t['id'] as num?)?.toInt() == id);
        if (_selectedServerTplId == id) _selectedServerTplId = null;
      });
      _toast(context, '已删除模板「${tpl['name'] ?? ''}」');
      return true;
    } catch (e) {
      if (mounted) _toast(context, '$e');
      return false;
    }
  }

  Future<void> _openManageTemplatesSheet() async {
    final accent = ShopSkin.of(context).spec.accent(
      JadeGlassPalette.of(context).isDark,
    );
    await showAppSheet<void>(
      context: context,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final p = JadeGlassPalette.of(ctx);
          final list = _visibleServerTemplates;
          return AppSheet(
            title: Text(k == 'wheel' ? '已保存的转盘模板' : '已保存的$mode模板'),
            list: list.isEmpty
                ? SliverList.list(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 32),
                        child: Text(
                          '暂无已保存的模板',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                    ],
                  )
                : SliverList.separated(
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (c, i) {
                      final tpl = list[i];
                      final opts = _extractOptions(tpl);
                      final ownerName = (tpl['ownerName'] ?? tpl['owner'] ?? '')
                          .toString();
                      final canDelete = tpl['canDelete'] == true;
                      final tplId = (tpl['id'] as num?)?.toInt();
                      final isActive = _activeServerTemplateId == tplId;
                      return Material(
                        color: isActive
                            ? accent.withValues(alpha: p.isDark ? 0.22 : 0.10)
                            : p.softChipBg,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(
                            color: isActive ? accent : p.softChipBorder,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () {
                            _applyServerTemplate(tpl);
                            Navigator.pop(sheetCtx);
                          },
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.bookmark_rounded,
                                  size: 18,
                                  color: accent,
                                ),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              '${tpl['name'] ?? ''}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: p.textPrimary,
                                                fontSize: 14,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            '${opts.length} 项',
                                            style: TextStyle(
                                              color: accent,
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        '${ownerName.isNotEmpty ? '$ownerName · ' : ''}${opts.take(3).join(' / ')}',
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
                                if (canDelete)
                                  IconButton(
                                    key: ValueKey('delete_server_tpl_$tplId'),
                                    tooltip: '删除模板',
                                    icon: Icon(
                                      Icons.delete_outline_rounded,
                                      size: 19,
                                      color: p.dangerFg,
                                    ),
                                    onPressed: () async {
                                      final ok =
                                          await _deleteServerTemplate(tpl);
                                      if (ok && ctx.mounted) {
                                        setSheetState(() {});
                                      }
                                    },
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          );
        },
      ),
    );
  }

  // -------------------- Lucky Wheel Helpers --------------------

  int get _activeWheelTemplateIndex {
    if (_activeServerTemplateId != null) return -1;
    for (int i = 0; i < _wheelTemplates.length; i++) {
      if (_sameList(_wheelTemplates[i].$3, _wheelItems)) return i;
    }
    return -1;
  }

  void _applyWheelTemplate(int index) {
    final tpl = _wheelTemplates[index].$3;
    setState(() {
      _selectedServerTplId = null;
      _wheelItems = List<String>.from(tpl);
      _wheelPreviewTurns += 0.12;
    });
    _wheelInput.clear();
  }

  void _addWheelOption({bool silentIfEmpty = false}) {
    final parts = _wheelInput.text
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (parts.isEmpty) {
      if (!silentIfEmpty) _toast(context, '请输入要添加的选项');
      return;
    }
    int added = 0;
    bool hitDup = false;
    bool hitLimit = false;
    for (final raw in parts) {
      final text = raw.length > 180 ? raw.substring(0, 180) : raw;
      if (_wheelItems.contains(text)) {
        hitDup = true;
        continue;
      }
      if (_wheelItems.length >= 12) {
        hitLimit = true;
        break;
      }
      _wheelItems.add(text);
      added++;
    }
    if (added > 0) {
      setState(() {
        _wheelPreviewTurns += 0.06;
      });
      _wheelInput.clear();
    }
    if (hitLimit) {
      _toast(context, '最多支持 12 个选项');
    } else if (added == 0 && hitDup) {
      _toast(context, '该选项已经存在啦');
    }
  }

  void _removeWheelOption(int index) {
    if (index < 0 || index >= _wheelItems.length) return;
    setState(() {
      _wheelItems.removeAt(index);
      _wheelPreviewTurns -= 0.04;
    });
  }

  Future<void> _editWheelOption(int index) async {
    if (index < 0 || index >= _wheelItems.length) return;
    final edited = await showDialog<String>(
      context: context,
      builder: (ctx) => _WheelEditOptionDialog(
        initialValue: _wheelItems[index],
        dotColor: _wheelSectorColor(index),
      ),
    );
    if (!mounted || edited == null) return;
    if (edited.isEmpty) {
      _toast(context, '选项内容不能为空');
      return;
    }
    final normalized = edited.length > 180 ? edited.substring(0, 180) : edited;
    for (int i = 0; i < _wheelItems.length; i++) {
      if (i != index && _wheelItems[i] == normalized) {
        _toast(context, '该选项已经存在啦');
        return;
      }
    }
    if (_wheelItems[index] != normalized) {
      setState(() {
        _wheelItems[index] = normalized;
      });
    }
  }

  // -------------------- Truth or Dare Helpers --------------------

  List<String> get _currentTruthDeck =>
      _truthDecks[mode] ?? _truthDecks['真心话']!;

  int get _activeTruthPackIndex {
    if (_activeServerTemplateId != null) return -1;
    final packs = _truthPacks[mode] ?? const [];
    final current = _currentTruthDeck;
    for (int i = 0; i < packs.length; i++) {
      if (_sameList(packs[i].$3, current)) return i;
    }
    return -1;
  }

  void _switchTruthMode(String nextMode) {
    if (mode == nextMode) return;
    setState(() {
      mode = nextMode;
      _truthPreviewIdx = 0;
      _selectedServerTplId = null;
    });
    _truthInput.clear();
  }

  void _applyTruthPack(int index) {
    final packs = _truthPacks[mode];
    if (packs == null || index < 0 || index >= packs.length) return;
    setState(() {
      _selectedServerTplId = null;
      _truthDecks[mode] = List<String>.from(packs[index].$3);
      _truthPreviewIdx = 0;
    });
    _truthInput.clear();
  }

  void _addTruthOption({bool silentIfEmpty = false}) {
    final parts = _truthInput.text
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (parts.isEmpty) {
      if (!silentIfEmpty) _toast(context, '请输入要添加的题目');
      return;
    }
    final deck = _currentTruthDeck;
    int added = 0;
    bool hitDup = false;
    bool hitLimit = false;
    for (final raw in parts) {
      final text = raw.length > 180 ? raw.substring(0, 180) : raw;
      if (deck.contains(text)) {
        hitDup = true;
        continue;
      }
      if (deck.length >= 12) {
        hitLimit = true;
        break;
      }
      deck.add(text);
      added++;
    }
    if (added > 0) {
      setState(() {
        _truthPreviewIdx = deck.length - 1;
      });
      _truthInput.clear();
    }
    if (hitLimit) {
      _toast(context, '最多支持 12 张题目牌');
    } else if (added == 0 && hitDup) {
      _toast(context, '这道题已经在牌堆里啦');
    }
  }

  void _removeTruthOption(int index) {
    final deck = _currentTruthDeck;
    if (index < 0 || index >= deck.length) return;
    setState(() {
      deck.removeAt(index);
      if (deck.isEmpty) {
        _truthPreviewIdx = 0;
      } else if (_truthPreviewIdx >= deck.length) {
        _truthPreviewIdx = deck.length - 1;
      }
    });
  }

  Future<void> _editTruthOption(int index) async {
    final deck = _currentTruthDeck;
    if (index < 0 || index >= deck.length) return;
    final edited = await showDialog<String>(
      context: context,
      builder: (ctx) => _TruthEditOptionDialog(
        initialValue: deck[index],
        badgeColor: _truthCardColor(index),
        number: index + 1,
        mode: mode,
      ),
    );
    if (!mounted || edited == null) return;
    if (edited.isEmpty) {
      _toast(context, '题目内容不能为空');
      return;
    }
    final normalized = edited.length > 180 ? edited.substring(0, 180) : edited;
    for (int i = 0; i < deck.length; i++) {
      if (i != index && deck[i] == normalized) {
        _toast(context, '这道题已经在牌堆里啦');
        return;
      }
    }
    if (deck[index] != normalized) {
      setState(() {
        deck[index] = normalized;
        _truthPreviewIdx = index;
      });
    }
  }

  // -------------------- Shared Photo & Submit --------------------

  Future<void> pickPhoto() async {
    try {
      final d = await widget.api.call('search', {'type': 2});
      if (!mounted) return;
      final messages = _rows(d['messages']);
      if (messages.isEmpty) {
        _toast(context, '请先发一张图片到群聊');
        return;
      }
      final picked = await showAppSheet<Data>(
        context: context,
        builder: (c) => AppSheet(
          title: const Text('最近的群图片'),
          list: SliverList.builder(
            itemCount: messages.length,
            itemBuilder: (c, i) {
              final m = messages[i];
              return ListTile(
                title: Text(m['sender']),
                subtitle: Text(_date(m['at'])),
                leading: SizedBox(width: 56, child: _Picture(m)),
                onTap: () => Navigator.pop(c, m),
              );
            },
          ),
        ),
      );
      if (mounted && picked != null) setState(() => photo = picked);
    } catch (e) {
      if (mounted) _toast(context, '$e');
    }
  }

  Future<void> submit() async {
    if (busy) return;
    final fields = <String, dynamic>{'kind': k};
    if (['poll', 'chain', 'notice', 'draw'].contains(k)) {
      if (title.text.trim().isEmpty) {
        _toast(context, k == 'draw' ? '请填写谜底' : '请填写标题');
        return;
      }
      fields[k == 'draw' ? 'word' : 'title'] = title.text.trim();
    }
    if (k == 'poll' || k == 'chain') fields['minutes'] = minutes;
    if (k == 'notice') {
      if (body.text.trim().isEmpty) {
        _toast(context, '请填写公告内容');
        return;
      }
      fields['body'] = body.text;
      if (photo != null) fields['image'] = photo!['id'];
    }
    if (k == 'wheel') {
      if (_wheelInput.text.trim().isNotEmpty) {
        _addWheelOption(silentIfEmpty: true);
      }
      if (_wheelItems.length < 2 ||
          _wheelItems.length > 12 ||
          _wheelItems.toSet().length != _wheelItems.length) {
        _toast(context, '请至少添加 2 个不同选项（最多 12 项）');
        return;
      }
      fields['options'] = List<String>.from(_wheelItems);
    }
    if (k == 'truth') {
      if (_truthInput.text.trim().isNotEmpty) {
        _addTruthOption(silentIfEmpty: true);
      }
      final deck = _currentTruthDeck;
      if (deck.length < 2 ||
          deck.length > 12 ||
          deck.toSet().length != deck.length) {
        _toast(context, '请至少准备 2 张不同题目牌（最多 12 张）');
        return;
      }
      fields['options'] = List<String>.from(deck);
      fields['mode'] = mode;
    }
    if (k == 'poll') {
      final list = body.text
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      if (list.length < 2 ||
          list.length > 12 ||
          list.toSet().length != list.length) {
        _toast(context, '请分行填写 2 至 12 个不同选项');
        return;
      }
      fields['options'] = list;
      fields['multi'] = multi;
      fields['anonymous'] = anonymous;
    }
    if (k == 'draw') {
      if (strokes.isEmpty) {
        _toast(context, '请在画板上画出题目');
        return;
      }
      fields['lines'] = strokes;
    }
    if (token.isEmpty) {
      token =
          '${DateTime.now().microsecondsSinceEpoch}-${math.Random.secure().nextInt(1 << 30)}';
    }
    setState(() => busy = true);
    try {
      final d = await widget.api.call('create', {...fields, 'token': token});
      if (mounted) Navigator.pop(context, d['item']);
    } catch (e) {
      if (mounted) {
        _toast(context, '$e');
        setState(() => busy = false);
      }
    }
  }

  Widget _toggleRow({
    required String title,
    String? subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    final p = JadeGlassPalette.of(context);
    final accent = ShopSkin.of(context).spec.accent(p.isDark);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(color: p.textSecondary, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
          Switch.adaptive(
            value: value,
            onChanged: onChanged,
            activeTrackColor: accent,
          ),
        ],
      ),
    );
  }

  // -------------------- Shared Template Strip Pill --------------------

  Widget _buildTemplatePill({
    Key? key,
    required String label,
    required IconData icon,
    required bool active,
    required JadeGlassPalette p,
    required Color startColor,
    required Color endColor,
    required VoidCallback onTap,
    bool isSaved = false,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: key,
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            gradient: active
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [startColor, endColor],
                  )
                : null,
            color: active
                ? null
                : isSaved
                ? startColor.withValues(alpha: p.isDark ? 0.16 : 0.08)
                : p.glassCardBg,
            border: Border.all(
              color: active
                  ? Colors.transparent
                  : isSaved
                  ? startColor.withValues(alpha: p.isDark ? 0.42 : 0.28)
                  : p.glassCardBorder,
            ),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: startColor.withValues(alpha: 0.28),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 14.5,
                color: active ? Colors.white : startColor,
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  color: active ? Colors.white : p.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFooterActions({
    required String hint,
    required bool hasItems,
    required JadeGlassPalette p,
    required Color accent,
    required Key clearKey,
    required Key restoreKey,
    required VoidCallback onClear,
    required VoidCallback onRestore,
  }) {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 6,
      children: [
        Text(
          hint,
          style: TextStyle(color: p.textSecondary, fontSize: 11.5),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hasItems)
              TextButton.icon(
                key: const ValueKey('save_server_tpl'),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: _savingTpl ? null : _saveCurrentAsTemplate,
                icon: Icon(
                  Icons.bookmark_add_outlined,
                  size: 15,
                  color: accent,
                ),
                label: Text(
                  _savingTpl ? '保存中…' : '存为模板',
                  style: TextStyle(
                    color: accent,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            if (hasItems) ...[
              const SizedBox(width: 4),
              TextButton(
                key: clearKey,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: onClear,
                child: Text(
                  '清空全部',
                  style: TextStyle(
                    color: p.dangerFg,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ] else
              TextButton(
                key: restoreKey,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: onRestore,
                child: Text(
                  '恢复默认',
                  style: TextStyle(
                    color: accent,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  // -------------------- Lucky Wheel Scheme A UI --------------------

  Widget _buildWheelEditor(BuildContext c) {
    final p = JadeGlassPalette.of(c);
    final spec = ShopSkin.of(c).spec;
    final accent = spec.accent(p.isDark);
    final accentEnd = p.isDark ? spec.accentEndDark : spec.accentEndLight;
    final activeTpl = _activeWheelTemplateIndex;
    final activeServerId = _activeServerTemplateId;
    final savedTpls = _visibleServerTemplates;
    final count = _wheelItems.length;
    final ready = count >= 2;
    final full = count >= 12;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Panel(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '实时转盘预览',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Container(
                      key: const ValueKey('wheel_count_badge'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        color: ready
                            ? accent.withValues(alpha: p.isDark ? 0.24 : 0.13)
                            : p.dangerFg.withValues(
                                alpha: p.isDark ? 0.22 : 0.12,
                              ),
                        border: Border.all(
                          color: ready
                              ? accent.withValues(alpha: p.isDark ? 0.40 : 0.24)
                              : p.dangerFg.withValues(alpha: 0.30),
                        ),
                      ),
                      child: Text(
                        '$count / 12 项',
                        style: TextStyle(
                          color: ready ? accent : p.dangerFg,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                _WheelPreview(
                  options: _wheelItems,
                  rotationTurns: _wheelPreviewTurns,
                  onCenterTap: busy ? null : submit,
                ),
                const SizedBox(height: 6),
                Text(
                  ready
                      ? '添加或删除选项时，转盘实时更新'
                      : '至少添加 2 个选项后即可开始转动',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: ready ? p.textSecondary : p.dangerFg,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),

        // Saved Server Templates + Built-in Scenario Templates Strip
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(
            children: [
              for (int i = 0; i < savedTpls.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                _buildTemplatePill(
                  key: ValueKey('server_tpl_${savedTpls[i]['id']}'),
                  label: '${savedTpls[i]['name'] ?? ''}',
                  icon: Icons.bookmark_rounded,
                  active:
                      activeServerId == (savedTpls[i]['id'] as num?)?.toInt(),
                  isSaved: true,
                  p: p,
                  startColor: accent,
                  endColor: accentEnd,
                  onTap: () => _applyServerTemplate(savedTpls[i]),
                ),
              ],
              if (savedTpls.isNotEmpty) ...[
                const SizedBox(width: 8),
                _buildTemplatePill(
                  key: const ValueKey('manage_server_tpls'),
                  label: '管理模板',
                  icon: Icons.tune_rounded,
                  active: false,
                  isSaved: true,
                  p: p,
                  startColor: accent,
                  endColor: accentEnd,
                  onTap: _openManageTemplatesSheet,
                ),
                const SizedBox(width: 8),
              ],
              for (int i = 0; i < _wheelTemplates.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                _buildTemplatePill(
                  key: ValueKey('wheel_tpl_$i'),
                  label: _wheelTemplates[i].$1,
                  icon: _wheelTemplates[i].$2,
                  active: activeTpl == i,
                  p: p,
                  startColor: accent,
                  endColor: accentEnd,
                  onTap: () => _applyWheelTemplate(i),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        _Panel(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: TextField(
                        key: const ValueKey('wheel_option_input'),
                        controller: _wheelInput,
                        focusNode: _wheelFocus,
                        enabled: !full,
                        textInputAction: TextInputAction.done,
                        style: TextStyle(color: p.textPrimary, fontSize: 14.5),
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: full
                              ? '已达上限 12 项'
                              : '输入一个选项，如「海底捞」…',
                          hintStyle: TextStyle(
                            color: p.textSecondary,
                            fontSize: 13.5,
                          ),
                          filled: true,
                          fillColor: p.softChipBg,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 13,
                            vertical: 11,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: p.softChipBorder),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: p.softChipBorder),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: accent, width: 1.5),
                          ),
                        ),
                        onSubmitted: (_) => _addWheelOption(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        key: const ValueKey('wheel_add_button'),
                        borderRadius: BorderRadius.circular(14),
                        onTap: full ? null : () => _addWheelOption(),
                        child: Ink(
                          height: 42,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            gradient: full
                                ? null
                                : LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [accent, accentEnd],
                                  ),
                            color: full ? p.softChipBg : null,
                            boxShadow: full
                                ? null
                                : [
                                    BoxShadow(
                                      color: accent.withValues(alpha: 0.28),
                                      blurRadius: 10,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.add_rounded,
                                size: 18,
                                color: full ? p.textSecondary : Colors.white,
                              ),
                              const SizedBox(width: 2),
                              Text(
                                '添加',
                                style: TextStyle(
                                  color: full ? p.textSecondary : Colors.white,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (_wheelItems.isEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 18,
                    ),
                    decoration: BoxDecoration(
                      color: p.softChipBg.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: p.softChipBorder),
                    ),
                    child: Column(
                      children: [
                        Icon(
                          Icons.touch_app_rounded,
                          size: 22,
                          color: p.textSecondary,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '还没有选项，点上方模板或输入添加',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (int i = 0; i < _wheelItems.length; i++)
                        _buildWheelCapsule(i, _wheelItems[i], p),
                    ],
                  ),
                const SizedBox(height: 12),
                _buildFooterActions(
                  hint: '点击胶囊可编辑 · 支持 2–12 项',
                  hasItems: _wheelItems.isNotEmpty,
                  p: p,
                  accent: accent,
                  clearKey: const ValueKey('wheel_clear_all'),
                  restoreKey: const ValueKey('wheel_restore_default'),
                  onClear: () => setState(() {
                    _wheelItems.clear();
                    _selectedServerTplId = null;
                  }),
                  onRestore: () => _applyWheelTemplate(0),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildWheelCapsule(int index, String label, JadeGlassPalette p) {
    final dotColor = _wheelSectorColor(index);
    return Material(
      key: ValueKey('wheel_chip_$index'),
      color: p.softChipBg,
      clipBehavior: Clip.antiAlias,
      shape: StadiumBorder(
        side: BorderSide(
          color: dotColor.withValues(alpha: p.isDark ? 0.38 : 0.26),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: () => _editWheelOption(index),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 7, 4, 7),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8.5,
                    height: 8.5,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: dotColor,
                      boxShadow: [
                        BoxShadow(
                          color: dotColor.withValues(alpha: 0.45),
                          blurRadius: 4,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 164),
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          InkWell(
            key: ValueKey('wheel_chip_remove_$index'),
            onTap: () => _removeWheelOption(index),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(3, 7, 9, 7),
              child: Icon(
                Icons.close_rounded,
                size: 15,
                color: p.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // -------------------- Truth or Dare Scheme A UI --------------------

  Widget _buildTruthEditor(BuildContext c) {
    final p = JadeGlassPalette.of(c);
    final isDare = mode == '大冒险';
    final modeStart = isDare
        ? const Color(0xFFF59E0B)
        : const Color(0xFFF43F5E);
    final modeEnd = isDare
        ? const Color(0xFFE11D48)
        : const Color(0xFF9333EA);
    final deck = _currentTruthDeck;
    final packs = _truthPacks[mode] ?? const [];
    final activePack = _activeTruthPackIndex;
    final activeServerId = _activeServerTemplateId;
    final savedTpls = _visibleServerTemplates;
    final count = deck.length;
    final ready = count >= 2;
    final full = count >= 12;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: p.glassCardBg,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: modeStart.withValues(alpha: p.isDark ? 0.34 : 0.22),
            ),
            boxShadow: [
              BoxShadow(
                color: modeStart.withValues(alpha: p.isDark ? 0.14 : 0.08),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              for (final entry in const [
                ('真心话', Icons.favorite_rounded, Color(0xFFF43F5E), Color(0xFF9333EA)),
                ('大冒险', Icons.bolt_rounded, Color(0xFFF59E0B), Color(0xFFE11D48)),
              ])
                Expanded(
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      key: ValueKey('truth_mode_${entry.$1}'),
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => _switchTruthMode(entry.$1),
                      child: Ink(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          gradient: mode == entry.$1
                              ? LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [entry.$3, entry.$4],
                                )
                              : null,
                          boxShadow: mode == entry.$1
                              ? [
                                  BoxShadow(
                                    color: entry.$3.withValues(alpha: 0.30),
                                    blurRadius: 10,
                                    offset: const Offset(0, 3),
                                  ),
                                ]
                              : null,
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                entry.$2,
                                size: 15,
                                color: mode == entry.$1
                                    ? Colors.white
                                    : entry.$3,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '${entry.$1} · ${(_truthDecks[entry.$1] ?? const []).length}张',
                                style: TextStyle(
                                  color: mode == entry.$1
                                      ? Colors.white
                                      : p.textPrimary,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        _Panel(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '实时牌堆预览',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Container(
                      key: const ValueKey('truth_count_badge'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        color: ready
                            ? modeStart.withValues(alpha: p.isDark ? 0.24 : 0.13)
                            : p.dangerFg.withValues(
                                alpha: p.isDark ? 0.22 : 0.12,
                              ),
                        border: Border.all(
                          color: ready
                              ? modeStart.withValues(
                                  alpha: p.isDark ? 0.40 : 0.24,
                                )
                              : p.dangerFg.withValues(alpha: 0.30),
                        ),
                      ),
                      child: Text(
                        '$count / 12 张',
                        style: TextStyle(
                          color: ready ? modeStart : p.dangerFg,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                _TruthDeckPreview(
                  mode: mode,
                  options: deck,
                  previewIndex: _truthPreviewIdx,
                  onTapCard: () {
                    if (deck.length > 1) {
                      setState(() {
                        _truthPreviewIdx = (_truthPreviewIdx + 1) % deck.length;
                      });
                    }
                  },
                ),
                const SizedBox(height: 4),
                Text(
                  ready
                      ? '点卡面可翻看下一张 · 增删题目实时同步'
                      : '至少准备 2 张题目牌后即可抽牌',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: ready ? p.textSecondary : p.dangerFg,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),

        // Saved Server Templates + Built-in Theme Question Packs Strip
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(
            children: [
              for (int i = 0; i < savedTpls.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                _buildTemplatePill(
                  key: ValueKey('server_tpl_${savedTpls[i]['id']}'),
                  label: '${savedTpls[i]['name'] ?? ''}',
                  icon: Icons.bookmark_rounded,
                  active:
                      activeServerId == (savedTpls[i]['id'] as num?)?.toInt(),
                  isSaved: true,
                  p: p,
                  startColor: modeStart,
                  endColor: modeEnd,
                  onTap: () => _applyServerTemplate(savedTpls[i]),
                ),
              ],
              if (savedTpls.isNotEmpty) ...[
                const SizedBox(width: 8),
                _buildTemplatePill(
                  key: const ValueKey('manage_server_tpls'),
                  label: '管理模板',
                  icon: Icons.tune_rounded,
                  active: false,
                  isSaved: true,
                  p: p,
                  startColor: modeStart,
                  endColor: modeEnd,
                  onTap: _openManageTemplatesSheet,
                ),
                const SizedBox(width: 8),
              ],
              for (int i = 0; i < packs.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                _buildTemplatePill(
                  key: ValueKey('truth_pack_$i'),
                  label: packs[i].$1,
                  icon: packs[i].$2,
                  active: activePack == i,
                  p: p,
                  startColor: modeStart,
                  endColor: modeEnd,
                  onTap: () => _applyTruthPack(i),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        _Panel(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: TextField(
                        key: const ValueKey('truth_option_input'),
                        controller: _truthInput,
                        focusNode: _truthFocus,
                        enabled: !full,
                        textInputAction: TextInputAction.done,
                        style: TextStyle(color: p.textPrimary, fontSize: 14),
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: full
                              ? '已达上限 12 张'
                              : '写一句新的$mode题目…',
                          hintStyle: TextStyle(
                            color: p.textSecondary,
                            fontSize: 13.5,
                          ),
                          filled: true,
                          fillColor: p.softChipBg,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 13,
                            vertical: 11,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: p.softChipBorder),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: p.softChipBorder),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(
                              color: modeStart,
                              width: 1.5,
                            ),
                          ),
                        ),
                        onSubmitted: (_) => _addTruthOption(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        key: const ValueKey('truth_add_button'),
                        borderRadius: BorderRadius.circular(14),
                        onTap: full ? null : () => _addTruthOption(),
                        child: Ink(
                          height: 42,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            gradient: full
                                ? null
                                : LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [modeStart, modeEnd],
                                  ),
                            color: full ? p.softChipBg : null,
                            boxShadow: full
                                ? null
                                : [
                                    BoxShadow(
                                      color: modeStart.withValues(alpha: 0.28),
                                      blurRadius: 10,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.add_rounded,
                                size: 18,
                                color: full ? p.textSecondary : Colors.white,
                              ),
                              const SizedBox(width: 2),
                              Text(
                                '添加',
                                style: TextStyle(
                                  color: full ? p.textSecondary : Colors.white,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (deck.isEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 18,
                    ),
                    decoration: BoxDecoration(
                      color: p.softChipBg.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: p.softChipBorder),
                    ),
                    child: Column(
                      children: [
                        Icon(
                          Icons.style_outlined,
                          size: 22,
                          color: p.textSecondary,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '牌堆还是空的，点上方模板或输入新题目',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Column(
                    children: [
                      for (int i = 0; i < deck.length; i++) ...[
                        if (i > 0) const SizedBox(height: 8),
                        _buildTruthQuestionCard(i, deck[i], p),
                      ],
                    ],
                  ),
                const SizedBox(height: 12),
                _buildFooterActions(
                  hint: '点击题目可修改 · 支持 2–12 张牌',
                  hasItems: deck.isNotEmpty,
                  p: p,
                  accent: modeStart,
                  clearKey: const ValueKey('truth_clear_all'),
                  restoreKey: const ValueKey('truth_restore_default'),
                  onClear: () => setState(() {
                    deck.clear();
                    _truthPreviewIdx = 0;
                    _selectedServerTplId = null;
                  }),
                  onRestore: () => _applyTruthPack(0),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTruthQuestionCard(int index, String text, JadeGlassPalette p) {
    final badgeColor = _truthCardColor(index);
    return Material(
      key: ValueKey('truth_card_$index'),
      color: p.softChipBg,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: badgeColor.withValues(alpha: p.isDark ? 0.30 : 0.20),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: InkWell(
              onTap: () => _editTruthOption(index),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 10, 6, 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 22,
                      height: 22,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: badgeColor,
                        borderRadius: BorderRadius.circular(7),
                        boxShadow: [
                          BoxShadow(
                            color: badgeColor.withValues(alpha: 0.32),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                      child: Text(
                        '${index + 1}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        text,
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          height: 1.36,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          InkWell(
            key: ValueKey('truth_card_remove_$index'),
            onTap: () => _removeTruthOption(index),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 12, 11, 12),
              child: Icon(
                Icons.close_rounded,
                size: 16,
                color: p.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext c) {
    final p = JadeGlassPalette.of(c);
    final accent = ShopSkin.of(c).spec.accent(p.isDark);
    final name = _tools[k]!.$1;
    return JadeGlassPageScaffold(
      title: name,
      body: AbsorbPointer(
        absorbing: busy,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
          children: [
            if (k == 'wheel')
              _buildWheelEditor(c)
            else if (k == 'truth')
              _buildTruthEditor(c)
            else
              _Panel(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (k == 'dice') ...[
                        const _Game({
                          'kind': 'dice',
                          'result': 6,
                          'preview': true,
                        }),
                        const SizedBox(height: 8),
                        Text(
                          '试试今天的手气',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '掷出一颗六面骰，点数由服务器随机生成，全群看到相同结果。',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 13,
                            height: 1.5,
                          ),
                        ),
                      ],
                      if (k == 'poll' || k == 'chain' || k == 'notice')
                        _Field(
                          title,
                          k == 'notice'
                              ? '公告标题'
                              : k == 'poll'
                              ? '投票主题'
                              : '接龙主题',
                          icon: _tools[k]!.$2,
                        ),
                      if (k == 'notice') ...[
                        _Field(body, '公告内容', lines: 5),
                        if (photo != null) ...[
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: _Picture(photo!),
                          ),
                          const SizedBox(height: 8),
                        ],
                        _SecondaryButton(
                          photo == null ? '从群相册选择配图' : '移除配图',
                          icon: Icons.image_outlined,
                          danger: photo != null,
                          onPressed: photo == null
                              ? pickPhoto
                              : () => setState(() => photo = null),
                        ),
                      ],
                      if (k == 'poll') ...[
                        _Field(body, '每行一个选项，2 至 12 项', lines: 4),
                        const SizedBox(height: 6),
                        _toggleRow(
                          title: '允许多选',
                          value: multi,
                          onChanged: (v) => setState(() => multi = v),
                        ),
                        _toggleRow(
                          title: '匿名投票',
                          subtitle: anonymous ? '其他成员只能看到票数' : '群成员可查看每项的投票人',
                          value: anonymous,
                          onChanged: (v) => setState(() => anonymous = v),
                        ),
                      ],
                      if (k == 'poll' || k == 'chain') ...[
                        const _Heading('截止时间'),
                        Wrap(
                          spacing: 7,
                          runSpacing: 6,
                          children: [
                            for (final entry in const {
                              10: '10 分钟',
                              60: '1 小时',
                              1440: '1 天',
                              4320: '3 天',
                              10080: '7 天',
                            }.entries)
                              ChoiceChip(
                                label: Text(entry.value),
                                selected: minutes == entry.key,
                                selectedColor: accent.withValues(
                                  alpha: p.isDark ? 0.28 : 0.15,
                                ),
                                labelStyle: TextStyle(
                                  color: minutes == entry.key
                                      ? accent
                                      : p.textPrimary,
                                  fontWeight: minutes == entry.key
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  fontSize: 12.5,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                onSelected: (_) =>
                                    setState(() => minutes = entry.key),
                              ),
                          ],
                        ),
                      ],
                      if (k == 'draw') ...[
                        _Field(
                          title,
                          '谜底（猜中或结束后公开）',
                          hide: true,
                          icon: Icons.key_rounded,
                        ),
                        Text(
                          '在下方画出题目，提交后群友有 5 分钟猜答案。',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _Board(strokes, color: color),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: p.softChipBg,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: p.softChipBorder),
                          ),
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 2,
                            children: [
                              for (final (i, ink) in _inks.indexed)
                                IconButton(
                                  tooltip: '画笔 ${i + 1}',
                                  constraints: const BoxConstraints(
                                    minWidth: 34,
                                    minHeight: 34,
                                  ),
                                  padding: EdgeInsets.zero,
                                  onPressed: () => setState(() => color = i),
                                  icon: Container(
                                    width: 22,
                                    height: 22,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: ink,
                                      border: Border.all(
                                        color: color == i
                                            ? Colors.white
                                            : Colors.transparent,
                                        width: 2.2,
                                      ),
                                      boxShadow: color == i
                                          ? [
                                              BoxShadow(
                                                color: ink.withValues(
                                                  alpha: 0.55,
                                                ),
                                                blurRadius: 6,
                                                spreadRadius: 1,
                                              ),
                                            ]
                                          : null,
                                    ),
                                  ),
                                ),
                              IconButton(
                                tooltip: '撤销',
                                onPressed: () => setState(() {
                                  if (strokes.isNotEmpty) strokes.removeLast();
                                }),
                                icon: Icon(
                                  Icons.undo_rounded,
                                  color: p.textPrimary,
                                  size: 20,
                                ),
                              ),
                              IconButton(
                                tooltip: '清空',
                                onPressed: () => setState(strokes.clear),
                                icon: Icon(
                                  Icons.delete_outline_rounded,
                                  color: p.dangerFg,
                                  size: 20,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 10),
            _PrimaryButton(
              busy
                  ? '正在发布…'
                  : switch (k) {
                      'dice' => '掷骰子',
                      'wheel' => '开始转动转盘',
                      'truth' => '抽一张$mode',
                      _ => '发布到群互动',
                    },
              icon: _tools[k]!.$2,
              onPressed: busy ? null : submit,
            ),
            const SizedBox(height: 10),
            Text(
              '发布后全群可见。普通聊天模式在线时，会同步发送一条群消息。',
              textAlign: TextAlign.center,
              style: TextStyle(color: p.textSecondary, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

class _SaveTemplateDialog extends StatefulWidget {
  const _SaveTemplateDialog({
    required this.kindLabel,
    required this.itemCount,
    this.existingName,
  });

  final String kindLabel;
  final int itemCount;
  final String? existingName;

  @override
  State<_SaveTemplateDialog> createState() => _SaveTemplateDialogState();
}

class _SaveTemplateDialogState extends State<_SaveTemplateDialog> {
  late final TextEditingController _ctrl = TextEditingController(
    text: widget.existingName ?? '',
  );

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = JadeGlassPalette.of(context);
    final accent = ShopSkin.of(context).spec.accent(p.isDark);
    final canOverwrite =
        widget.existingName != null && widget.existingName!.trim().isNotEmpty;

    return AlertDialog(
      backgroundColor: p.glassCardBg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Icon(Icons.bookmark_add_rounded, color: accent, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '保存为${widget.kindLabel}模板',
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const ValueKey('tpl_name_input'),
            controller: _ctrl,
            autofocus: true,
            maxLength: 24,
            textInputAction: TextInputAction.done,
            style: TextStyle(color: p.textPrimary, fontSize: 15),
            decoration: InputDecoration(
              hintText: '给模板起个名字，如「周末聚餐」',
              hintStyle: TextStyle(color: p.textSecondary, fontSize: 13.5),
              counterStyle: TextStyle(color: p.textSecondary, fontSize: 11),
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
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: accent, width: 1.5),
              ),
            ),
            onSubmitted: (v) => Navigator.pop(
              context,
              (name: v.trim(), overwrite: false),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '将保存当前 ${widget.itemCount} 个选项到服务器，本群成员下次可直接复用。',
            style: TextStyle(
              color: p.textSecondary,
              fontSize: 12,
              height: 1.4,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('取消', style: TextStyle(color: p.textSecondary)),
        ),
        if (canOverwrite)
          TextButton(
            key: const ValueKey('tpl_overwrite_btn'),
            onPressed: () => Navigator.pop(
              context,
              (name: _ctrl.text.trim(), overwrite: true),
            ),
            child: Text(
              '更新原模板',
              style: TextStyle(color: accent, fontWeight: FontWeight.w700),
            ),
          ),
        FilledButton(
          key: const ValueKey('tpl_save_confirm_btn'),
          style: FilledButton.styleFrom(
            backgroundColor: accent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          onPressed: () => Navigator.pop(
            context,
            (name: _ctrl.text.trim(), overwrite: false),
          ),
          child: Text(canOverwrite ? '另存新模板' : '保存模板'),
        ),
      ],
    );
  }
}

class _WheelEditOptionDialog extends StatefulWidget {
  const _WheelEditOptionDialog({
    required this.initialValue,
    required this.dotColor,
  });

  final String initialValue;
  final Color dotColor;

  @override
  State<_WheelEditOptionDialog> createState() => _WheelEditOptionDialogState();
}

class _WheelEditOptionDialogState extends State<_WheelEditOptionDialog> {
  late final TextEditingController _ctrl = TextEditingController(
    text: widget.initialValue,
  );

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = JadeGlassPalette.of(context);
    final accent = ShopSkin.of(context).spec.accent(p.isDark);
    return AlertDialog(
      backgroundColor: p.glassCardBg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.dotColor,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '编辑选项',
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 16.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
      content: TextField(
        key: const ValueKey('wheel_edit_dialog_input'),
        controller: _ctrl,
        autofocus: true,
        textInputAction: TextInputAction.done,
        style: TextStyle(color: p.textPrimary, fontSize: 15),
        decoration: InputDecoration(
          hintText: '输入新的选项内容',
          hintStyle: TextStyle(color: p.textSecondary),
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
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: accent, width: 1.5),
          ),
        ),
        onSubmitted: (v) => Navigator.pop(context, v.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('取消', style: TextStyle(color: p.textSecondary)),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: accent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          onPressed: () => Navigator.pop(context, _ctrl.text.trim()),
          child: const Text('保存'),
        ),
      ],
    );
  }
}

class _TruthEditOptionDialog extends StatefulWidget {
  const _TruthEditOptionDialog({
    required this.initialValue,
    required this.badgeColor,
    required this.number,
    required this.mode,
  });

  final String initialValue;
  final Color badgeColor;
  final int number;
  final String mode;

  @override
  State<_TruthEditOptionDialog> createState() => _TruthEditOptionDialogState();
}

class _TruthEditOptionDialogState extends State<_TruthEditOptionDialog> {
  late final TextEditingController _ctrl = TextEditingController(
    text: widget.initialValue,
  );

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = JadeGlassPalette.of(context);
    final accent = widget.badgeColor;
    return AlertDialog(
      backgroundColor: p.glassCardBg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: accent,
              borderRadius: BorderRadius.circular(7),
            ),
            child: Text(
              '${widget.number}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '编辑${widget.mode}题目',
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
      content: TextField(
        key: const ValueKey('truth_edit_dialog_input'),
        controller: _ctrl,
        autofocus: true,
        minLines: 2,
        maxLines: 4,
        textInputAction: TextInputAction.done,
        style: TextStyle(color: p.textPrimary, fontSize: 14.5, height: 1.4),
        decoration: InputDecoration(
          hintText: '输入新的题目内容',
          hintStyle: TextStyle(color: p.textSecondary),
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
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: accent, width: 1.5),
          ),
        ),
        onSubmitted: (v) => Navigator.pop(context, v.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('取消', style: TextStyle(color: p.textSecondary)),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: accent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          onPressed: () => Navigator.pop(context, _ctrl.text.trim()),
          child: const Text('保存'),
        ),
      ],
    );
  }
}

class _Picture extends StatelessWidget {
  const _Picture(this.m);
  final Data m;
  @override
  Widget build(BuildContext c) {
    final url = AppMediaUrl.resolveMessageImage(
      content: m['body'],
      senderId: m['sender'],
      currentUserId: _me,
      isMine: m['sender'] == _me,
      buildServerUrl: GlobalUtil().getImageURL,
    );
    return Image(
      image: ResizeImage.resizeIfNeeded(640, null, AppImageCache.provider(url)),
      height: 156,
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) => const Text('图片暂不可用'),
    );
  }
}

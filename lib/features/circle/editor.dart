part of 'circle.dart';

const _prompts = {
  '幸运转盘': ['火锅', '烤肉', '披萨', '寿司', '面馆', '家常菜'],
  '真心话': ['最近一次笑到停不下来是因为什么？', '小时候最想成为什么人？', '哪件小事会让你特别开心？', '如果能立刻飞去任何地方，你想去哪？'],
  '大冒险': ['用三个表情符号在群里讲一个故事', '模仿一种动物的叫声发语音到群里', '给群友送一句押韵的彩虹屁祝福', '用播音腔朗读上一条群消息'],
};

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
  final TextEditingController _truthInput = TextEditingController();
  final FocusNode _truthFocus = FocusNode();
  late Map<String, List<String>> _truthDecks;
  int _truthPreviewIdx = 0;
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
    _truthDecks = {
      '真心话': List<String>.from(_truthPacks['真心话']!.first.$3),
      '大冒险': List<String>.from(_truthPacks['大冒险']!.first.$3),
    };
    final seedTruth = widget.seed?['options'];
    if (k == 'truth' && seedTruth is List && seedTruth.isNotEmpty) {
      final seen = <String>{};
      final cleaned = [
        for (final raw in seedTruth)
          if (raw.toString().trim().isNotEmpty &&
              seen.add(raw.toString().trim()))
            raw.toString().trim(),
      ].take(12).toList();
      if (cleaned.isNotEmpty && _truthDecks.containsKey(mode)) {
        _truthDecks[mode] = cleaned;
      }
    }
  }

  @override
  void dispose() {
    title.dispose();
    body.dispose();
    _truthInput.dispose();
    _truthFocus.dispose();
    for (final t in options.values) {
      t.dispose();
    }
    super.dispose();
  }

  List<String> get _currentTruthDeck =>
      _truthDecks[mode] ?? _truthDecks['真心话']!;

  int get _activeTruthPackIndex {
    final packs = _truthPacks[mode] ?? const [];
    final current = _currentTruthDeck;
    for (int i = 0; i < packs.length; i++) {
      final tpl = packs[i].$3;
      if (tpl.length == current.length) {
        bool match = true;
        for (int j = 0; j < tpl.length; j++) {
          if (tpl[j] != current[j]) {
            match = false;
            break;
          }
        }
        if (match) return i;
      }
    }
    return -1;
  }

  void _switchTruthMode(String nextMode) {
    if (mode == nextMode) return;
    setState(() {
      mode = nextMode;
      _truthPreviewIdx = 0;
    });
    _truthInput.clear();
  }

  void _applyTruthPack(int index) {
    final packs = _truthPacks[mode];
    if (packs == null || index < 0 || index >= packs.length) return;
    setState(() {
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
    if (k == 'poll' || k == 'wheel') {
      final list = (k == 'poll' ? body : options[mode]!).text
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
      if (k == 'poll') {
        fields['multi'] = multi;
        fields['anonymous'] = anonymous;
      }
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
    final count = deck.length;
    final ready = count >= 2;
    final full = count >= 12;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Stage 0: Dual-mode segmented switch with independent counts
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

        // Stage 1: Real-time 3D card deck preview card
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

        // Stage 2: Horizontal theme question packs strip
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(
            children: [
              for (int i = 0; i < packs.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    key: ValueKey('truth_pack_$i'),
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => _applyTruthPack(i),
                    child: Ink(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        gradient: activePack == i
                            ? LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [modeStart, modeEnd],
                              )
                            : null,
                        color: activePack == i ? null : p.glassCardBg,
                        border: Border.all(
                          color: activePack == i
                              ? Colors.transparent
                              : p.glassCardBorder,
                        ),
                        boxShadow: activePack == i
                            ? [
                                BoxShadow(
                                  color: modeStart.withValues(alpha: 0.28),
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
                            packs[i].$2,
                            size: 14.5,
                            color: activePack == i ? Colors.white : modeStart,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            packs[i].$1,
                            style: TextStyle(
                              color: activePack == i
                                  ? Colors.white
                                  : p.textPrimary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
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

        // Stage 3: Single-line input + numbered full-sentence question cards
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
                          '牌堆还是空的，点上方主题题包或输入新题目',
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
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '点击题目可修改 · 支持 2–12 张牌',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 11.5,
                        ),
                      ),
                    ),
                    if (deck.isNotEmpty)
                      TextButton(
                        key: const ValueKey('truth_clear_all'),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () => setState(() {
                          deck.clear();
                          _truthPreviewIdx = 0;
                        }),
                        child: Text(
                          '清空全部',
                          style: TextStyle(
                            color: p.dangerFg,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      )
                    else
                      TextButton(
                        key: const ValueKey('truth_restore_default'),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () => _applyTruthPack(0),
                        child: Text(
                          '恢复默认',
                          style: TextStyle(
                            color: modeStart,
                            fontSize: 12.5,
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
            if (k == 'truth')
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
                    if (k == 'wheel') ...[
                      _Field(options[mode]!, '自定义$mode', lines: 6),
                      Text(
                        '每行一个选项，2 至 12 项。全部内容群内可见，结果由服务器随机抽取。',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12,
                          height: 1.45,
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          onPressed: () =>
                              options[mode]!.text = _prompts[mode]!.join('\n'),
                          icon: const Icon(Icons.restore_rounded, size: 17),
                          label: const Text('恢复默认内容'),
                        ),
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
                        style: TextStyle(color: p.textSecondary, fontSize: 12),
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
                                              color: ink.withValues(alpha: 0.55),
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
                      'wheel' => '转一下',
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

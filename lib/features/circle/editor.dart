part of 'circle.dart';

const _prompts = {
  '幸运转盘': ['火锅', '烤肉', '披萨', '寿司', '面馆', '家常菜'],
  '真心话': ['最近一次笑到停不下来是因为什么？', '小时候最想成为什么人？', '哪件小事会让你特别开心？', '如果能去任何地方，你想去哪？'],
  '大冒险': ['用三个表情讲一个故事', '模仿一种动物的叫声', '给群友送一句押韵的祝福', '用播音腔朗读上一条消息'],
};

const _wheelTemplates = <(String, IconData, List<String>)>[
  ('今天吃什么', Icons.restaurant_rounded, ['火锅', '烤肉', '披萨', '寿司', '面馆', '家常菜']),
  ('周末去哪玩', Icons.explore_rounded, ['看电影', '密室逃脱', '露营野餐', '剧本杀', '逛展打卡', '电玩城']),
  ('聚会惩罚', Icons.celebration_rounded, ['真心话', '唱首歌', '发小红包', '模仿表情', '讲冷笑话', '夸右桌']),
  ('谁买单', Icons.payments_rounded, ['发起人请', 'AA平摊', '猜拳决定', '下次再请', '点数最小', '群主赞助']),
  ('下班干嘛', Icons.nightlife_rounded, ['去健身', '回家躺平', '开黑两把', '约顿宵夜', '早点睡觉', '散步听歌']),
];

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
  late List<String> _wheelItems;
  double _wheelPreviewTurns = 0;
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
    final seedWheel = widget.seed?['options'];
    if (k == 'wheel' && seedWheel is List && seedWheel.isNotEmpty) {
      final seen = <String>{};
      _wheelItems = [
        for (final raw in seedWheel)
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
  }

  @override
  void dispose() {
    title.dispose();
    body.dispose();
    _wheelInput.dispose();
    _wheelFocus.dispose();
    for (final t in options.values) {
      t.dispose();
    }
    super.dispose();
  }

  int get _activeWheelTemplateIndex {
    for (int i = 0; i < _wheelTemplates.length; i++) {
      final tpl = _wheelTemplates[i].$3;
      if (tpl.length == _wheelItems.length) {
        bool match = true;
        for (int j = 0; j < tpl.length; j++) {
          if (tpl[j] != _wheelItems[j]) {
            match = false;
            break;
          }
        }
        if (match) return i;
      }
    }
    return -1;
  }

  void _applyWheelTemplate(int index) {
    final tpl = _wheelTemplates[index].$3;
    setState(() {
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
    if (k == 'poll' || k == 'truth') {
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
      if (k == 'truth') fields['mode'] = mode;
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

  Widget _buildWheelEditor(BuildContext c) {
    final p = JadeGlassPalette.of(c);
    final spec = ShopSkin.of(c).spec;
    final accent = spec.accent(p.isDark);
    final accentEnd = p.isDark ? spec.accentEndDark : spec.accentEndLight;
    final activeTpl = _activeWheelTemplateIndex;
    final count = _wheelItems.length;
    final ready = count >= 2;
    final full = count >= 12;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Stage 1: Real-time linked Lucky Wheel preview card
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

        // Stage 2: Horizontal scenario templates strip
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(
            children: [
              for (int i = 0; i < _wheelTemplates.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                _buildWheelTemplatePill(
                  index: i,
                  label: _wheelTemplates[i].$1,
                  icon: _wheelTemplates[i].$2,
                  active: activeTpl == i,
                  p: p,
                  accent: accent,
                  accentEnd: accentEnd,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Stage 3: Single-line input + color-synced capsules card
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
                          '还没有选项，点上方场景模板或输入添加',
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
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '点击胶囊可编辑文字 · 支持 2–12 项',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 11.5,
                        ),
                      ),
                    ),
                    if (_wheelItems.isNotEmpty)
                      TextButton(
                        key: const ValueKey('wheel_clear_all'),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () => setState(_wheelItems.clear),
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
                        key: const ValueKey('wheel_restore_default'),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () => _applyWheelTemplate(0),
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
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildWheelTemplatePill({
    required int index,
    required String label,
    required IconData icon,
    required bool active,
    required JadeGlassPalette p,
    required Color accent,
    required Color accentEnd,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: ValueKey('wheel_tpl_$index'),
        borderRadius: BorderRadius.circular(999),
        onTap: () => _applyWheelTemplate(index),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            gradient: active
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [accent, accentEnd],
                  )
                : null,
            color: active ? null : p.glassCardBg,
            border: Border.all(
              color: active ? Colors.transparent : p.glassCardBorder,
            ),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: accent.withValues(alpha: 0.28),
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
                color: active ? Colors.white : accent,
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
                    if (k == 'truth') ...[
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final t in ['真心话', '大冒险'])
                            ChoiceChip(
                              label: Text(t),
                              selected: mode == t,
                              selectedColor: accent.withValues(
                                alpha: p.isDark ? 0.28 : 0.16,
                              ),
                              labelStyle: TextStyle(
                                color: mode == t ? accent : p.textPrimary,
                                fontWeight: FontWeight.w700,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(999),
                              ),
                              onSelected: (_) => setState(() => mode = t),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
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
                      'wheel' => '开始转动转盘',
                      'truth' => '抽一张',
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

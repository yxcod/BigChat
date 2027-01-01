part of 'circle.dart';

const _prompts = {
  '幸运转盘': ['火锅', '烤肉', '披萨', '寿司', '面馆', '家常菜'],
  '真心话': ['最近一次笑到停不下来是因为什么？', '小时候最想成为什么人？', '哪件小事会让你特别开心？', '如果能去任何地方，你想去哪？'],
  '大冒险': ['用三个表情讲一个故事', '模仿一种动物的叫声', '给群友送一句押韵的祝福', '用播音腔朗读上一条消息'],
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
  }

  @override
  void dispose() {
    title.dispose();
    body.dispose();
    for (final t in options.values) {
      t.dispose();
    }
    super.dispose();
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
    if (k == 'poll' || k == 'truth' || k == 'wheel') {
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
                    ],
                    if (k == 'truth' || k == 'wheel') ...[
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
            const SizedBox(height: 6),
            _PrimaryButton(
              busy
                  ? '正在发布…'
                  : switch (k) {
                      'dice' => '掷骰子',
                      'wheel' => '转一下',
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

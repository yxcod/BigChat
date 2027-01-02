part of 'flash.dart';

class FlashArchiveBar extends StatelessWidget {
  const FlashArchiveBar(this.id, {super.key});
  final int id;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: flash,
    builder: (c, _) {
      if (!flash.current || flash.rooms[id]?['state'] != 'formal') {
        return const SizedBox.shrink();
      }
      final retry = flash.failed.contains(id);
      return Row(
        children: [
          Expanded(
            child: TextButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => _Room(id, flash.owner, cloud: true),
                ),
              ),
              icon: const Icon(Icons.history_rounded),
              label: Text(
                flash.syncing.contains(id) ? '闪聊记录 · 正在补交' : '查看升级前的闪聊记录',
              ),
            ),
          ),
          if (retry)
            TextButton(
              onPressed: () => flash.migrate(id),
              child: const Text('重试补交'),
            ),
        ],
      );
    },
  );
}

class _PendingUpload {
  const _PendingUpload({
    required this.kind,
    required this.label,
    this.previewBytes,
    this.progress = 0,
  });

  final String kind;
  final String label;
  final Uint8List? previewBytes;
  final double progress;

  _PendingUpload copyWith({double? progress}) => _PendingUpload(
    kind: kind,
    label: label,
    previewBytes: previewBytes,
    progress: progress ?? this.progress,
  );
}

class _Room extends StatefulWidget {
  const _Room(this.id, this.actor, {this.cloud = false});
  final int id;
  final String actor;
  final bool cloud;
  @override
  State<_Room> createState() => _RoomState();
}

class _RoomState extends State<_Room> {
  final input = TextEditingController();
  final focusNode = FocusNode();
  final scroll = ScrollController();
  Timer? timer;
  int get id => widget.id;
  FlashData get room => flash.rooms[id] ?? {};
  bool get host => room['owner'] == _me;
  bool get live =>
      !widget.cloud && room['state'] == 'live' && !flash.ended(room);

  bool busy = false;
  bool searching = false;
  bool loading = false;
  bool more = true;
  bool _composing = false;
  bool _moreOpen = false;
  bool _emojiOpen = false;
  bool _uploadingAudio = false;
  bool _uploadingMedia = false;
  double? _mediaProgress;
  _PendingUpload? _pendingUpload;

  final history = <FlashData>[];
  String query = '', reply = '', error = '', mention = '';
  int tick = 0;

  @override
  void initState() {
    super.initState();
    focusNode.addListener(_handleFocusChange);
    if (widget.cloud) {
      load();
    } else {
      flash.local(id).catchError((Object e) {
        if (mounted) _toast(context, e);
      });
      unawaited(flash.sync());
      timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
        if (++tick % (room['state'] == 'lobby' ? 4 : 30) == 0 &&
            !flash.ended(room)) {
          unawaited(flash.sync());
        }
        setState(() {});
      });
    }
  }

  void _handleFocusChange() {
    if (focusNode.hasFocus && (_moreOpen || _emojiOpen)) {
      setState(() {
        _moreOpen = false;
        _emojiOpen = false;
      });
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    focusNode.removeListener(_handleFocusChange);
    focusNode.dispose();
    input.dispose();
    scroll.dispose();
    if (widget.actor == flash.owner && !widget.cloud && flash.reading == id) {
      flash.reading = null;
      flash.records.remove(id);
    }
    super.dispose();
  }

  void _handleComposerChanged(String text) {
    final next = text.trim().isNotEmpty;
    if (next != _composing) setState(() => _composing = next);
  }

  void _toggleMoreDrawer() {
    HapticFeedback.selectionClick();
    if (_moreOpen) {
      setState(() => _moreOpen = false);
      return;
    }
    focusNode.unfocus();
    setState(() {
      _emojiOpen = false;
      _moreOpen = true;
    });
  }

  void _toggleEmojiDrawer() {
    HapticFeedback.selectionClick();
    if (_emojiOpen) {
      setState(() => _emojiOpen = false);
      focusNode.requestFocus();
      return;
    }
    focusNode.unfocus();
    setState(() {
      _moreOpen = false;
      _emojiOpen = true;
    });
  }

  void _insertEmoji(String emoji) {
    final sel = input.selection;
    final text = input.text;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    final updated = text.replaceRange(start, end, emoji);
    input.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: start + emoji.length),
    );
    _handleComposerChanged(updated);
  }

  void _backspaceEmoji() {
    final text = input.text;
    if (text.isEmpty) return;
    final chars = text.characters.toList();
    chars.removeLast();
    final updated = chars.join();
    input.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: updated.length),
    );
    _handleComposerChanged(updated);
  }

  void _mentionUser(String user) {
    if (!live || user.isEmpty || user == _me) return;
    HapticFeedback.selectionClick();
    final target = '@${_name(room, user)} ';
    mention = user;
    final updated = '${input.text}$target';
    input.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: updated.length),
    );
    _handleComposerChanged(updated);
    focusNode.requestFocus();
  }

  Future<void> load() async {
    if (loading || !more) return;
    setState(() {
      loading = true;
      error = '';
    });
    try {
      final v = await flash.api('history', {
        'id': id,
        'part': 0,
        if (history.isNotEmpty) ...{
          'before': history.last['at'],
          'key': history.last['key'],
        },
      });
      final rows = (v['rows'] as List).cast<FlashData>();
      history.addAll(rows);
      more = rows.length == 30;
    } catch (_) {
      error = '加载失败，点击重试';
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> run(Future<void> Function() task) async {
    if (busy || widget.actor != _me) return;
    setState(() => busy = true);
    try {
      await task();
    } catch (e) {
      if (mounted) _toast(context, e);
      unawaited(flash.sync());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> act(String op, [FlashData data = const {}]) => run(() async {
    await flash.action(op, {'id': id, ...data});
  });

  Future<void> confirmAction(
    String op,
    String title,
    String body,
    String ok, {
    FlashData data = const {},
    bool danger = false,
  }) async {
    if (await _confirm(context, title, body, ok, danger: danger) && mounted) {
      await act(op, data);
    }
  }

  Future<void> openSettings() async {
    focusNode.unfocus();
    if (_moreOpen || _emojiOpen) {
      setState(() {
        _moreOpen = false;
        _emojiOpen = false;
      });
    }
    final action = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => _FlashSettingsPage(
          id: id,
          actor: widget.actor,
          cloud: widget.cloud,
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'search') {
      setState(() => searching = true);
    }
  }

  Future<void> upgrade(String op) => confirmAction(
    op,
    switch (op) {
      'ask' => '发起升级邀请？',
      'accept' => '加入正式群聊？',
      _ => '确认转为正式群聊？',
    },
    switch (op) {
      'ask' =>
        '群成员可自行决定是否留下。至少一位其他成员同意后，你还需要确认完成升级。完成后，成员手机上保存的原聊天记录与附件将补交服务器。',
      'accept' => '升级后将取消自动解散，手机上保存的原聊天记录和附件会补交服务器。即使不留下，其他成员持有的记录也可能包含你的消息。',
      _ => '已同意的成员将进入正式群，未确认的成员可在原期限前选择加入。原聊天记录和附件将自动补交服务器。转换后不可撤销。',
    },
    op == 'ask'
        ? '发出邀请'
        : op == 'accept'
        ? '同意留下'
        : '确认升级',
  );

  Future<void> showFlashRules() async {
    final p = JadeGlassPalette.of(context);
    final accent = ShopSkin.of(context).spec.accent(p.isDark);
    await showAppDialog<void>(
      context: context,
      builder: (c) => AppDialog(
        title: Row(
          children: [
            Icon(Icons.bolt_rounded, color: accent, size: 22),
            const SizedBox(width: 6),
            const Text('24 小时闪聊说明'),
          ],
        ),
        content: Text(
          _notice,
          style: TextStyle(color: p.textSecondary, fontSize: 13.5, height: 1.6),
        ),
        actions: [
          AppModalAction(
            onPressed: () => Navigator.pop(c),
            child: const Text('我知道了'),
          ),
        ],
      ),
    );
  }

  Future<void> sendText([String? raw]) async {
    if (widget.actor != _me || !live) return;
    final trimmed = (raw ?? input.text).trim();
    if (trimmed.isEmpty) return;
    final quoteText = reply;
    final targetMention = mention;
    final body = '${quoteText.isEmpty ? '' : '「$quoteText」\n'}$trimmed';
    // Clear editor immediately so sending feels crisp with zero top bar lag.
    input.clear();
    mention = '';
    setState(() {
      reply = '';
      _composing = false;
    });
    try {
      await flash.send(id, {
        'kind': 'text',
        'body': body,
        if (targetMention.isNotEmpty &&
            trimmed.contains('@${_name(room, targetMention)}'))
          'mention': targetMention,
      });
    } catch (e) {
      if (mounted) {
        if (input.text.isEmpty) {
          input.text = trimmed;
          _handleComposerChanged(trimmed);
        }
        _toast(context, e);
      }
      unawaited(flash.sync());
    }
  }

  Future<void> _showMediaPicker(ImageSource source) async {
    if (!live || _uploadingMedia) return;
    if (_moreOpen || _emojiOpen) {
      setState(() {
        _moreOpen = false;
        _emojiOpen = false;
      });
    }
    final choice = await showAppMenu<String>(
      context: context,
      title: source == ImageSource.camera ? '拍摄' : '选择媒体',
      items: (c) => [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            Icons.photo_outlined,
            color: JadeGlassPalette.of(c).accentIcon,
          ),
          title: Text(source == ImageSource.camera ? '拍摄照片' : '选择图片'),
          onTap: () => Navigator.pop(c, 'image'),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            Icons.videocam_outlined,
            color: JadeGlassPalette.of(c).accentIcon,
          ),
          title: Text(source == ImageSource.camera ? '录制视频' : '选择视频'),
          onTap: () => Navigator.pop(c, 'video'),
        ),
      ],
    );
    if (choice == null || !mounted) return;
    await attach(choice, source: source);
  }

  Future<void> attach(
    String kind, {
    ImageSource source = ImageSource.gallery,
  }) async {
    if (!live || _uploadingMedia || widget.actor != _me) return;
    final picker = ImagePicker();
    String? path;
    String? name;
    if (kind == 'file') {
      final r = await FilePicker.pickFiles();
      path = r?.files.single.path;
      name = r?.files.single.name;
    } else if (kind == 'image') {
      final r = await picker.pickImage(
        source: source,
        maxWidth: 2200,
        imageQuality: 88,
      );
      path = r?.path;
      name = r?.name;
    } else if (kind == 'video') {
      final r = await picker.pickVideo(source: source);
      path = r?.path;
      name = r?.name;
    }
    if (path == null || !mounted) return;
    await _uploadMedia(kind, File(path), name ?? '附件');
  }

  Future<void> _uploadMedia(
    String kind,
    File file,
    String name, {
    int? durationMs,
  }) async {
    if (!live || widget.actor != _me) return;
    try {
      final len = await file.length();
      if (len > _maxSize) {
        if (mounted) _toast(context, '闪聊附件上限为 9 MB');
        return;
      }
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      final isAudio = kind == 'audio';
      setState(() {
        if (isAudio) {
          _uploadingAudio = true;
        } else {
          _uploadingMedia = true;
          _mediaProgress = 0.05;
          _pendingUpload = _PendingUpload(
            kind: kind,
            label: name,
            previewBytes: kind == 'image' ? bytes : null,
            progress: 0.05,
          );
        }
      });
      await flash.send(
        id,
        {
          'kind': kind,
          'body': name,
          if (durationMs != null && durationMs > 0) 'durationMs': durationMs,
        },
        bytes: bytes,
        progress: (p) {
          if (!mounted) return;
          if (!isAudio) {
            setState(() {
              _mediaProgress = p;
              _pendingUpload = _pendingUpload?.copyWith(progress: p);
            });
          }
        },
      );
    } catch (e) {
      if (mounted) _toast(context, e);
      unawaited(flash.sync());
    } finally {
      if (mounted) {
        setState(() {
          _uploadingAudio = false;
          _uploadingMedia = false;
          _mediaProgress = null;
          _pendingUpload = null;
        });
      }
    }
  }

  Future<void> _handleVoiceRecorded(VoiceRecordingResult recording) async {
    final f = File(recording.path);
    try {
      await _uploadMedia(
        'audio',
        f,
        '语音.m4a',
        durationMs: recording.durationMs,
      );
    } finally {
      if (await f.exists()) await f.delete();
    }
  }

  Future<void> _pickMentionMember() async {
    if (!live) return;
    final members = (room['members'] as Map? ?? const {});
    final peers = members.keys.cast<String>().where((u) => u != _me).toList();
    if (peers.isEmpty) {
      _toast(context, '暂无可提醒的成员');
      return;
    }
    final u = await showAppMenu<String>(
      context: context,
      title: '提醒成员',
      items: (c) => [
        for (final peer in peers)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: UserAvatar(imageUrl: _avatarUrl(room, peer), radius: 18),
            title: Text(_name(room, peer)),
            subtitle: Text(peer, style: const TextStyle(fontSize: 12)),
            onTap: () => Navigator.pop(c, peer),
          ),
      ],
    );
    if (u != null && mounted) _mentionUser(u);
  }

  Future<void> messageMenu(FlashData msg) async {
    final mine = msg['sender'] == _me;
    final op = await showAppMenu<String>(
      context: context,
      title: '消息操作',
      items: (c) => [
        if (live)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final f in ['👍', '❤️', '😂', '🎉', '😮', '🙏'])
                  InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => Navigator.pop(c, '/$f'),
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Text(f, style: const TextStyle(fontSize: 24)),
                    ),
                  ),
              ],
            ),
          ),
        if (msg['kind'] == 'text')
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              Icons.copy_rounded,
              color: JadeGlassPalette.of(c).accentIcon,
            ),
            title: const Text('复制文字'),
            onTap: () => Navigator.pop(c, 'copy'),
          ),
        if (live)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              Icons.reply_rounded,
              color: JadeGlassPalette.of(c).accentIcon,
            ),
            title: const Text('引用回复'),
            onTap: () => Navigator.pop(c, 'reply'),
          ),
        if (live && mine && flash.now - (msg['at'] as int? ?? 0) <= 120000)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              Icons.undo_rounded,
              color: JadeGlassPalette.of(c).dangerFg,
            ),
            title: const Text('撤回（仅在线设备）'),
            onTap: () => Navigator.pop(c, 'recall'),
          ),
      ],
    );
    if (!mounted || op == null) return;
    if (op == 'copy') {
      await Clipboard.setData(ClipboardData(text: msg['body'].toString()));
      if (mounted) _toast(context, '已复制');
      return;
    }
    if (!live) return;
    if (op == 'reply') {
      setState(() => reply = _preview(msg).characters.take(70).toString());
      focusNode.requestFocus();
      return;
    }
    try {
      await flash.send(id, {
        'kind': op == 'recall' ? 'recall' : 'reaction',
        'ref': msg['key'],
        if (op == 'recall') ...{
          'proof': msg['proof']['raw'],
          'proofMac': msg['proof']['mac'],
        } else
          'body': op.substring(1),
      });
    } catch (e) {
      if (mounted) _toast(context, e);
    }
  }

  Widget lobby(BuildContext c) {
    final members = room['members'] as Map;
    final p = JadeGlassPalette.of(c);
    final spec = ShopSkin.of(c).spec;
    final accent = spec.accent(p.isDark);
    final accentEnd = p.isDark ? spec.accentEndDark : spec.accentEndLight;
    final pin = (room['pin']?.toString() ?? '----').padRight(4, '·');
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 32),
      children: [
        _panel(
          c,
          Column(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: p.isDark ? 0.22 : 0.12),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: accent.withValues(alpha: 0.30)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.bolt_rounded, size: 14, color: accent),
                    const SizedBox(width: 3),
                    Text(
                      '等待朋友加入 · ${_remaining(room['expires'])}',
                      style: TextStyle(
                        color: accent,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  for (int i = 0; i < 4; i++)
                    Expanded(
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        height: 60,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          color: p.isDark
                              ? Colors.white.withValues(alpha: 0.08)
                              : Colors.white.withValues(alpha: 0.90),
                          border: Border.all(
                            color: accent.withValues(alpha: 0.38),
                            width: 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: accent.withValues(alpha: 0.14),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          pin[i],
                          style: TextStyle(
                            color: accent,
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 22),
              Wrap(
                spacing: 14,
                runSpacing: 14,
                alignment: WrapAlignment.center,
                children: [
                  for (final u in members.keys.cast<String>())
                    TweenAnimationBuilder<double>(
                      key: ValueKey(u),
                      tween: Tween(begin: .65, end: 1),
                      duration: const Duration(milliseconds: 320),
                      curve: Curves.easeOutBack,
                      builder: (_, v, child) =>
                          Transform.scale(scale: v, child: child),
                      child: SizedBox(
                        width: 66,
                        child: Column(
                          children: [
                            Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(2),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: room['owner'] == u
                                          ? accent
                                          : p.glassCardBorder,
                                      width: 1.6,
                                    ),
                                  ),
                                  child: UserAvatar(
                                    imageUrl: _avatarUrl(room, u),
                                    radius: 22,
                                  ),
                                ),
                                if (room['owner'] == u)
                                  Positioned(
                                    bottom: -4,
                                    left: 0,
                                    right: 0,
                                    child: Center(
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 5,
                                          vertical: 1,
                                        ),
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            colors: [accent, accentEnd],
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                        ),
                                        child: const Text(
                                          '群主',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 9,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 7),
                            Text(
                              _name(room, u),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
          highlight: true,
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
        ),
        const SizedBox(height: 14),
        Text(
          host
              ? '请核对参与者（可在右上角设置移除陌生人），创建成功后开启 24 小时闪聊。'
              : '已加入等待大厅，等待群主点击开始闪聊。',
          textAlign: TextAlign.center,
          style: TextStyle(color: p.textSecondary, fontSize: 12.5, height: 1.5),
        ),
        if (host) ...[
          const SizedBox(height: 16),
          SizedBox(
            height: 48,
            child: FilledButton(
              onPressed: members.length < 2 || busy ? null : () => act('start'),
              style: FilledButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: Text(
                '创建闪聊群（${members.length} 人）',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _qr(c, id),
                  icon: const Icon(Icons.qr_code_rounded, size: 18),
                  label: const Text('让朋友扫码加入'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: accent,
                    side: BorderSide(color: accent.withValues(alpha: 0.35)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                  ),
                ),
              ),
              if (members.length == 1) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: busy ? null : () => _scan(c),
                    icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                    label: const Text('扫码加入'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: p.textPrimary,
                      side: BorderSide(color: p.glassCardBorder),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (members.length == 1) ...[
            const SizedBox(height: 8),
            Text(
              '同码看不到对方？可能存在定位偏差，可一人展示二维码另一人扫码。',
              textAlign: TextAlign.center,
              style: TextStyle(color: p.textSecondary, fontSize: 11.5),
            ),
          ],
        ],
      ],
    );
  }

  Widget _buildFloatingStatusPill(BuildContext c) {
    final p = JadeGlassPalette.of(c);
    final spec = ShopSkin.of(c).spec;
    final accent = spec.accent(p.isDark);
    final pending = room['state'] == 'pending' && !flash.ended(room);
    final canAccept =
        pending ||
        (live &&
            room['asking'] == true &&
            !host &&
            room['members']?[_me]?['yes'] != true);
    final isFormal = room['state'] == 'formal' && !widget.cloud;
    final left = (room['expires'] as int? ?? 0) - flash.now;
    final urgent = live && left <= 600000;
    final banner = live
        ? (urgent
              ? '即将解散'
              : left <= 3600000
              ? '不足一小时'
              : '闪聊')
        : '';
    final fg = urgent ? p.dangerFg : accent;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 6,
        children: [
          Material(
            key: const ValueKey('flash_countdown_pill'),
            color: p.glassCardBg.withValues(alpha: p.isDark ? 0.78 : 0.80),
            shape: StadiumBorder(
              side: BorderSide(
                color: fg.withValues(alpha: p.isDark ? 0.42 : 0.28),
                width: 0.9,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: showFlashRules,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(11, 5, 8, 5),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6.5,
                      height: 6.5,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: live ? fg : p.textSecondary,
                        boxShadow: live
                            ? [
                                BoxShadow(
                                  color: fg.withValues(alpha: 0.55),
                                  blurRadius: 6,
                                ),
                              ]
                            : null,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      live
                          ? '⚡ $banner · ${_remaining(room['expires'])}'
                          : flash.label(room),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: live ? fg : p.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      width: 17,
                      height: 17,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: fg.withValues(alpha: p.isDark ? 0.22 : 0.12),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.question_mark_rounded,
                        size: 11,
                        color: fg,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (canAccept)
            _compactPillAction(
              c,
              label: '同意加入正式群',
              color: const Color(0xFF059669),
              onTap: busy ? null : () => upgrade('accept'),
            ),
          if (live && host && (room['asking'] == true || urgent))
            _compactPillAction(
              c,
              label: room['asking'] == true ? '完成升级' : '转正式群',
              color: accent,
              onTap: busy
                  ? null
                  : () => upgrade(room['asking'] == true ? 'promote' : 'ask'),
            ),
          if (isFormal)
            _compactPillAction(
              c,
              label: '进入正式群 ›',
              color: accent,
              onTap: () => Navigator.pushReplacementNamed(
                c,
                '/groupChatDialog',
                arguments: {'groupId': id, 'groupName': room['name']},
              ),
            ),
        ],
      ),
    );
  }

  Widget _compactPillAction(
    BuildContext c, {
    required String label,
    required Color color,
    required VoidCallback? onTap,
  }) {
    final p = JadeGlassPalette.of(c);
    return Material(
      color: color.withValues(alpha: p.isDark ? 0.24 : 0.14),
      shape: StadiumBorder(side: BorderSide(color: color.withValues(alpha: 0.36))),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Text(
            label,
            style: TextStyle(
              color: p.isDark ? Colors.white : color,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSearchBar(BuildContext c) {
    final p = JadeGlassPalette.of(c);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: p.glassCardBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: p.glassCardBorder),
        ),
        child: Row(
          children: [
            Icon(Icons.search_rounded, size: 18, color: p.textSecondary),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                autofocus: true,
                onChanged: (v) => setState(() => query = v),
                style: TextStyle(color: p.textPrimary, fontSize: 13.5),
                decoration: InputDecoration(
                  hintText: '搜索已加载的闪聊记录',
                  hintStyle: TextStyle(color: p.textSecondary, fontSize: 13.5),
                  border: InputBorder.none,
                  isDense: true,
                ),
              ),
            ),
            IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 28, height: 28),
              icon: Icon(Icons.close_rounded, size: 18, color: p.textSecondary),
              onPressed: () => setState(() {
                searching = false;
                query = '';
              }),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTextBubble(
    BuildContext c,
    FlashData msg,
    bool mine,
    int bubbleSuite,
  ) {
    final p = JadeGlassPalette.of(c);
    final skin = ShopSkin.of(c);
    final spec = skin.spec;
    final dark = p.isDark;
    final maxW = MediaQuery.sizeOf(c).width * 0.64;
    final raw = msg['body']?.toString() ?? '';

    String? quote;
    String body = raw;
    if (raw.startsWith('「')) {
      final idx = raw.indexOf('」\n');
      if (idx > 1) {
        quote = raw.substring(1, idx);
        body = raw.substring(idx + 2);
      }
    }

    Widget content(Color ink, Color quoteInk, Color quoteBg) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (quote != null) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            margin: const EdgeInsets.only(bottom: 6),
            decoration: BoxDecoration(
              color: quoteBg,
              borderRadius: BorderRadius.circular(9),
              border: Border(
                left: BorderSide(color: ink.withValues(alpha: 0.45), width: 2.5),
              ),
            ),
            child: Text(
              quote,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: quoteInk, fontSize: 12, height: 1.3),
            ),
          ),
        ],
        Text(body, style: TextStyle(color: ink, fontSize: 15.5, height: 1.38)),
      ],
    );

    if (bubbleSuite != 0) {
      final ink = StyledBubble.ink(bubbleSuite);
      return StyledBubble(
        style: bubbleSuite,
        mine: mine,
        maxWidth: maxW,
        child: content(
          ink,
          ink.withValues(alpha: 0.72),
          ink.withValues(alpha: 0.08),
        ),
      );
    }

    final borderRadius = BorderRadius.only(
      topLeft: const Radius.circular(18),
      topRight: const Radius.circular(18),
      bottomLeft: Radius.circular(mine ? 18 : 5),
      bottomRight: Radius.circular(mine ? 5 : 18),
    );
    final hasSkin = skin.suite > 0;
    final Gradient? grad = mine
        ? LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: hasSkin
                ? spec.buttonGradient(dark)
                : const [Color(0xFF07C160), Color(0xFF10B981)],
          )
        : null;
    final ink = mine
        ? (hasSkin && dark ? spec.deep : Colors.white)
        : p.textPrimary;
    return Container(
      constraints: BoxConstraints(maxWidth: maxW),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: grad == null ? p.glassCardBg : null,
        gradient: grad,
        borderRadius: borderRadius,
        border: Border.all(
          color: mine
              ? Colors.white.withValues(alpha: 0.24)
              : p.glassCardBorder,
        ),
        boxShadow: [
          BoxShadow(
            color: mine
                ? (hasSkin
                      ? spec.accent(dark).withValues(alpha: 0.24)
                      : const Color(0x2807C160))
                : p.glassShadow,
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: content(
        ink,
        ink.withValues(alpha: 0.78),
        mine ? Colors.black.withValues(alpha: 0.12) : p.softChipBg,
      ),
    );
  }

  Widget _buildReactionBadges(
    BuildContext c,
    Map<String, String> map,
    bool mine,
  ) {
    final p = JadeGlassPalette.of(c);
    final counts = <String, int>{};
    for (final e in map.values) {
      counts[e] = (counts[e] ?? 0) + 1;
    }
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Wrap(
        spacing: 4,
        runSpacing: 4,
        alignment: mine ? WrapAlignment.end : WrapAlignment.start,
        children: [
          for (final entry in counts.entries)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: p.glassCardBg.withValues(alpha: 0.88),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: p.softChipBorder, width: 0.8),
              ),
              child: Text(
                entry.value > 1 ? '${entry.key} ${entry.value}' : entry.key,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: p.textPrimary,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPendingUploadRow(BuildContext c, _PendingUpload pending) {
    final p = JadeGlassPalette.of(c);
    final accent = ShopSkin.of(c).spec.accent(p.isDark);
    final pct = (pending.progress.clamp(0.0, 1.0) * 100).round();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Flexible(
            child: ClipRRect(
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(18),
                topRight: Radius.circular(18),
                bottomLeft: Radius.circular(18),
                bottomRight: Radius.circular(5),
              ),
              child: pending.previewBytes != null
                  ? SizedBox(
                      width: 170,
                      height: 132,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.memory(
                            pending.previewBytes!,
                            fit: BoxFit.cover,
                            cacheWidth: 420,
                          ),
                          ColoredBox(
                            color: Colors.black.withValues(alpha: 0.36),
                          ),
                          Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox.square(
                                  dimension: 28,
                                  child: CircularProgressIndicator(
                                    value: pending.progress > 0
                                        ? pending.progress
                                        : null,
                                    strokeWidth: 2.5,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '发送中 $pct%',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    )
                  : Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: p.glassCardBg,
                        border: Border.all(color: p.glassCardBorder),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(
                              value: pending.progress > 0
                                  ? pending.progress
                                  : null,
                              strokeWidth: 2,
                              color: accent,
                            ),
                          ),
                          const SizedBox(width: 9),
                          Flexible(
                            child: Text(
                              '正在发送 ${pending.label} ($pct%)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
          const SizedBox(width: 8),
          DressedAvatar(
            style: PeerLooks.slot(c, _me, 3, mine: true),
            child: UserAvatar(imageUrl: _avatarUrl(room, _me), radius: 20),
          ),
        ],
      ),
    );
  }

  Widget messages(BuildContext context) {
    final p = JadeGlassPalette.of(context);
    final list = widget.cloud
        ? history.reversed.toList()
        : flash.records[id] ?? <FlashData>[];
    final reactions = <String, Map<String, String>>{}, hidden = <String>{};
    for (final m in list) {
      if (m['kind'] == 'recall') hidden.add(m['ref']);
      if (m['kind'] == 'reaction') {
        final map = reactions.putIfAbsent(m['ref'], () => {});
        if (map[m['sender']] == m['body']) {
          map.remove(m['sender']);
        } else {
          map[m['sender']] = m['body'];
        }
      }
    }
    final items = list.reversed
        .where(
          (m) =>
              !['recall', 'reaction'].contains(m['kind']) &&
              (query.isEmpty ||
                  (!hidden.contains(m['key']) &&
                      _preview(m).toLowerCase().contains(query.toLowerCase()))),
        )
        .toList();
    final hasPending = _pendingUpload != null;
    final totalCount = items.length + 1 + (hasPending ? 1 : 0);

    return TopAlignedReversedList(
      controller: scroll,
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
      itemCount: totalCount,
      itemBuilder: (c, rawIndex) {
        if (hasPending && rawIndex == 0) {
          return _buildPendingUploadRow(c, _pendingUpload!);
        }
        final i = hasPending ? rawIndex - 1 : rawIndex;
        if (i == items.length) {
          if (widget.cloud && more) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Center(
                child: TextButton(
                  onPressed: loading ? null : load,
                  child: Text(
                    loading
                        ? '加载中…'
                        : error.isEmpty
                        ? '加载更早记录'
                        : error,
                  ),
                ),
              ),
            );
          }
          final footer = items.isEmpty && query.isNotEmpty
              ? '已加载的记录中没有匹配消息，请更换关键词'
              : widget.cloud
              ? '升级前 · 已补交的历史记录'
              : flash.ended(room)
              ? '记录仅保存在这台设备上 · 右划删除会话后无法恢复'
              : '⚡ 闪聊消息仅在线转发并加密存于本机';
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: p.glassCardBg.withValues(alpha: p.isDark ? 0.56 : 0.65),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: p.glassCardBorder.withValues(alpha: 0.7),
                  ),
                ),
                child: Text(
                  footer,
                  style: TextStyle(color: p.textSecondary, fontSize: 11),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          );
        }

        final m = items[i];
        final prev = i + 1 < items.length ? items[i + 1] : null;
        final at = (m['at'] as num?)?.toInt() ?? 0;
        final prevAt = (prev?['at'] as num?)?.toInt();
        final showTime = at > 0 && _shouldShowFlashTime(at, prevAt);
        final key = m['key']?.toString() ?? '$i';

        if (hidden.contains(key)) {
          return Column(
            children: [
              if (showTime) ChatTimeSeparator(label: _flashTimeLabel(at)),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: p.softChipBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '消息已撤回',
                      style: TextStyle(color: p.textSecondary, fontSize: 11.5),
                    ),
                  ),
                ),
              ),
            ],
          );
        }

        final sender = m['sender']?.toString() ?? '';
        final mine = sender == _me;
        final kind = m['kind']?.toString() ?? 'text';
        final bubbleSuite = PeerLooks.slot(c, sender, 2, mine: mine);
        final avatarSuite = PeerLooks.slot(c, sender, 3, mine: mine);
        final avatarUrl = _avatarUrl(room, sender);
        final msgReactions = reactions[key];

        final Widget bubble = switch (kind) {
          'text' => _buildTextBubble(c, m, mine, bubbleSuite),
          'image' => _FlashImageBubble(
            key: ValueKey('img_$key'),
            msg: m,
            id: id,
            cloud: widget.cloud,
            mine: mine,
          ),
          'video' => _FlashVideoBubble(
            key: ValueKey('vid_$key'),
            msg: m,
            id: id,
            cloud: widget.cloud,
            mine: mine,
          ),
          'audio' => _FlashVoiceBubble(
            key: ValueKey('aud_$key'),
            msg: m,
            id: id,
            cloud: widget.cloud,
            mine: mine,
            bubbleSuite: bubbleSuite,
          ),
          _ => _FlashFileBubble(
            key: ValueKey('fil_$key'),
            msg: m,
            id: id,
            cloud: widget.cloud,
            mine: mine,
          ),
        };

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showTime) ChatTimeSeparator(label: _flashTimeLabel(at)),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                mainAxisAlignment: mine
                    ? MainAxisAlignment.end
                    : MainAxisAlignment.start,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!mine) ...[
                    GestureDetector(
                      key: ValueKey('flash_avatar_$sender'),
                      behavior: HitTestBehavior.opaque,
                      onLongPress: () => _mentionUser(sender),
                      child: Padding(
                        padding: const EdgeInsets.only(right: 8, top: 2),
                        child: DressedAvatar(
                          style: avatarSuite,
                          child: UserAvatar(imageUrl: avatarUrl, radius: 20),
                        ),
                      ),
                    ),
                  ],
                  Flexible(
                    child: Column(
                      crossAxisAlignment: mine
                          ? CrossAxisAlignment.end
                          : CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!mine)
                          Padding(
                            padding: const EdgeInsets.only(left: 3, bottom: 3),
                            child: Text(
                              _name(room, sender),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        GestureDetector(
                          onLongPress: () => messageMenu(m),
                          child: bubble,
                        ),
                        if (msgReactions != null && msgReactions.isNotEmpty)
                          _buildReactionBadges(c, msgReactions, mine),
                      ],
                    ),
                  ),
                  if (mine) ...[
                    Padding(
                      key: ValueKey('flash_avatar_self_$key'),
                      padding: const EdgeInsets.only(left: 8, top: 2),
                      child: DressedAvatar(
                        style: avatarSuite,
                        child: UserAvatar(imageUrl: avatarUrl, radius: 20),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildComposer(BuildContext c) {
    final p = JadeGlassPalette.of(c);
    final accent = ShopSkin.of(c).spec.accent(p.isDark);
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 6, 10, 6),
      padding: const EdgeInsets.fromLTRB(6, 5, 6, 5),
      decoration: BoxDecoration(
        color: p.glassCardBg,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: p.glassCardBorder, width: 1),
        boxShadow: [
          BoxShadow(
            color: p.glassShadow,
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (reply.isNotEmpty)
            Container(
              margin: const EdgeInsets.fromLTRB(6, 2, 6, 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: p.softChipBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: p.softChipBorder),
              ),
              child: Row(
                children: [
                  Icon(Icons.reply_rounded, size: 15, color: accent),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      reply,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.textSecondary, fontSize: 12.5),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => setState(() => reply = ''),
                    child: Icon(
                      Icons.close_rounded,
                      size: 16,
                      color: p.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ChatComposerToolbar(
            editor: HoldToRecordField(
              controller: input,
              focusNode: focusNode,
              enabled: !_uploadingAudio,
              onChanged: _handleComposerChanged,
              onSubmitted: sendText,
              onRecorded: _handleVoiceRecorded,
              onError: (msg) => _toast(c, msg),
            ),
            isComposing: _composing,
            isUploadingAudio: _uploadingAudio,
            isUploadingMedia: _uploadingMedia,
            mediaProgress: _mediaProgress,
            onEmoji: _toggleEmojiDrawer,
            emojiPanelVisible: _emojiOpen,
            onMedia: () => _showMediaPicker(ImageSource.gallery),
            onMore: _toggleMoreDrawer,
            onSend: sendText,
          ),
        ],
      ),
    );
  }

  Widget _buildMoreDrawer(BuildContext c) {
    final p = JadeGlassPalette.of(c);
    final spec = ShopSkin.of(c).spec;
    final accent = spec.accent(p.isDark);
    final mist = p.isDark ? spec.mistDark : spec.mistLight;
    final actions = <(IconData, String, VoidCallback)>[
      (
        Icons.photo_outlined,
        '照片/视频',
        () => _showMediaPicker(ImageSource.gallery),
      ),
      (
        Icons.camera_alt_outlined,
        '拍摄',
        () => _showMediaPicker(ImageSource.camera),
      ),
      (
        Icons.folder_outlined,
        '文件',
        () {
          setState(() => _moreOpen = false);
          unawaited(attach('file'));
        },
      ),
      (
        Icons.alternate_email_rounded,
        '提醒成员',
        () {
          setState(() => _moreOpen = false);
          unawaited(_pickMentionMember());
        },
      ),
      if (host)
        (
          Icons.qr_code_rounded,
          '入群码',
          () {
            setState(() => _moreOpen = false);
            unawaited(_qr(c, id));
          },
        ),
    ];

    return Material(
      key: const ValueKey('flash_more_drawer'),
      color: p.pageBg,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: p.glassCardBorder)),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [mist.first, p.pageBg, mist.last],
          ),
        ),
        child: SafeArea(
          top: false,
          minimum: const EdgeInsets.fromLTRB(16, 14, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    '闪聊快捷发送',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2.5,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: p.isDark ? 0.20 : 0.10),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '仅在线转发 · 单附件 ≤ 9 MB',
                      style: TextStyle(
                        color: accent,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (_, box) {
                  final cols = box.maxWidth < 260 ? 3 : 4;
                  final cellW = box.maxWidth / cols;
                  return Wrap(
                    runSpacing: 16,
                    children: [
                      for (final (icon, label, onTap) in actions)
                        SizedBox(
                          width: cellW,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: onTap,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 54,
                                  height: 54,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: p.glassCardBg,
                                    border: Border.all(
                                      color: p.glassCardBorder,
                                      width: 1.2,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: p.glassShadow,
                                        blurRadius: 12,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  alignment: Alignment.center,
                                  child: Icon(icon, color: accent, size: 24),
                                ),
                                const SizedBox(height: 7),
                                Text(
                                  label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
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
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmojiDrawer(BuildContext c) {
    final p = JadeGlassPalette.of(c);
    const emojis = [
      '🙂', '😊', '😂', '🤣', '😍', '🥰', '😎', '🥳',
      '😉', '🤔', '😮', '😳', '🥺', '😭', '😤', '🤯',
      '👍', '👎', '👏', '🙌', '🙏', '🤝', '👌', '✌️',
      '❤️', '🧡', '💛', '💚', '💙', '💜', '✨', '⚡',
      '🔥', '🎉', '🎊', '🌹', '🍀', '☕', '🍻', '🎂',
    ];
    return Material(
      key: const ValueKey('flash_emoji_drawer'),
      color: p.pageBg,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: p.glassCardBorder)),
        ),
        child: SafeArea(
          top: false,
          minimum: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          child: SizedBox(
            height: 210,
            child: Stack(
              children: [
                GridView.builder(
                  padding: const EdgeInsets.only(bottom: 44),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 8,
                    mainAxisSpacing: 6,
                    crossAxisSpacing: 4,
                  ),
                  itemCount: emojis.length,
                  itemBuilder: (_, idx) => InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => _insertEmoji(emojis[idx]),
                    child: Center(
                      child: Text(
                        emojis[idx],
                        style: const TextStyle(fontSize: 24),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: 4,
                  bottom: 4,
                  child: Material(
                    color: p.glassCardBg,
                    shape: StadiumBorder(
                      side: BorderSide(color: p.glassCardBorder),
                    ),
                    child: InkWell(
                      customBorder: const StadiumBorder(),
                      onTap: _backspaceEmoji,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        child: Icon(
                          Icons.backspace_outlined,
                          size: 18,
                          color: p.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: flash,
    builder: (c, _) {
      if (widget.actor != _me || room.isEmpty) {
        return const JadeGlassPageScaffold(
          title: '闪聊群',
          body: Center(child: Text('会话已关闭')),
        );
      }
      final p = JadeGlassPalette.of(c);
      final members = (room['members'] as Map?) ?? const {};
      final memberIds = members.keys.cast<String>().toList();
      final pending = room['state'] == 'pending' && !flash.ended(room);
      final isFormal = room['state'] == 'formal' && !widget.cloud;
      final isLobby = !flash.ended(room) && room['state'] == 'lobby';
      final titleText = widget.cloud
          ? '闪聊记录'
          : (memberIds.isNotEmpty
                ? '${room['name']} (${memberIds.length})'
                : room['name'].toString());

      return PeerLooks(
        group: id,
        child: JadeGlassPageScaffold(
          title: titleText,
          trailing: IconButton(
            key: const ValueKey('flash_settings_button'),
            onPressed: openSettings,
            icon: const Icon(Icons.more_horiz_rounded),
            tooltip: '闪聊设置',
          ),
          body: ChatBackground(
            group: id,
            child: SafeArea(
              top: false,
              bottom: !live,
              child: isLobby
                  ? lobby(c)
                  : Column(
                      children: [
                        if (!widget.cloud) _buildFloatingStatusPill(c),
                        if (searching) _buildSearchBar(c),
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.translucent,
                            onTap: () {
                              focusNode.unfocus();
                              if (_moreOpen || _emojiOpen) {
                                setState(() {
                                  _moreOpen = false;
                                  _emojiOpen = false;
                                });
                              }
                            },
                            child: messages(c),
                          ),
                        ),
                        if (live)
                          ChatComposerPanel(
                            composer: _buildComposer(c),
                            moreActionsVisible: _moreOpen || _emojiOpen,
                            moreActions: _emojiOpen
                                ? _buildEmojiDrawer(c)
                                : _buildMoreDrawer(c),
                          )
                        else
                          Padding(
                            padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: p.glassCardBg.withValues(alpha: 0.85),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: p.glassCardBorder),
                              ),
                              child: Text(
                                widget.cloud
                                    ? '仅供浏览 · 升级前的历史记录'
                                    : pending
                                    ? '请在 ${_time(room['expires'])} 前确认是否留下'
                                    : isFormal
                                    ? '请进入正式群继续聊天'
                                    : '仅可浏览本机历史聊天记录',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
          ),
        ),
      );
    },
  );
}

// ==================== 独立轻量「闪聊设置页」 ====================

class _FlashSettingsPage extends StatefulWidget {
  const _FlashSettingsPage({
    required this.id,
    required this.actor,
    required this.cloud,
  });

  final int id;
  final String actor;
  final bool cloud;

  @override
  State<_FlashSettingsPage> createState() => _FlashSettingsPageState();
}

class _FlashSettingsPageState extends State<_FlashSettingsPage> {
  bool _busy = false;
  Timer? _timer;

  FlashData get room => flash.rooms[widget.id] ?? {};
  bool get host => room['owner'] == _me;
  bool get live =>
      !widget.cloud && room['state'] == 'live' && !flash.ended(room);

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() task) async {
    if (_busy || widget.actor != _me) return;
    setState(() => _busy = true);
    try {
      await task();
    } catch (e) {
      if (mounted) _toast(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _act(String op, [FlashData data = const {}]) => _run(() async {
    await flash.action(op, {'id': widget.id, ...data});
  });

  Future<void> _confirmAction(
    String op,
    String title,
    String body,
    String ok, {
    FlashData data = const {},
    bool danger = false,
    bool popAfter = false,
  }) async {
    if (await _confirm(context, title, body, ok, danger: danger) && mounted) {
      await _act(op, data);
      if (popAfter && mounted) Navigator.pop(context);
    }
  }

  Future<void> _rename() async {
    String value = room['name']?.toString() ?? '';
    final result = await showAppDialog<String>(
      context: context,
      builder: (c) => AppDialog(
        title: const Text('修改闪聊群名称'),
        content: TextFormField(
          initialValue: value,
          maxLength: 18,
          onChanged: (v) => value = v,
        ),
        actions: [
          AppModalAction(
            secondary: true,
            onPressed: () => Navigator.pop(c),
            child: const Text('取消'),
          ),
          AppModalAction(
            onPressed: () => Navigator.pop(c, value.trim()),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (result != null && result.isNotEmpty && mounted) {
      await _act('rename', {'name': result});
    }
  }

  Future<void> _upgrade(String op) => _confirmAction(
    op,
    switch (op) {
      'ask' => '发起升级邀请？',
      'accept' => '加入正式群聊？',
      _ => '确认转为正式群聊？',
    },
    switch (op) {
      'ask' =>
        '群成员可自行决定是否留下。至少一位其他成员同意后，你还需要确认完成升级。完成后，成员手机上保存的原聊天记录与附件将补交服务器。',
      'accept' => '升级后将取消自动解散，手机上保存的原聊天记录和附件会补交服务器。即使不留下，其他成员持有的记录也可能包含你的消息。',
      _ => '已同意的成员将进入正式群，未确认的成员可在原期限前选择加入。原聊天记录和附件将自动补交服务器。转换后不可撤销。',
    },
    op == 'ask'
        ? '发出邀请'
        : op == 'accept'
        ? '同意留下'
        : '确认升级',
  );

  Future<void> _manageMember(String u) async {
    final op = await showAppMenu<String>(
      context: context,
      title: _name(room, u),
      items: (c) => [
        if (live)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              Icons.manage_accounts_rounded,
              color: JadeGlassPalette.of(c).accentIcon,
            ),
            title: const Text('转让群主'),
            onTap: () => Navigator.pop(c, 'transfer'),
          ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            Icons.person_remove_rounded,
            color: JadeGlassPalette.of(c).dangerFg,
          ),
          title: const Text('移出成员'),
          onTap: () => Navigator.pop(c, 'kick'),
        ),
      ],
    );
    if (op != null && mounted) {
      await _confirmAction(
        op,
        op == 'kick' ? '移出成员？' : '转让群主？',
        op == 'kick'
            ? '移出后该成员无法重新加入，已收到的记录仍留在对方手机。'
            : '转让给 ${_name(room, u)} 后你将失去群主权限。',
        '确认',
        data: {'user': u},
        danger: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: flash,
    builder: (c, _) {
      if (room.isEmpty) {
        return const JadeGlassPageScaffold(
          title: '闪聊设置',
          body: Center(child: Text('会话已关闭')),
        );
      }
      final p = JadeGlassPalette.of(c);
      final spec = ShopSkin.of(c).spec;
      final accent = spec.accent(p.isDark);
      final accentEnd = p.isDark ? spec.accentEndDark : spec.accentEndLight;
      final members = (room['members'] as Map?) ?? const {};
      final memberList = members.keys.cast<String>().toList();
      final agreed = members.values.where((u) => u['yes'] == true).length;
      final asking = room['asking'] == true;
      final lobby = room['state'] == 'lobby';
      final ended = flash.ended(room);
      final leftMs = max(0, (room['expires'] as int? ?? 0) - flash.now);
      final progress = live ? (leftMs / 86400000).clamp(0.0, 1.0) : 0.0;

      return JadeGlassPageScaffold(
        title: '闪聊设置',
        body: SafeArea(
          top: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 32),
            children: [
              // 1. Hero Countdown Status Card
              _panel(
                c,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            room['name']?.toString() ?? '闪聊群',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3.5,
                          ),
                          decoration: BoxDecoration(
                            gradient: live
                                ? LinearGradient(colors: [accent, accentEnd])
                                : null,
                            color: live ? null : p.softChipBg,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            live ? '⚡ 24h 闪聊中' : flash.label(room),
                            style: TextStyle(
                              color: live ? Colors.white : p.textSecondary,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (live) ...[
                      const SizedBox(height: 8),
                      Text(
                        _remaining(room['expires']),
                        style: TextStyle(
                          color: leftMs <= 600000 ? p.dangerFg : p.textPrimary,
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '到期自动解散 · 仅在线转发 · 可随时转为正式群',
                        style: TextStyle(color: p.textSecondary, fontSize: 12),
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 5,
                          color: leftMs <= 600000 ? p.dangerFg : accent,
                          backgroundColor: accent.withValues(alpha: 0.14),
                        ),
                      ),
                    ] else ...[
                      const SizedBox(height: 6),
                      Text(
                        ended ? '当前闪聊已结束，记录仅存于本机。' : '当前处于 ${flash.label(room)} 状态。',
                        style: TextStyle(color: p.textSecondary, fontSize: 12.5),
                      ),
                    ],
                  ],
                ),
                highlight: live,
                padding: const EdgeInsets.all(16),
              ),
              const SizedBox(height: 12),

              // 2. 5-Column Member Grid Card
              _panel(
                c,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          '闪聊成员',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '${memberList.length} / 100 人',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    LayoutBuilder(
                      builder: (_, box) {
                        final cols = box.maxWidth < 260 ? 4 : 5;
                        final cellW = box.maxWidth / cols;
                        return Wrap(
                          runSpacing: 12,
                          children: [
                            for (final u in memberList)
                              SizedBox(
                                width: cellW,
                                child: GestureDetector(
                                  onTap: host && u != _me && (lobby || live)
                                      ? () => _manageMember(u)
                                      : null,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Stack(
                                        clipBehavior: Clip.none,
                                        children: [
                                          UserAvatar(
                                            imageUrl: _avatarUrl(room, u),
                                            radius: 22,
                                          ),
                                          if (u == room['owner'])
                                            Positioned(
                                              bottom: -3,
                                              left: 0,
                                              right: 0,
                                              child: Center(
                                                child: Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 4.5,
                                                        vertical: 1,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: accent,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          6,
                                                        ),
                                                  ),
                                                  child: const Text(
                                                    '群主',
                                                    style: TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 8.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            )
                                          else if (asking &&
                                              members[u]?['yes'] == true)
                                            Positioned(
                                              bottom: -3,
                                              left: 0,
                                              right: 0,
                                              child: Center(
                                                child: Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 4,
                                                        vertical: 1,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: const Color(
                                                      0xFF10B981,
                                                    ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          6,
                                                        ),
                                                  ),
                                                  child: const Text(
                                                    '已同意',
                                                    style: TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 8.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        _name(room, u),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: p.textPrimary,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            if (live)
                              SizedBox(
                                width: cellW,
                                child: GestureDetector(
                                  onTap: () => Navigator.push(
                                    c,
                                    MaterialPageRoute(
                                      builder: (_) => _Invite(room: room),
                                    ),
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 44,
                                        height: 44,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: accent.withValues(
                                            alpha: p.isDark ? 0.18 : 0.10,
                                          ),
                                          border: Border.all(
                                            color: accent.withValues(
                                              alpha: 0.42,
                                            ),
                                            width: 1.3,
                                          ),
                                        ),
                                        alignment: Alignment.center,
                                        child: Icon(
                                          Icons.add_rounded,
                                          color: accent,
                                          size: 22,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        '邀请',
                                        style: TextStyle(
                                          color: accent,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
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
                    if (host && (lobby || live) && memberList.length > 1) ...[
                      const SizedBox(height: 8),
                      Text(
                        '提示：群主可点击其他成员头像进行转让群主或移出管理',
                        style: TextStyle(color: p.textSecondary, fontSize: 11),
                      ),
                    ],
                  ],
                ),
                padding: const EdgeInsets.all(15),
              ),
              const SizedBox(height: 12),

              // 3. Compact Action Settings Card
              _panel(
                c,
                Column(
                  children: [
                    if (live && host)
                      _settingRow(
                        c,
                        icon: Icons.edit_outlined,
                        title: '闪聊群名称',
                        trailing: room['name']?.toString(),
                        onTap: _busy ? null : _rename,
                      ),
                    if (!lobby)
                      _settingRow(
                        c,
                        icon: Icons.search_rounded,
                        title: '查找本机记录',
                        onTap: () => Navigator.pop(c, 'search'),
                      ),
                    if (live)
                      _settingSwitchRow(
                        c,
                        icon: Icons.notifications_off_outlined,
                        title: '消息免打扰',
                        value: room['mute'] == true,
                        onChanged: (_) => flash.mute(widget.id),
                      ),
                    if (host && (live || lobby))
                      _settingRow(
                        c,
                        icon: Icons.qr_code_rounded,
                        title: '入群二维码',
                        onTap: () => _qr(c, widget.id),
                      ),
                    if (live && host)
                      _settingRow(
                        c,
                        icon: Icons.upgrade_rounded,
                        iconColor: const Color(0xFF059669),
                        title: asking ? '完成升级 · $agreed 人同意留下' : '转为正式群聊',
                        trailing: asking ? '立即确认' : '保留记录',
                        trailingColor: const Color(0xFF059669),
                        onTap: _busy
                            ? null
                            : () => _upgrade(asking ? 'promote' : 'ask'),
                        showDivider: false,
                      ),
                    if (live && !host && asking && members[_me]?['yes'] != true)
                      _settingRow(
                        c,
                        icon: Icons.check_circle_outline_rounded,
                        iconColor: const Color(0xFF059669),
                        title: '同意留在正式群',
                        trailingColor: const Color(0xFF059669),
                        onTap: _busy ? null : () => _upgrade('accept'),
                        showDivider: false,
                      ),
                  ],
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
              ),

              // 4. Bottom Safe Danger Button
              if (!widget.cloud && !ended && room['state'] != 'formal') ...[
                const SizedBox(height: 16),
                Material(
                  color: p.dangerTileBg,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: BorderSide(
                      color: p.dangerFg.withValues(alpha: 0.28),
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: _busy
                        ? null
                        : () => _confirmAction(
                            host ? 'close' : 'leave',
                            host ? '确认解散？' : '退出闪聊？',
                            host
                                ? '所有成员将无法再发送消息，已保存的记录仅供本机浏览。解散后不可恢复。'
                                : '保留本机已收到的记录，退出后不能重新加入。',
                            host ? '立即解散' : '退出',
                            danger: true,
                            popAfter: true,
                          ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Center(
                        child: Text(
                          host ? (lobby ? '关闭等待大厅' : '提前解散闪聊群') : '退出闪聊',
                          style: TextStyle(
                            color: p.dangerFg,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );

  Widget _settingRow(
    BuildContext c, {
    required IconData icon,
    required String title,
    String? trailing,
    Color? iconColor,
    Color? trailingColor,
    VoidCallback? onTap,
    bool showDivider = true,
  }) {
    final p = JadeGlassPalette.of(c);
    final fg = iconColor ?? p.accentIcon;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 11),
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: fg.withValues(alpha: p.isDark ? 0.20 : 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  alignment: Alignment.center,
                  child: Icon(icon, size: 17, color: fg),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (trailing != null && trailing.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      trailing,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: trailingColor ?? p.textSecondary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: 4),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 19,
                  color: p.textSecondary,
                ),
              ],
            ),
          ),
        ),
        if (showDivider) Divider(height: 1, color: p.divider.withValues(alpha: 0.45)),
      ],
    );
  }

  Widget _settingSwitchRow(
    BuildContext c, {
    required IconData icon,
    required String title,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    final p = JadeGlassPalette.of(c);
    final fg = p.accentIcon;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: fg.withValues(alpha: p.isDark ? 0.20 : 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: 17, color: fg),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Switch.adaptive(
                value: value,
                activeThumbColor: fg,
                onChanged: onChanged,
              ),
            ],
          ),
        ),
        Divider(height: 1, color: p.divider.withValues(alpha: 0.45)),
      ],
    );
  }
}

// ==================== 内联图片气泡 + 沉浸式全屏看图 ====================

class _FlashImageBubble extends StatefulWidget {
  const _FlashImageBubble({
    super.key,
    required this.msg,
    required this.id,
    required this.cloud,
    required this.mine,
  });

  final FlashData msg;
  final int id;
  final bool cloud;
  final bool mine;

  @override
  State<_FlashImageBubble> createState() => _FlashImageBubbleState();
}

class _FlashImageBubbleState extends State<_FlashImageBubble> {
  Uint8List? _bytes;
  bool _loading = false;
  String? _error;

  String get _msgKey => widget.msg['key']?.toString() ?? '';

  @override
  void initState() {
    super.initState();
    _bytes = flash.cachedMedia(widget.id, _msgKey);
    if (_bytes == null) unawaited(_load());
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final bytes = await flash.media(
        widget.id,
        widget.msg,
        cloud: widget.cloud,
      );
      if (mounted) setState(() => _bytes = bytes);
    } catch (e) {
      if (mounted) {
        setState(() => _error = e is String ? e : '图片暂不可用');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openFullScreen() async {
    final bytes = _bytes;
    if (bytes == null) {
      await _load();
      return;
    }
    if (!mounted) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => _FlashPhotoViewer(
          bytes: bytes,
          fileName: widget.msg['body']?.toString() ?? 'flash_photo.jpg',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = JadeGlassPalette.of(context);
    final maxW = min(MediaQuery.sizeOf(context).width * 0.58, 226.0);
    final borderRadius = BorderRadius.only(
      topLeft: const Radius.circular(18),
      topRight: const Radius.circular(18),
      bottomLeft: Radius.circular(widget.mine ? 18 : 5),
      bottomRight: Radius.circular(widget.mine ? 5 : 18),
    );

    if (_bytes != null) {
      return GestureDetector(
        onTap: _openFullScreen,
        child: Container(
          constraints: BoxConstraints(
            maxWidth: maxW,
            minWidth: 112,
            maxHeight: 248,
          ),
          decoration: BoxDecoration(
            borderRadius: borderRadius,
            border: Border.all(
              color: Colors.white.withValues(alpha: p.isDark ? 0.24 : 0.88),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: p.glassShadow,
                blurRadius: 14,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Image.memory(
            _bytes!,
            cacheWidth: 720,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => Container(
              width: 160,
              height: 116,
              color: p.glassCardBg,
              alignment: Alignment.center,
              child: Text(
                '不支持的图片格式',
                style: TextStyle(color: p.textSecondary, fontSize: 12),
              ),
            ),
          ),
        ),
      );
    }

    return GestureDetector(
      onTap: _loading ? null : _load,
      child: Container(
        width: 168,
        height: 124,
        decoration: BoxDecoration(
          color: p.glassCardBg,
          borderRadius: borderRadius,
          border: Border.all(color: p.glassCardBorder),
        ),
        alignment: Alignment.center,
        child: _loading
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: p.accentIcon,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '加载图片…',
                    style: TextStyle(color: p.textSecondary, fontSize: 11.5),
                  ),
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.broken_image_outlined,
                    size: 26,
                    color: p.textSecondary,
                  ),
                  const SizedBox(height: 5),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Text(
                      _error ?? '点击重试加载',
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: p.textSecondary, fontSize: 11),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _FlashPhotoViewer extends StatelessWidget {
  const _FlashPhotoViewer({required this.bytes, required this.fileName});

  final Uint8List bytes;
  final String fileName;

  Future<void> _share(BuildContext context) async {
    final safe = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9.一-龥_-]'), '_');
    final box = context.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, mimeType: 'image/jpeg')],
        fileNameOverrides: [safe.isEmpty ? 'flash_photo.jpg' : safe],
        sharePositionOrigin: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Center(
              child: InteractiveViewer(
                minScale: 0.8,
                maxScale: 4.5,
                child: Image.memory(
                  bytes,
                  cacheWidth: 1600,
                  fit: BoxFit.contain,
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Material(
                    color: Colors.black.withValues(alpha: 0.45),
                    shape: const CircleBorder(),
                    child: IconButton(
                      icon: const Icon(Icons.close_rounded, color: Colors.white),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ),
                  const Spacer(),
                  Material(
                    color: Colors.black.withValues(alpha: 0.45),
                    shape: const CircleBorder(),
                    child: Builder(
                      builder: (btnCtx) => IconButton(
                        tooltip: '保存或分享',
                        icon: const Icon(
                          Icons.ios_share_rounded,
                          color: Colors.white,
                        ),
                        onPressed: () => _share(btnCtx),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ==================== 内联视频封面气泡 ====================

class _FlashVideoBubble extends StatefulWidget {
  const _FlashVideoBubble({
    super.key,
    required this.msg,
    required this.id,
    required this.cloud,
    required this.mine,
  });

  final FlashData msg;
  final int id;
  final bool cloud;
  final bool mine;

  @override
  State<_FlashVideoBubble> createState() => _FlashVideoBubbleState();
}

class _FlashVideoBubbleState extends State<_FlashVideoBubble> {
  Uint8List? _cover;
  bool _opening = false;

  String get _msgKey => widget.msg['key']?.toString() ?? '';

  @override
  void initState() {
    super.initState();
    _cover = flash.cachedVideoThumb(widget.id, _msgKey);
    if (_cover == null) unawaited(_loadCover());
  }

  Future<void> _loadCover() async {
    File? tmp;
    try {
      final bytes = await flash.media(
        widget.id,
        widget.msg,
        cloud: widget.cloud,
      );
      final dir = await getTemporaryDirectory();
      tmp = File('${dir.path}/flash-thumb-${_nonce()}.mp4');
      await tmp.writeAsBytes(bytes);
      final thumb = await thumbnail.VideoThumbnail.thumbnailData(
        video: tmp.path,
        imageFormat: thumbnail.ImageFormat.JPEG,
        maxWidth: 480,
        quality: 75,
      );
      if (thumb != null && thumb.isNotEmpty) {
        flash.rememberVideoThumb(widget.id, _msgKey, thumb);
        if (mounted) setState(() => _cover = thumb);
      }
    } catch (_) {
      // Fallback gradient cover stays crisp.
    } finally {
      if (tmp != null && await tmp.exists()) await tmp.delete();
    }
  }

  Future<void> _play() async {
    if (_opening) return;
    setState(() => _opening = true);
    File? tmp;
    try {
      final bytes = await flash.media(
        widget.id,
        widget.msg,
        cloud: widget.cloud,
      );
      final dir = await getTemporaryDirectory();
      tmp = File('${dir.path}/flash-${_nonce()}.mp4');
      await tmp.writeAsBytes(bytes);
      if (!mounted) return;
      await showAppSheet<void>(
        context: context,
        builder: (_) => AppSheet(
          title: const Text('视频消息'),
          content: _VideoPlayerView(tmp!),
        ),
      );
    } catch (e) {
      if (mounted) _toast(context, e);
    } finally {
      if (tmp != null && await tmp.exists()) await tmp.delete();
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = JadeGlassPalette.of(context);
    final accent = ShopSkin.of(context).spec.accent(p.isDark);
    final borderRadius = BorderRadius.only(
      topLeft: const Radius.circular(18),
      topRight: const Radius.circular(18),
      bottomLeft: Radius.circular(widget.mine ? 18 : 5),
      bottomRight: Radius.circular(widget.mine ? 5 : 18),
    );
    final sizeLabel = _formatBytes((widget.msg['size'] as num?) ?? 0);

    return GestureDetector(
      onTap: _opening ? null : _play,
      child: Container(
        width: 186,
        height: 132,
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              const Color(0xFF1E293B),
              Color.alphaBlend(
                accent.withValues(alpha: 0.35),
                const Color(0xFF0F172A),
              ),
            ],
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.52),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: p.glassShadow,
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_cover != null)
              Image.memory(_cover!, fit: BoxFit.cover, gaplessPlayback: true),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.08),
                    Colors.black.withValues(alpha: 0.38),
                  ],
                ),
              ),
            ),
            Center(
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.black.withValues(alpha: 0.48),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.78),
                    width: 1.4,
                  ),
                ),
                alignment: Alignment.center,
                child: _opening
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(
                        Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 28,
                      ),
              ),
            ),
            Positioned(
              left: 8,
              bottom: 7,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.52),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.videocam_rounded,
                      size: 12,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      sizeLabel,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ==================== 原地播放声波语音气泡 ====================

class _FlashVoiceBubble extends StatefulWidget {
  const _FlashVoiceBubble({
    super.key,
    required this.msg,
    required this.id,
    required this.cloud,
    required this.mine,
    required this.bubbleSuite,
  });

  final FlashData msg;
  final int id;
  final bool cloud;
  final bool mine;
  final int bubbleSuite;

  @override
  State<_FlashVoiceBubble> createState() => _FlashVoiceBubbleState();
}

class _FlashVoiceBubbleState extends State<_FlashVoiceBubble>
    with SingleTickerProviderStateMixin {
  AudioPlayer? _player;
  File? _tmp;
  StreamSubscription<PlayerState>? _sub;
  bool _loading = false;
  bool _playing = false;
  late final AnimationController _waveCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  int get _seconds {
    final ms = (widget.msg['durationMs'] as num?)?.toInt();
    if (ms != null && ms > 0) return max(1, (ms / 1000).round());
    final bytes = (widget.msg['size'] as num?)?.toInt() ?? 0;
    return max(1, (bytes / 8000).round().clamp(1, 60));
  }

  @override
  void dispose() {
    _sub?.cancel();
    _waveCtrl.dispose();
    _player?.dispose();
    final f = _tmp;
    if (f != null) unawaited(f.exists().then((e) => e ? f.delete() : null));
    super.dispose();
  }

  Future<void> _togglePlay() async {
    if (_loading) return;
    if (_playing) {
      await _player?.stop();
      _waveCtrl.stop();
      if (mounted) setState(() => _playing = false);
      return;
    }
    setState(() => _loading = true);
    try {
      if (_tmp == null || !await _tmp!.exists()) {
        final bytes = await flash.media(
          widget.id,
          widget.msg,
          cloud: widget.cloud,
        );
        final dir = await getTemporaryDirectory();
        _tmp = File('${dir.path}/flash-voice-${_nonce()}.m4a');
        await _tmp!.writeAsBytes(bytes);
      }
      final player = _player ??= AudioPlayer();
      await player.setFilePath(_tmp!.path);
      _sub?.cancel();
      _sub = player.playerStateStream.listen((st) {
        if (!mounted) return;
        if (st.processingState == ProcessingState.completed) {
          _waveCtrl.stop();
          setState(() => _playing = false);
        }
      });
      setState(() {
        _loading = false;
        _playing = true;
      });
      unawaited(_waveCtrl.repeat(reverse: true));
      await player.play();
    } catch (e) {
      if (mounted) {
        _waveCtrl.stop();
        setState(() {
          _loading = false;
          _playing = false;
        });
        _toast(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = JadeGlassPalette.of(context);
    final skin = ShopSkin.of(context);
    final spec = skin.spec;
    final dark = p.isDark;
    final hasCustom = widget.bubbleSuite != 0;
    final ink = hasCustom
        ? StyledBubble.ink(widget.bubbleSuite)
        : widget.mine
        ? (skin.suite > 0 && dark ? spec.deep : Colors.white)
        : p.textPrimary;
    final accent = spec.accent(dark);
    final barHeights = const [6.0, 12.0, 16.0, 10.0, 15.0, 8.0, 13.0, 6.0];

    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: widget.mine && !hasCustom
                ? Colors.white.withValues(alpha: 0.24)
                : accent.withValues(alpha: dark ? 0.25 : 0.14),
          ),
          alignment: Alignment.center,
          child: _loading
              ? SizedBox.square(
                  dimension: 13,
                  child: CircularProgressIndicator(strokeWidth: 2, color: ink),
                )
              : Icon(
                  _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  size: 16,
                  color: widget.mine && !hasCustom ? ink : accent,
                ),
        ),
        const SizedBox(width: 9),
        AnimatedBuilder(
          animation: _waveCtrl,
          builder: (_, _) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (int i = 0; i < barHeights.length; i++)
                Container(
                  width: 2.6,
                  height: _playing
                      ? (5 +
                            (barHeights[i] - 4) *
                                (0.45 +
                                    0.55 *
                                        sin(
                                          _waveCtrl.value * pi + i * 0.75,
                                        ).abs()))
                      : barHeights[i],
                  margin: const EdgeInsets.symmetric(horizontal: 1.4),
                  decoration: BoxDecoration(
                    color: (widget.mine && !hasCustom ? ink : accent)
                        .withValues(alpha: _playing ? 0.95 : 0.65),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          '$_seconds″',
          style: TextStyle(
            color: ink,
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );

    final inner = GestureDetector(onTap: _togglePlay, child: row);
    if (hasCustom) {
      return StyledBubble(
        style: widget.bubbleSuite,
        mine: widget.mine,
        child: inner,
      );
    }

    final borderRadius = BorderRadius.only(
      topLeft: const Radius.circular(18),
      topRight: const Radius.circular(18),
      bottomLeft: Radius.circular(widget.mine ? 18 : 5),
      bottomRight: Radius.circular(widget.mine ? 5 : 18),
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: widget.mine ? null : p.glassCardBg,
        gradient: widget.mine
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: skin.suite > 0
                    ? spec.buttonGradient(dark)
                    : const [Color(0xFF07C160), Color(0xFF10B981)],
              )
            : null,
        borderRadius: borderRadius,
        border: Border.all(
          color: widget.mine
              ? Colors.white.withValues(alpha: 0.24)
              : p.glassCardBorder,
        ),
        boxShadow: [
          BoxShadow(
            color: p.glassShadow,
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: inner,
    );
  }
}

// ==================== 精装文件卡片气泡 ====================

class _FlashFileBubble extends StatefulWidget {
  const _FlashFileBubble({
    super.key,
    required this.msg,
    required this.id,
    required this.cloud,
    required this.mine,
  });

  final FlashData msg;
  final int id;
  final bool cloud;
  final bool mine;

  @override
  State<_FlashFileBubble> createState() => _FlashFileBubbleState();
}

class _FlashFileBubbleState extends State<_FlashFileBubble> {
  bool _busy = false;

  String get _fileName => widget.msg['body']?.toString() ?? '附件';

  String get _ext {
    final dot = _fileName.lastIndexOf('.');
    if (dot < 0 || dot == _fileName.length - 1) return 'FILE';
    return _fileName.substring(dot + 1).toUpperCase().characters.take(4).string;
  }

  List<Color> get _badgeColors => switch (_ext) {
    'PDF' => const [Color(0xFFEF4444), Color(0xFFF97316)],
    'DOC' || 'DOCX' => const [Color(0xFF2563EB), Color(0xFF0EA5E9)],
    'XLS' || 'XLSX' || 'CSV' => const [Color(0xFF059669), Color(0xFF10B981)],
    'PPT' || 'PPTX' => const [Color(0xFFD97706), Color(0xFFF59E0B)],
    'ZIP' || 'RAR' || '7Z' => const [Color(0xFF7C3AED), Color(0xFF6366F1)],
    _ => const [Color(0xFF475569), Color(0xFF64748B)],
  };

  Future<void> _export() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final bytes = await flash.media(
        widget.id,
        widget.msg,
        cloud: widget.cloud,
      );
      if (!mounted) return;
      final safe = _fileName.replaceAll(RegExp(r'[^a-zA-Z0-9.一-龥_-]'), '_');
      final box = context.findRenderObject() as RenderBox?;
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(bytes, mimeType: 'application/octet-stream')],
          fileNameOverrides: ['闪聊_$safe'],
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (e) {
      if (mounted) _toast(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = JadeGlassPalette.of(context);
    final maxW = min(MediaQuery.sizeOf(context).width * 0.64, 248.0);
    final borderRadius = BorderRadius.only(
      topLeft: const Radius.circular(18),
      topRight: const Radius.circular(18),
      bottomLeft: Radius.circular(widget.mine ? 18 : 5),
      bottomRight: Radius.circular(widget.mine ? 5 : 18),
    );
    return Material(
      color: p.glassCardBg,
      shape: RoundedRectangleBorder(
        borderRadius: borderRadius,
        side: BorderSide(color: p.glassCardBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _busy ? null : _export,
        child: Container(
          constraints: BoxConstraints(maxWidth: maxW, minWidth: 168),
          padding: const EdgeInsets.all(11),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: _badgeColors,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: _busy
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        _ext,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _fileName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${_formatBytes((widget.msg['size'] as num?) ?? 0)} · 点击另存/查看',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.textSecondary, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VideoPlayerView extends StatefulWidget {
  const _VideoPlayerView(this.file);
  final File file;
  @override
  State<_VideoPlayerView> createState() => _VideoPlayerViewState();
}

class _VideoPlayerViewState extends State<_VideoPlayerView> {
  VideoPlayerController? video;
  late final Future<void> ready = init();

  Future<void> init() async {
    final v = video = VideoPlayerController.file(widget.file);
    await v.initialize();
    if (mounted) await v.play();
  }

  @override
  void dispose() {
    video?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: ready,
    builder: (c, s) {
      if (s.hasError) return const Text('暂时无法播放');
      if (s.connectionState != ConnectionState.done) {
        return const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        );
      }
      final v = video!;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: AspectRatio(
              aspectRatio: v.value.aspectRatio > 0 ? v.value.aspectRatio : 16 / 9,
              child: VideoPlayer(v),
            ),
          ),
          const SizedBox(height: 8),
          VideoProgressIndicator(v, allowScrubbing: true),
          IconButton(
            onPressed: () {
              setState(() {
                v.value.isPlaying ? v.pause() : v.play();
              });
            },
            icon: Icon(
              v.value.isPlaying
                  ? Icons.pause_circle_rounded
                  : Icons.play_circle_rounded,
              size: 36,
            ),
          ),
        ],
      );
    },
  );
}

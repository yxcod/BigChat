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
  final scroll = ScrollController();
  AudioRecorder? _recorder;
  AudioRecorder get recorder => _recorder ??= AudioRecorder();
  Timer? timer;
  int get id => widget.id;
  FlashData get room => flash.rooms[id] ?? {};
  bool get host => room['owner'] == _me;
  bool get live =>
      !widget.cloud && room['state'] == 'live' && !flash.ended(room);
  bool busy = false,
      searching = false,
      loading = false,
      more = true,
      recording = false;
  final history = <FlashData>[];
  String query = '', reply = '', error = '', mention = '';
  double? progress;
  int tick = 0;
  @override
  void initState() {
    super.initState();
    if (widget.cloud) {
      load();
    } else {
      flash.local(id).catchError((Object e) {
        if (mounted) _toast(context, e);
      });
      unawaited(flash.sync());
      timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
        if (recording && !live) {
          recording = false;
          unawaited(recorder.cancel());
        }
        if (++tick % (room['state'] == 'lobby' ? 4 : 30) == 0 &&
            !flash.ended(room)) {
          unawaited(flash.sync());
        }
        setState(() {});
      });
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    input.dispose();
    scroll.dispose();
    if (recording) unawaited(_recorder?.cancel());
    _recorder?.dispose();
    if (widget.actor == flash.owner && !widget.cloud && flash.reading == id) {
      flash.reading = null;
      flash.records.remove(id);
    }
    super.dispose();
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
      if (mounted) {
        setState(() {
          busy = false;
          progress = null;
        });
      }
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

  Future<void> rename() async {
    String value = room['name'];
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
      await act('rename', {'name': result});
    }
  }

  Widget option(
    BuildContext c,
    String value,
    String label,
    IconData icon, {
    bool danger = false,
  }) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(
      icon,
      color: danger
          ? JadeGlassPalette.of(c).dangerFg
          : JadeGlassPalette.of(c).accentIcon,
    ),
    title: Text(label),
    onTap: () => Navigator.pop(c, value),
  );
  Future<void> settings() async {
    final members = room['members'] as Map? ?? {};
    final agreed = members.values.where((u) => u['yes'] == true).length;
    final asking = room['asking'] == true;
    final lobby = room['state'] == 'lobby';
    final result = await showAppMenu<String>(
      context: context,
      title: '群成员 · ${members.length}/100',
      items: (c) => [
        if (!lobby) option(c, 'search', '查找聊天记录', Icons.search),
        if (live) ...[
          option(c, 'invite', '邀请好友', Icons.person_add_alt_rounded),
          option(
            c,
            'mute',
            room['mute'] == true ? '关闭免打扰' : '消息免打扰',
            Icons.notifications_off_outlined,
          ),
          if (host) option(c, 'rename', '修改群名称', Icons.edit_outlined),
          if (host)
            option(
              c,
              asking ? 'promote' : 'ask',
              asking ? '完成升级 · $agreed 人同意留下' : '转为正式群聊',
              Icons.upgrade_rounded,
            ),
          if (!host && asking && members[_me]?['yes'] != true)
            option(c, 'accept', '同意留在正式群', Icons.check_circle_outline),
        ],
        if (host && (live || lobby))
          option(c, 'ticket', '展示入群二维码', Icons.qr_code_rounded),
        if (!widget.cloud && !flash.ended(room) && room['state'] != 'formal')
          option(
            c,
            host ? 'close' : 'leave',
            host ? (lobby ? '关闭等待大厅' : '提前解散') : '退出闪聊',
            Icons.exit_to_app_rounded,
            danger: true,
          ),
        for (final u in members.keys.cast<String>())
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: _avatar(u, members[u]['avatar'] ?? ''),
            title: Text(_name(room, u)),
            subtitle: Text(u),
            trailing: Text(
              u == room['owner']
                  ? '群主'
                  : asking && members[u]['yes'] == true
                  ? '已同意'
                  : host && u != _me && (lobby || live)
                  ? '管理 ›'
                  : '',
            ),
            onTap: host && u != _me && (lobby || live)
                ? () => Navigator.pop(c, 'user:$u')
                : null,
          ),
      ],
    );
    if (!mounted || result == null) return;
    if (result.startsWith('user:')) {
      final u = result.substring(5);
      final op = await showAppMenu<String>(
        context: context,
        title: _name(room, u),
        items: (c) => [
          if (live) option(c, 'transfer', '转让群主', Icons.manage_accounts),
          option(c, 'kick', '移出成员', Icons.person_remove_rounded, danger: true),
        ],
      );
      if (op != null && mounted) {
        await confirmAction(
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
      return;
    }
    switch (result) {
      case 'search':
        setState(() => searching = true);
      case 'mute':
        await flash.mute(id);
      case 'invite':
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => _Invite(room: room)),
        );
      case 'rename':
        await rename();
      case 'ticket':
        await _qr(context, id);
      case 'close':
        await confirmAction(
          'close',
          '确认解散？',
          '所有成员将无法再发送消息，已保存的记录仅供本机浏览。解散后不可恢复。',
          '立即解散',
          danger: true,
        );
      case 'leave':
        await confirmAction(
          'leave',
          '退出闪聊？',
          '保留本机已收到的记录，退出后不能重新加入。',
          '退出',
          danger: true,
        );
      case 'ask':
      case 'promote':
      case 'accept':
        await upgrade(result);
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
  Widget lobby(BuildContext c) {
    final members = room['members'] as Map;
    final p = JadeGlassPalette.of(c);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        _panel(
          c,
          Column(
            children: [
              Text(
                (room['pin'] as String).split('').join('  '),
                style: TextStyle(
                  color: p.accentIcon,
                  fontWeight: FontWeight.w800,
                  fontSize: 32,
                ),
              ),
              const SizedBox(height: 6),
              Text('等待朋友加入 · ${_remaining(room['expires'])}'),
              const SizedBox(height: 22),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                alignment: WrapAlignment.center,
                children: [
                  for (final u in members.keys.cast<String>())
                    TweenAnimationBuilder<double>(
                      key: ValueKey(u),
                      tween: Tween(begin: .6, end: 1),
                      duration: const Duration(milliseconds: 350),
                      builder: (_, v, child) =>
                          Transform.scale(scale: v, child: child),
                      child: SizedBox(
                        width: 70,
                        child: Column(
                          children: [
                            _avatar(u, members[u]['avatar'] ?? ''),
                            const SizedBox(height: 6),
                            Text(
                              _name(room, u),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (room['owner'] == u)
                              Text(
                                '群主',
                                style: TextStyle(
                                  color: p.accentIcon,
                                  fontSize: 11,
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
        ),
        const SizedBox(height: 20),
        Text(
          host ? '请核对参与者，可通过右上角移除陌生人。创建成功后开始 24 小时倒计时。' : '已加入等待大厅，等待群主创建群聊。',
        ),
        if (host) ...[
          const SizedBox(height: 14),
          FilledButton(
            onPressed: members.length < 2 || busy ? null : () => act('start'),
            child: Text('创建闪聊群（${members.length} 人）'),
          ),
          TextButton.icon(
            onPressed: () => _qr(c, id),
            icon: const Icon(Icons.qr_code),
            label: const Text('让朋友扫码加入'),
          ),
          if (members.length == 1) ...[
            Text(
              '同码却看不到对方？定位可能有偏差，请一人展示二维码，另一人扫码。',
              style: TextStyle(color: p.textSecondary),
            ),
            TextButton.icon(
              onPressed: busy ? null : () => _scan(c),
              icon: const Icon(Icons.qr_code_scanner_rounded),
              label: const Text('扫描朋友的入群码'),
            ),
          ],
        ],
      ],
    );
  }

  Future<void> sendText() => run(() async {
    final body = '${reply.isEmpty ? '' : '「$reply」\n'}${input.text.trim()}';
    if (input.text.trim().isEmpty) return;
    await flash.send(id, {
      'kind': 'text',
      'body': body,
      if (mention.isNotEmpty && input.text.contains('@${_name(room, mention)}'))
        'mention': mention,
    });
    mention = '';
    if (mounted) {
      input.clear();
      reply = '';
    }
  });
  Future<void> attach(String kind) async {
    final picker = ImagePicker();
    String? path;
    String? name;
    if (kind == 'file') {
      final r = await FilePicker.pickFiles();
      path = r?.files.single.path;
      name = r?.files.single.name;
    } else if (kind == 'image') {
      final r = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 2200,
        imageQuality: 88,
      );
      path = r?.path;
      name = r?.name;
    } else if (kind == 'video') {
      final r = await picker.pickVideo(source: ImageSource.gallery);
      path = r?.path;
      name = r?.name;
    }
    if (path == null || !mounted) return;
    await upload(kind, File(path), name ?? '附件');
  }

  Future<void> upload(String kind, File file, String name) async {
    if (await file.length() > _maxSize) throw '闪聊附件上限为 9 MB';
    await flash.send(
      id,
      {'kind': kind, 'body': name},
      bytes: await file.readAsBytes(),
      progress: (p) {
        if (mounted) setState(() => progress = p);
      },
    );
  }

  Future<void> voice() => run(() async {
    if (!recording) {
      if (!await recorder.hasPermission()) throw '请允许麦克风权限';
      final dir = await getTemporaryDirectory();
      await recorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000),
        path: '${dir.path}/${_nonce()}.m4a',
      );
      recording = true;
    } else {
      final path = await recorder.stop();
      recording = false;
      if (path == null) return;
      final f = File(path);
      try {
        await upload('audio', f, '语音.m4a');
      } finally {
        if (await f.exists()) await f.delete();
      }
    }
  });
  Future<void> plus() async {
    final result = await showAppMenu<String>(
      context: context,
      title: '仅在线传送 · 单个附件最多 9 MB',
      items: (c) => [
        option(c, 'image', '图片', Icons.image_outlined),
        option(c, 'video', '视频', Icons.videocam_outlined),
        option(c, 'file', '文件', Icons.folder_outlined),
        option(c, 'mention', '提醒成员', Icons.alternate_email_rounded),
        Wrap(
          children: [
            for (final face in ['🙂', '😎', '😂', '🥳', '❤️', '👍', '🌹', '🎉'])
              IconButton(
                onPressed: () => Navigator.pop(c, 'emoji:$face'),
                icon: Text(face, style: const TextStyle(fontSize: 24)),
              ),
          ],
        ),
      ],
    );
    if (result == null || !mounted || !live) return;
    if (result == 'mention') {
      final u = await showAppMenu<String>(
        context: context,
        title: '提醒成员',
        items: (c) => [
          for (final u in (room['members'] as Map).keys.cast<String>())
            if (u != _me) option(c, u, _name(room, u), Icons.alternate_email),
        ],
      );
      if (u != null && mounted) {
        mention = u;
        input.text += '@${_name(room, u)} ';
      }
    } else if (result.startsWith('emoji:')) {
      input.text += result.substring(6);
    } else {
      await run(() => attach(result));
    }
  }

  Future<void> messageMenu(FlashData msg) async {
    final mine = msg['sender'] == _me;
    final op = await showAppMenu<String>(
      context: context,
      title: '消息',
      items: (c) => [
        if (live)
          Wrap(
            children: [
              for (final f in ['👍', '❤️', '😂', '🎉', '😮', '🙏'])
                IconButton(
                  onPressed: () => Navigator.pop(c, '/$f'),
                  icon: Text(f, style: const TextStyle(fontSize: 24)),
                ),
            ],
          ),
        if (msg['kind'] == 'text') option(c, 'copy', '复制', Icons.copy),
        if (live) option(c, 'reply', '引用回复', Icons.reply),
        if (live && mine && flash.now - msg['at'] <= 120000)
          option(c, 'recall', '撤回（仅在线设备）', Icons.undo),
      ],
    );
    if (!mounted || op == null) return;
    if (op == 'copy') {
      await Clipboard.setData(ClipboardData(text: msg['body']));
      return;
    }
    if (!live) return;
    if (op == 'reply') {
      setState(() => reply = _preview(msg).characters.take(70).toString());
      return;
    }
    await run(
      () => flash.send(id, {
        'kind': op == 'recall' ? 'recall' : 'reaction',
        'ref': msg['key'],
        if (op == 'recall') ...{
          'proof': msg['proof']['raw'],
          'proofMac': msg['proof']['mac'],
        } else
          'body': op.substring(1),
      }),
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
    return TopAlignedReversedList(
      controller: scroll,
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
      itemCount: items.length + 1,
      itemBuilder: (c, i) {
        if (i == items.length) {
          return Padding(
            padding: const EdgeInsets.all(12),
            child: widget.cloud && more
                ? TextButton(
                    onPressed: loading ? null : load,
                    child: Text(
                      loading
                          ? '加载中…'
                          : error.isEmpty
                          ? '加载更早记录'
                          : error,
                    ),
                  )
                : Text(
                    items.isEmpty && query.isNotEmpty
                        ? '已加载的记录中没有匹配消息，请更换关键词'
                        : widget.cloud
                        ? '升级前 · 已补交的历史记录'
                        : flash.ended(room)
                        ? '记录仅保存在这台设备上。右划删除会话后无法恢复。'
                        : _notice,
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12,
                      height: 1.6,
                    ),
                    textAlign: TextAlign.center,
                  ),
          );
        }
        final m = items[i], mine = m['sender'] == _me;
        if (hidden.contains(m['key'])) {
          return const Center(child: Text('消息已撤回'));
        }
        final key = m['key'];
        return Align(
          alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 7),
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(c).width * .78,
            ),
            child: Column(
              crossAxisAlignment: mine
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: [
                Text(
                  '${_name(room, m['sender'])} · ${_time(m['at'])}',
                  style: TextStyle(color: p.textSecondary, fontSize: 11),
                ),
                const SizedBox(height: 4),
                GestureDetector(
                  onLongPress: () => messageMenu(m),
                  child: _panel(
                    c,
                    m['kind'] == 'text'
                        ? Text(
                            m['body'],
                            style: TextStyle(
                              fontSize: 16,
                              color: p.textPrimary,
                              height: 1.4,
                            ),
                          )
                        : _Media(
                            key: ValueKey(key),
                            msg: m,
                            id: id,
                            cloud: widget.cloud,
                          ),
                    highlight: mine,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 15,
                      vertical: 10,
                    ),
                  ),
                ),
                if (reactions[key]?.isNotEmpty == true)
                  Text(reactions[key]!.values.join(' ')),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget compose(BuildContext c) {
    if (recording) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          TextButton(
            onPressed: busy
                ? null
                : () => run(() async {
                    await recorder.cancel();
                    recording = false;
                  }),
            child: const Text('取消录音'),
          ),
          FilledButton.icon(
            onPressed: busy ? null : voice,
            icon: const Icon(Icons.stop_circle_outlined),
            label: const Text('停止并发送'),
          ),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (progress != null) LinearProgressIndicator(value: progress),
        if (reply.isNotEmpty)
          ListTile(
            title: Text(reply, maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: IconButton(
              icon: const Icon(Icons.close),
              onPressed: () => setState(() => reply = ''),
            ),
          ),
        Row(
          children: [
            IconButton(
              onPressed: busy ? null : voice,
              icon: const Icon(Icons.mic_none_rounded),
              tooltip: '录制语音',
            ),
            Expanded(
              child: TextField(
                controller: input,
                enabled: !busy,
                decoration: const InputDecoration(
                  hintText: '发送闪聊消息',
                  border: InputBorder.none,
                ),
                minLines: 1,
                maxLines: 3,
              ),
            ),
            IconButton(
              onPressed: busy ? null : plus,
              icon: const Icon(Icons.add_circle_outline),
              tooltip: '更多',
            ),
            IconButton(
              onPressed: busy ? null : sendText,
              icon: const Icon(Icons.send_rounded),
              tooltip: '发送',
            ),
          ],
        ),
      ],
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
      final pending = room['state'] == 'pending' && !flash.ended(room);
      final canAccept =
          pending ||
          (live &&
              room['asking'] == true &&
              !host &&
              room['members'][_me]['yes'] != true);
      final isFormal = room['state'] == 'formal' && !widget.cloud;
      final left = room['expires'] - flash.now;
      final banner = live
          ? (left <= 600000
                ? '即将解散'
                : left <= 3600000
                ? '不足一小时'
                : '闪聊群')
          : '';
      return JadeGlassPageScaffold(
        title: widget.cloud ? '闪聊记录' : room['name'],
        trailing: IconButton(
          onPressed: busy ? null : settings,
          icon: const Icon(Icons.more_horiz),
          tooltip: '群设置',
        ),
        body: SafeArea(
          top: false,
          child: !flash.ended(room) && room['state'] == 'lobby'
              ? lobby(c)
              : Column(
                  children: [
                    if (busy) const LinearProgressIndicator(),
                    if (!widget.cloud)
                      Container(
                        color: p.glassCardBg,
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          vertical: 7,
                          horizontal: 12,
                        ),
                        child: Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              live
                                  ? '⚡ $banner · ${_remaining(room['expires'])}'
                                  : flash.label(room),
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: live && left <= 600000
                                    ? p.dangerFg
                                    : p.accentIcon,
                              ),
                            ),
                            if (canAccept)
                              TextButton(
                                onPressed: busy
                                    ? null
                                    : () => upgrade('accept'),
                                child: const Text('同意加入正式群'),
                              ),
                            if (live &&
                                host &&
                                (room['asking'] == true || left <= 600000))
                              TextButton(
                                onPressed: busy
                                    ? null
                                    : () => upgrade(
                                        room['asking'] == true
                                            ? 'promote'
                                            : 'ask',
                                      ),
                                child: Text(
                                  room['asking'] == true ? '完成升级' : '转正式群',
                                ),
                              ),
                            if (isFormal)
                              TextButton(
                                onPressed: () => Navigator.pushReplacementNamed(
                                  c,
                                  '/groupChatDialog',
                                  arguments: {
                                    'groupId': id,
                                    'groupName': room['name'],
                                  },
                                ),
                                child: const Text('进入正式群'),
                              ),
                          ],
                        ),
                      ),
                    if (searching)
                      TextField(
                        autofocus: true,
                        onChanged: (v) => setState(() => query = v),
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.search),
                          hintText: '搜索已加载的记录',
                          suffixIcon: IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () => setState(() {
                              searching = false;
                              query = '';
                            }),
                          ),
                        ),
                      ),
                    Expanded(child: messages(c)),
                    if (live)
                      compose(c)
                    else
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          widget.cloud
                              ? '仅供浏览 · 升级前的历史记录'
                              : pending
                              ? '请在 ${_time(room['expires'])} 前确认是否留下'
                              : isFormal
                              ? '请进入正式群继续聊天'
                              : '仅可浏览本机历史聊天记录',
                          style: TextStyle(color: p.textSecondary),
                        ),
                      ),
                  ],
                ),
        ),
      );
    },
  );
}

class _Media extends StatefulWidget {
  const _Media({
    super.key,
    required this.msg,
    required this.id,
    required this.cloud,
  });
  final FlashData msg;
  final int id;
  final bool cloud;
  @override
  State<_Media> createState() => _MediaState();
}

class _MediaState extends State<_Media> {
  bool busy = false;
  String get kind => widget.msg['kind'];
  Future<void> open() async {
    if (busy) return;
    setState(() => busy = true);
    File? tmp;
    try {
      final bytes = await flash.media(
        widget.id,
        widget.msg,
        cloud: widget.cloud,
      );
      if (!mounted) return;
      if (kind == 'image') {
        await showAppSheet<void>(
          context: context,
          builder: (c) => AppSheet(
            title: const Text('查看图片'),
            content: InteractiveViewer(
              child: Image.memory(
                bytes,
                cacheWidth: 1440,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const Text('不支持的图片格式'),
              ),
            ),
          ),
        );
      } else if (kind == 'file') {
        final safe = widget.msg['body'].toString().replaceAll(
          RegExp(r'[^a-zA-Z0-9.一-龥_-]'),
          '_',
        );
        final box = context.findRenderObject() as RenderBox;
        await SharePlus.instance.share(
          ShareParams(
            files: [
              XFile.fromData(bytes, mimeType: 'application/octet-stream'),
            ],
            fileNameOverrides: ['闪聊_$safe'],
            sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
          ),
        );
      } else {
        final dir = await getTemporaryDirectory();
        tmp = File(
          '${dir.path}/flash-${_nonce()}.${kind == 'audio' ? 'm4a' : 'mp4'}',
        );
        await tmp.writeAsBytes(bytes);
        if (!mounted) return;
        await showAppSheet<void>(
          context: context,
          builder: (c) => AppSheet(
            title: Text(kind == 'audio' ? '语音消息' : '视频消息'),
            content: _Player(tmp!, kind == 'audio'),
          ),
        );
      }
    } catch (e) {
      if (mounted) _toast(context, e);
    } finally {
      if (tmp != null && await tmp.exists()) await tmp.delete();
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: busy ? null : open,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (busy)
          const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        else
          Icon(switch (kind) {
            'image' => Icons.photo_outlined,
            'video' => Icons.play_circle_outline,
            'audio' => Icons.graphic_eq,
            _ => Icons.description_outlined,
          }, color: JadeGlassPalette.of(context).accentIcon),
        const SizedBox(width: 8),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _preview(widget.msg),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                '${(widget.msg['size'] / 1024).ceil()} KB · ${kind == 'file' ? '另存到本机' : '点击查看'}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Player extends StatefulWidget {
  const _Player(this.file, this.audio);
  final File file;
  final bool audio;
  @override
  State<_Player> createState() => _PlayerState();
}

class _PlayerState extends State<_Player> {
  VideoPlayerController? video;
  AudioPlayer? audio;
  late final Future<void> ready = init();
  Future<void> init() async {
    if (widget.audio) {
      final a = audio = AudioPlayer();
      await a.setFilePath(widget.file.path);
      if (mounted) unawaited(a.play());
    } else {
      final v = video = VideoPlayerController.file(widget.file);
      await v.initialize();
      if (mounted) await v.play();
    }
  }

  @override
  void dispose() {
    video?.dispose();
    audio?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: ready,
    builder: (c, s) {
      if (s.hasError) return const Text('暂时无法播放');
      if (s.connectionState != ConnectionState.done) {
        return const LinearProgressIndicator();
      }
      if (widget.audio) {
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TextButton.icon(
              onPressed: () async {
                await audio?.seek(Duration.zero);
                await audio?.play();
              },
              label: const Text('重播'),
              icon: const Icon(Icons.replay),
            ),
            TextButton(
              onPressed: () => audio?.pause(),
              child: const Text('暂停'),
            ),
          ],
        );
      }
      final v = video!;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AspectRatio(aspectRatio: v.value.aspectRatio, child: VideoPlayer(v)),
          VideoProgressIndicator(v, allowScrubbing: true),
          IconButton(
            onPressed: () => v.value.isPlaying ? v.pause() : v.play(),
            icon: const Icon(Icons.play_circle_rounded),
          ),
        ],
      );
    },
  );
}

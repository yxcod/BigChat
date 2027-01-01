part of 'drive.dart';

class _DriveBrowser extends StatefulWidget {
  const _DriveBrowser();
  @override
  State<_DriveBrowser> createState() => _DriveBrowserState();
}

class _DriveBrowserState extends State<_DriveBrowser> {
  final owner = _me;
  late final q = DriveQueue.forOwner(owner);
  late int revision = q.revision;
  final selected = <String>{};
  final scroll = ScrollController();
  final search = TextEditingController();
  List<DriveItem> items = [];
  List<Data> shares = [];
  List<String> history = [];
  int quota = driveQuota;
  int tab = 0, used = 0, seq = 0;
  String folder = '', filter = '全部', sort = '时间';
  bool loading = true, sent = false, searching = false, busy = false, working = false;
  String? error;
  String get key => '${_key(owner)}.recent';
  JadeGlassPalette get p => JadeGlassPalette.of(context);
  @override
  void initState() {
    super.initState();
    history = (StorageUtil.getString(key) ?? '')
        .split(',')
        .where((x) => x.isNotEmpty)
        .toList();
    q.addListener(changed);
    refresh();
  }

  @override
  void dispose() {
    q.removeListener(changed);
    scroll.dispose();
    search.dispose();
    super.dispose();
  }

  void changed() {
    if (!mounted) return;
    if (q.revision != revision) {
      revision = q.revision;
      refresh();
    }
    if (tab == 3) setState(() {});
  }

  Future<void> refresh() async {
    final n = ++seq;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      if (tab == 2) {
        final rows = await pages(owner, 'shares', {'sent': sent});
        if (n != seq || !mounted) return;
        shares = rows
          ..sort((a, b) => (b['created'] as int).compareTo(a['created']));
      } else {
        int current = 0, total = driveQuota;
        final rows = await pages(owner, 'list', {}, usage: (bytes, limit) {
          current = bytes;
          total = limit;
        });
        if (n != seq || !mounted) return;
        final unique = {for (final row in rows) row['id']: DriveItem(row)};
        items = unique.values.toList()
          ..sort((a, b) => b.created.compareTo(a.created));
        used = current;
        quota = total;
        if (!items.any((e) => e.id == folder && e.state == 'ready')) {
          folder = '';
        }
        selected.removeWhere((id) => !unique.containsKey(id));
      }
    } catch (e) {
      if (n == seq && mounted) error = errorText(e);
    } finally {
      if (mounted && n == seq) setState(() => loading = false);
    }
  }

  Future<void> guard(Future<void> Function() task) async {
    if (busy) return;
    busy = true;
    try {
      await task();
    } catch (e) {
      if (mounted) tip(context, errorText(e));
    } finally {
      busy = false;
    }
  }

  Future<T> runNetwork<T>(Future<T> Function() task) async {
    if (mounted) setState(() => working = true);
    try {
      return await task();
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  void navigate(
    int index, {
    String dir = '',
    String type = '全部',
    bool find = false,
  }) {
    final leavingShares = tab == 2 && index != 2;
    if (scroll.hasClients) scroll.jumpTo(0);
    setState(() {
      tab = index;
      folder = dir;
      filter = type;
      selected.clear();
      search.clear();
      searching = find;
    });
    if (type != '离线' &&
        (leavingShares || index == 2 || error != null || loading)) {
      refresh();
    }
  }

  DriveItem? byId(String id) => items.where((x) => x.id == id).firstOrNull;
  Iterable<DriveItem> get ready => items.where((x) => x.state == 'ready');
  List<DriveItem> get recent => [
    for (final id in history)
      if (byId(id)?.state == 'ready') byId(id)!,
  ];
  String pathOf(DriveItem f) {
    final parts = [f.name], seen = {f.id};
    while (f.parent.isNotEmpty && seen.add(f.parent)) {
      final parent = byId(f.parent);
      if (parent == null) break;
      parts.insert(0, parent.name);
      f = parent;
    }
    return parts.join(' / ');
  }

  Future<String?> destination([Set<String> skip = const {}]) =>
      choose(context, '选择文件夹', [
        ('', Icons.cloud_outlined, '私人云盘 · 根目录'),
        for (final f in ready)
          if (f.folder && !skip.contains(f.id))
            (f.id, Icons.folder_outlined, pathOf(f)),
      ]);
  Future<void> batch(
    String action,
    List<DriveItem> files, [
    Data extra = const {},
  ]) => runNetwork(() async {
    await callDrive(owner, 'batch', {
      'ids': [for (final f in files) f.id],
      'action': action,
      ...extra,
    });
    selected.clear();
    if (action == 'purge' || action == 'trash') {
      for (final f in files) {
        final old = q.offline.where((e) => e.id == f.id).firstOrNull;
        if (old != null) await q.forget(old);
      }
    }
    if (mounted) await refresh();
  });

  Future<void> options(List<DriveItem> files) async {
    if (files.isEmpty) return;
    final f = files.first,
        single = files.length == 1,
        allFiles = files.every((x) => !x.folder);
    final offline = q.offline.where((e) => e.id == f.id).firstOrNull;
    final star = files.every((x) => x.star);
    final key = await choose(
      context,
      single ? f.name : '已选 ${files.length} 项',
      [
        if (filter == '离线') ...[
          if (single) ('export', Icons.download_rounded, '导出到设备'),
          ('forget', Icons.offline_pin_outlined, '移除离线副本'),
        ] else if (f.state == 'trash') ...[
          ('restore', Icons.restore_rounded, '恢复'),
          ('purge', Icons.delete_forever_outlined, '永久删除'),
        ] else ...[
          if (allFiles) ('send', Icons.send_outlined, '分享给好友或群聊'),
          (
            'star',
            star ? Icons.star_rounded : Icons.star_border_rounded,
            star ? '取消收藏' : '加入收藏',
          ),
          if (allFiles) ...[
            if (!single || offline == null)
              ('offline', Icons.offline_pin_outlined, '离线保存'),
            if (single && offline != null)
              ('forget', Icons.remove_circle_outline, '移除离线副本'),
            ('download', Icons.download_rounded, '下载到设备'),
          ],
          if (single) ('rename', Icons.edit_outlined, '重命名'),
          ('vault', Icons.lock_outline, '移入保险箱'),
          ('move', Icons.drive_file_move_outline, '移动到'),
          ('trash', Icons.delete_outline_rounded, '移到回收站'),
        ],
      ],
      subtitle: single
          ? (f.folder
                ? '文件夹 · ${date(f.created)}'
                : '${f.type} · ${sizeText(f.bytes)} · ${date(f.created)}')
          : '批量操作',
    );
    if (!mounted || key == null) return;
    switch (key) {
      case 'vault':
        await vault(files);
      case 'restore':
        await batch(key, files);
      case 'trash':
      case 'purge':
        if (await confirm(
          context,
          key == 'trash' ? '移到回收站？' : '永久删除？',
          key == 'trash'
              ? '关联的分享立即失效。30 天内可恢复文件，回收站仍占用容量。'
              : '将永久删除 ${files.length} 项，无法恢复。好友已转存的副本不受影响。',
          danger: true,
        )) {
          await batch(key, files);
        }
      case 'star':
        await batch(key, files, {'value': !star});
      case 'rename':
        final v = await inputName(context, '重命名', f.name);
        if (v != null && v.isNotEmpty) await batch(key, files, {'name': v});
      case 'move':
        final dir = await destination(files.map((e) => e.id).toSet());
        if (dir != null) await batch(key, files, {'parent': dir});
      case 'send':
        await shareFiles(context, owner, files);
        if (mounted) setState(selected.clear);
      case 'export':
        await export(f);
      case 'forget':
        for (final x in files) {
          await q.forget(x);
        }
        if (mounted) setState(selected.clear);
      case 'offline':
      case 'download':
        for (final x in files) {
          if (!q.offline.any((o) => o.id == x.id)) q.download(x);
        }
        if (mounted) navigate(3);
        if (key == 'download') {
          for (final x in files) {
            final task = q.jobs.where((e) => e.job == x.id).firstOrNull;
            while (mounted && task != null && task.token != null) {
              await Future<void>.delayed(const Duration(milliseconds: 300));
            }
            if (!mounted ||
                _me != owner ||
                ModalRoute.of(context)?.isCurrent != true) {
              return;
            }
            final saved = q.offline.where((o) => o.id == x.id).firstOrNull;
            if (saved != null) await export(saved);
          }
        }
    }
  }

  Future<void> export(DriveItem f) async {
    final local = await q.file(f);
    if (!await local.exists() || _me != owner) {
      throw const TransferFailure('离线文件已失效');
    }
    await const MethodChannel(
      'com.yxcod.bigchat/file_export',
    ).invokeMethod<bool>('saveFile', {
      'sourcePath': local.path,
      'fileName': chatFileExportName(f.name),
    });
  }

  Future<void> add() async {
    final kind = await choose(context, '添加至云盘', [
      ('media', Icons.photo_library_outlined, '照片或视频'),
      ('file', Icons.insert_drive_file_outlined, '选择文件'),
      ('folder', Icons.create_new_folder_outlined, '新建文件夹'),
    ]);
    if (!mounted || kind == null) return;
    if (kind == 'folder') {
      final name = await inputName(context, '新建文件夹');
      if (name == null || name.isEmpty) return;
      await runNetwork(
        () => callDrive(owner, 'folder', {'name': name, 'parent': folder}),
      );
      if (mounted) {
        navigate(1, dir: folder);
        await refresh();
      }
      return;
    }
    final paths = <(String, String)>[];
    if (kind == 'media') {
      final picked = await ImagePicker().pickMultipleMedia();
      for (final x in picked) {
        paths.add((x.path, x.name));
      }
    } else {
      final r = await FilePicker.pickFiles(
        allowMultiple: true,
        withData: false,
      );
      for (final f in r?.files ?? <PlatformFile>[]) {
        if (f.path != null) paths.add((f.path!, f.name));
      }
    }
    if (!mounted || paths.isEmpty || owner != _me) return;
    final dest = await destination();
    if (!mounted || dest == null) return;
    final now = DateTime.now();
    final usedNames = <String>{
      for (final item in ready)
        if (item.parent == dest) item.name.toLowerCase(),
    };
    for (final (path, name) in paths) {
      final shortName = driveDeduplicateName(
        driveDefaultUploadName(name, now: now),
        usedNames,
      );
      q.upload(path, shortName, dest, normalizeName: false);
    }
    navigate(3);
  }

  void mark(DriveItem f) {
    setState(() {
      if (!selected.remove(f.id) && selected.length < 100) selected.add(f.id);
    });
  }

  Future<void> open(DriveItem f) async {
    if (selected.isNotEmpty) {
      mark(f);
      return;
    }
    if (f.state == 'trash') {
      await options([f]);
      return;
    }
    if (f.folder) {
      navigate(1, dir: f.id);
      return;
    }
    if (f.type == '其他') {
      await options([f]);
      return;
    }
    history = ([f.id, ...history.where((x) => x != f.id)]).take(40).toList();
    StorageUtil.setString(key, history.join(','));
    await viewFile(
      context,
      f,
      photos: (tab == 0 ? ready : visible)
          .where((x) => x.type == '照片')
          .toList(),
    );
    if (mounted) setState(() {});
  }

  List<DriveItem> get visible {
    final term = search.text.toLowerCase().trim();
    if (filter == '最近') return recent;
    if (filter == '离线') return q.offline;
    final list = items.where((f) {
      if (filter == '回收站') return f.state == 'trash';
      if (f.state != 'ready') return false;
      if (term.isNotEmpty) {
        return '${f.name} ${date(f.created)} ${f.type}'.toLowerCase().contains(
          term,
        );
      }
      if (filter == '收藏') return f.star;
      if (filter == '全部') return f.parent == folder;
      return f.type == filter;
    }).toList();
    if (sort == '名称') list.sort((a, b) => a.name.compareTo(b.name));
    if (sort == '大小') list.sort((a, b) => b.bytes.compareTo(a.bytes));
    return list;
  }

  Future<void> expandSpace() async {
    await push<void>(context, _CapacityShop(owner: owner, onQuota: (total) {
      if (mounted && owner == _me) setState(() => quota = total);
    }));
    if (mounted && owner == _me) await refresh();
  }

  Future<void> manage() async {
    final trash = items
        .where((x) => x.state == 'trash')
        .fold<int>(0, (n, f) => n + f.bytes);
    final pending = items
        .where((x) => x.state == 'pending')
        .fold<int>(0, (n, f) => n + f.bytes);
    final v = await choose(context, '空间管理 · ${sizeText(used)} / ${sizeText(quota)}', [
      ('expand', Icons.cloud_upload_outlined, '星贝扩容 · 永久增加空间'),
      ('trash', Icons.delete_outline, '回收站 · ${sizeText(trash)} · 保留 30 天'),
      ('pending', Icons.sync, '上传预留 · ${sizeText(pending)} · 24 小时有效'),
      ('offline', Icons.offline_pin_outlined, '离线可用 · ${q.offline.length} 项'),
      ('limit', Icons.settings_outlined, '播放缓存上限 · ${VideoSegments.limit} MB'),
      ('clear', Icons.cleaning_services_outlined, '清理播放缓存（保留离线文件）'),
    ]);
    if (!mounted) return;
    switch (v) {
      case 'expand':
        await expandSpace();
      case 'trash':
        navigate(1, type: '回收站');
      case 'offline':
        navigate(1, type: '离线');
      case 'pending':
        navigate(3);
      case 'limit':
        final x = await choose(context, '本机视频缓存', [
          for (final i in [512, 1024, 2048, 4096])
            ('$i', Icons.storage, '$i MB'),
        ]);
        if (x != null) {
          await StorageUtil.setInt(VideoSegments.limitKey, int.parse(x));
          await VideoSegments.trim();
        }
      case 'clear':
        await VideoSegments.trim(clear: true);
        if (mounted) tip(context, '已清理临时播放缓存');
    }
  }

  Widget row(DriveItem f) {
    final multi = selected.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: JadeGlassCard(
        child: ListTile(
          contentPadding: const EdgeInsets.only(left: 12, right: 4),
          leading: multi
              ? Icon(
                  selected.contains(f.id)
                      ? Icons.check_circle
                      : Icons.circle_outlined,
                  color: p.accentIcon,
                )
              : _Thumb(f, queue: q),
          title: Text(
            '${f.star ? '★ ' : ''}${f.name}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            f.state == 'trash'
                ? '${date(f.data["changed"] + 2592000000)} 移除'
                : '${f.folder ? "文件夹" : sizeText(f.bytes)} · ${date(f.created)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: p.textSecondary, fontSize: 12),
          ),
          onLongPress: () => mark(f),
          onTap: () => guard(() => open(f)),
          trailing: multi
              ? null
              : Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: _driveCircleBtn(
                    context,
                    Icons.more_horiz_rounded,
                    () => guard(() => options([f])),
                    tooltip: '更多操作',
                    size: 32,
                  ),
                ),
        ),
      ),
    );
  }

  Widget poster(DriveItem f) => Expanded(
    child: GestureDetector(
      onTap: () => guard(() => open(f)),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(
          children: [
            SizedBox(
              height: 119,
              width: double.infinity,
              child: _Thumb(f, cover: true, queue: q, showPlayBadge: false),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Color(0xbe081b1b)],
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(
                        f.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        '${f.type} · ${sizeText(f.bytes)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (f.type == '视频')
              const Positioned(
                right: 10,
                top: 10,
                child: Icon(Icons.play_circle_fill, color: Colors.white),
              ),
          ],
        ),
      ),
    ),
  );
  Future<void> vault([List<DriveItem>? incoming]) async {
    await push(context,_VaultPage(owner:owner,source:items, incoming:incoming));
    if(!mounted)return;
    selected.clear();
    await refresh();
  }
  List<Widget> home() {
    final media = recent
        .where((e) => ['照片', '视频'].contains(e.type))
        .take(2)
        .toList();
    return [
      DriveBanner(used: used, quota: quota, onTap: () => guard(manage)),
      gap,
      JadeGlassCard(child: ListTile(
        leading: Icon(Icons.lock_person_rounded,color:ShopSkin.of(context).spec.accent(p.isDark)),
        title: Text('隐私保险箱',style:TextStyle(color:p.textPrimary)),
        subtitle:Text('直接上传 · 端到端加密',style:TextStyle(color:p.textSecondary)),
        trailing:const Icon(Icons.chevron_right_rounded),
        onTap:()=>guard(()=>vault()),
      )),
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        children: [
          TextButton.icon(
            onPressed: () => _showDriveGuide(context),
            icon: const Icon(Icons.menu_book_rounded, size: 18),
            label: const Text('安全手册'),
          ),
          TextButton.icon(
            onPressed: () => guard(expandSpace),
            icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
            label: const Text('星贝扩容'),
          ),
        ],
      ),
      gap,
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final type in symbols.keys.skip(1))
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(17),
                onTap: () => navigate(1, type: type),
                child: Column(
                  children: [
                    gem(type),
                    const SizedBox(height: 6),
                    Text(type, style: const TextStyle(fontSize: 13)),
                  ],
                ),
              ),
            ),
        ],
      ),
      if (recent.isNotEmpty) ...[
        line(
          '最近浏览',
          _drivePill(context, '全部 ›', () => navigate(1, type: '最近')),
        ),
        if (media.isEmpty)
          row(recent.first)
        else
          Row(spacing: 10, children: media.map(poster).toList()),
      ],
      line(
        '我的文件',
        _drivePill(context, '查看全部 ›', () => navigate(1)),
      ),
      if (ready.isEmpty && !loading && error == null)
        JadeGlassCard(
          child: ListTile(
            leading: _driveIconBadge(
              context,
              Icons.cloud_upload_outlined,
              size: 40,
              iconSize: 20,
            ),
            title: const Text('上传第一个文件'),
            subtitle: const Text('可选择照片、视频或文件'),
            trailing: Icon(
              Icons.chevron_right_rounded,
              color: p.textSecondary,
            ),
            onTap: () => guard(add),
          ),
        ),
      ...ready.take(5).map(row),
    ];
  }

  List<Widget> fileHead() => [
    if (searching)
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: TextField(
          controller: search,
          autofocus: true,
          decoration: _driveInputDecoration(
            context,
            hint: '搜索名称、类型或日期',
            icon: Icons.search_rounded,
          ),
          onChanged: (_) => setState(() {}),
        ),
      ),
    if (folder.isNotEmpty)
      Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _drivePill(
            context,
            byId(folder)?.name ?? '返回上级',
            () => navigate(1, dir: byId(folder)?.parent ?? ''),
            icon: Icons.subdirectory_arrow_left_rounded,
          ),
        ),
      ),
    if (!searching &&
        folder.isEmpty &&
        ['全部', ...symbols.keys].contains(filter))
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final type in ['全部', ...symbols.keys.skip(1)])
            _drivePill(
              context,
              type,
              () => navigate(1, type: type),
              selected: type == filter,
            ),
        ],
      ),
    if (filter == '回收站') const Text('回收站文件保留 30 天并占用云盘空间，恢复文件不会恢复分享。'),
    if (selected.isNotEmpty)
      line(
        '已选 ${selected.length} 项',
        Wrap(
          spacing: 6,
          children: [
            _drivePill(context, '取消', () => setState(selected.clear)),
            _drivePill(
              context,
              '操作',
              () => guard(
                () => options(
                  visible.where((x) => selected.contains(x.id)).toList(),
                ),
              ),
              selected: true,
            ),
          ],
        ),
      )
    else
      line(
        searching ? '搜索结果' : filter,
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _drivePill(
              context,
              '$sort ↓',
              () async {
                final next = await choose(context, '排序方式', [
                  ('时间', Icons.schedule_rounded, '最近上传'),
                  ('名称', Icons.sort_by_alpha_rounded, '文件名称'),
                  ('大小', Icons.storage_rounded, '从大到小'),
                ]);
                if (mounted && next != null) setState(() => sort = next);
              },
            ),
            _driveCircleBtn(
              context,
              Icons.search_rounded,
              () => navigate(1, find: true),
              tooltip: '查找',
              size: 34,
            ),
          ],
        ),
      ),
  ];
  Widget shareRow(Data g) {
    final f = DriveItem(g['item']);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: JadeGlassCard(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              sent
                  ? '发给${g["scope"] == "group" ? "群聊" : "好友"} ${g["target"]}'
                  : '来自 ${g["owner"]}',
              style: TextStyle(
                color: p.accentIcon,
                fontWeight: FontWeight.w600,
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: _Thumb(f, token: g['token'] as String?),
              title: Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(
                '${g["copy"] ? "可转存" : "仅查看"} · ${sizeText(f.bytes)}',
              ),
              onTap: () => guard(() async {
                await push(context, _Shared(g['token']));
                if (mounted) await refresh();
              }),
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    g['expires'] == 0 ? '长期有效' : '${date(g["expires"])} 到期',
                    style: TextStyle(color: p.textSecondary, fontSize: 12),
                  ),
                ),
                if (sent)
                  _drivePill(
                    context,
                    '撤回',
                    () => guard(() async {
                      if (await confirm(
                        context,
                        '撤回分享？',
                        '对方已转存的副本仍然保留。',
                        danger: true,
                      )) {
                        await runNetwork(
                          () => callDrive(owner, 'revoke', {
                            'token': g['token'],
                          }),
                        );
                        if (mounted) await refresh();
                      }
                    }),
                    icon: Icons.undo_rounded,
                    danger: true,
                  )
                else
                  Icon(Icons.chevron_right_rounded, color: p.textSecondary),
              ],
            ),
          ],
        ),
      ),
    );
  }

  IconData _transferFileIcon(String name) => switch (driveType(name)) {
    '照片' => Icons.image_outlined,
    '视频' => Icons.smart_display_outlined,
    '文档' => Icons.description_outlined,
    _ => Icons.insert_drive_file_outlined,
  };

  Widget _transferActionChip({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    bool danger = false,
  }) {
    final color = danger ? p.dangerFg : p.accentIcon;
    final bg = danger
        ? p.dangerFg.withValues(alpha: p.isDark ? 0.16 : 0.10)
        : p.softChipBg;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: danger
                    ? p.dangerFg.withValues(alpha: 0.25)
                    : p.softChipBorder,
                width: 0.9,
              ),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 17, color: color),
          ),
        ),
      ),
    );
  }

  Widget task(DriveTask t) {
    final int total = t.data['size'] ?? 0;
    final double? progress = total > 0
        ? (t.bytes / total).clamp(0.0, 1.0)
        : t.token == null
        ? 0
        : null;
    final int percent = total > 0 ? ((t.bytes * 100) / total).floor().clamp(0, 100) : 0;
    final bool hasErr = t.error != null || t.state.contains('失败');
    final Color statusFg = hasErr
        ? p.dangerFg
        : t.done || t.token != null
        ? p.accentIcon
        : p.textSecondary;
    final Color statusBg = hasErr
        ? p.dangerFg.withValues(alpha: p.isDark ? 0.16 : 0.10)
        : t.done || t.token != null
        ? p.accentIcon.withValues(alpha: p.isDark ? 0.18 : 0.11)
        : p.softChipBg;

    final String sizeSummary = total > 0
        ? (t.done
              ? sizeText(total)
              : '${sizeText(t.bytes)} / ${sizeText(total)}')
        : (t.bytes > 0 ? sizeText(t.bytes) : '等待计算');
    final String speedEta = t.token != null && t.speed > 0 && total > 0
        ? '${sizeText(t.speed)}/s · 剩余 ${max(0, (total - t.bytes) ~/ t.speed)} 秒'
        : t.token != null
        ? '正在传输...'
        : '点击右侧继续';

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: JadeGlassCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _driveIconBadge(
                  context,
                  _transferFileIcon(t.name),
                  size: 40,
                  iconSize: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${t.upload ? '上传' : '离线'} · $sizeSummary',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12,
                          height: 1.25,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8.5,
                    vertical: 3.5,
                  ),
                  decoration: BoxDecoration(
                    color: statusBg,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    t.state,
                    style: TextStyle(
                      color: statusFg,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      height: 1.15,
                    ),
                  ),
                ),
              ],
            ),
            if (!t.done) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  minHeight: 5,
                  value: progress,
                  color: hasErr ? p.dangerFg : p.accentIcon,
                  backgroundColor: p.softChipBg,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      speedEta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  if (total > 0) ...[
                    const SizedBox(width: 8),
                    Text(
                      '$percent%',
                      style: TextStyle(
                        color: p.accentIcon,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                  const SizedBox(width: 10),
                  _transferActionChip(
                    icon: t.token != null
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    tooltip: t.token != null ? '暂停传输' : '继续传输',
                    onTap: () {
                      if (t.token != null) {
                        q.pause(t);
                      } else {
                        q.run(t);
                      }
                    },
                  ),
                  if (t.token == null) ...[
                    const SizedBox(width: 6),
                    _transferActionChip(
                      icon: Icons.close_rounded,
                      tooltip: '移除任务',
                      danger: true,
                      onTap: () => guard(() async {
                        if (await confirm(
                          context,
                          '取消传输？',
                          '将移除此任务和上传预留。',
                        )) {
                          await q.remove(t);
                        }
                      }),
                    ),
                  ],
                ],
              ),
            ] else ...[
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (!t.upload)
                    _transferActionChip(
                      icon: Icons.save_alt_rounded,
                      tooltip: '导出到设备',
                      onTap: () =>
                          guard(() => export(DriveItem(t.data['item']))),
                    ),
                  if (t.token == null) ...[
                    if (!t.upload) const SizedBox(width: 6),
                    _transferActionChip(
                      icon: Icons.close_rounded,
                      tooltip: '移除任务',
                      onTap: () => guard(() => q.remove(t)),
                    ),
                  ],
                ],
              ),
            ],
            if (t.error != null) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: p.dangerFg.withValues(alpha: p.isDark ? 0.16 : 0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      size: 15,
                      color: p.dangerFg,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        t.error!,
                        style: TextStyle(
                          color: p.dangerFg,
                          fontSize: 12,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> transfers() {
    final reserved = items
        .where(
          (e) =>
              e.state == 'pending' &&
              !q.jobs.any((j) => j.data['reserved'] == e.id),
        )
        .toList();
    final activeCount = q.jobs.where((j) => !j.done).length;
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(2, 2, 2, 12),
        child: Row(
          children: [
            Text(
              '传输任务',
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (q.jobs.isNotEmpty) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: p.softChipBg,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: p.softChipBorder, width: 0.8),
                ),
                child: Text(
                  activeCount > 0 ? '进行中 $activeCount' : '共 ${q.jobs.length} 项',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
            const Spacer(),
            _drivePill(
              context,
              '上传文件',
              () => guard(add),
              icon: Icons.cloud_upload_outlined,
              selected: true,
            ),
          ],
        ),
      ),
      JadeGlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(
          children: [
            _driveIconBadge(
              context,
              Icons.wifi_rounded,
              size: 36,
              iconSize: 18,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '仅用 Wi-Fi 上传',
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '网络切换时自动暂停，重连后手动继续',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Switch.adaptive(
              value: q.wifiOnly,
              onChanged: q.setWifiOnly,
              activeTrackColor: p.accentIcon,
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      if (q.jobs.isEmpty && reserved.isEmpty)
        JadeGlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
          child: Column(
            children: [
              _driveIconBadge(
                context,
                Icons.swap_vert_rounded,
                size: 52,
                iconSize: 26,
              ),
              const SizedBox(height: 12),
              Text(
                '暂无传输任务',
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '上传或离线保存的文件进度会显示在这里',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 12.5,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ...q.jobs.map(task),
      if (reserved.isNotEmpty) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
          child: Text(
            '其他设备预留',
            style: TextStyle(
              color: p.textSecondary,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        for (final f in reserved)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: JadeGlassCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  _driveIconBadge(
                    context,
                    _transferFileIcon(f.name),
                    size: 38,
                    iconSize: 19,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          f.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '其他预留 · ${sizeText(f.bytes)}',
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
                  _drivePill(
                    context,
                    '取消',
                    () => guard(() async {
                      if (await confirm(
                        context,
                        '取消预留？',
                        '其他设备上的该上传也会停止。',
                      )) {
                        await batch('cancel', [f]);
                      }
                    }),
                    danger: true,
                  ),
                ],
              ),
            ),
          ),
      ],
    ];
  }
  bool get inner =>
      tab == 1 &&
      (folder.isNotEmpty || searching || filter != '全部' || selected.isNotEmpty);
  void back() {
    if (selected.isNotEmpty) {
      setState(selected.clear);
      return;
    }
    if (inner) {
      navigate(1, dir: byId(folder)?.parent ?? '');
      return;
    }
    if (tab != 0) {
      navigate(0);
      return;
    }
    Navigator.maybePop(context);
  }

  @override
  Widget build(BuildContext context) {
    final data = tab == 1 ? visible : <DriveItem>[];
    final grid =
        tab == 1 &&
        ['照片', '视频'].contains(filter) &&
        !searching &&
        selected.isEmpty;
    final count = tab == 2
        ? shares.length
        : grid
        ? (data.length + 2) ~/ 3
        : data.length;
    final skin = ShopSkin.of(context);
    final accent = skin.spec.accent(p.isDark);
    final head = <Widget>[
      if (loading || working)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              minHeight: 3,
              color: accent,
              backgroundColor: accent.withValues(alpha: 0.14),
            ),
          ),
        ),
      if (error != null && filter != '离线')
        JadeGlassCard(
          child: ListTile(
            title: Text(error!),
            trailing: _driveCircleBtn(
              context,
              Icons.refresh_rounded,
              refresh,
              tooltip: '刷新',
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: _drivePill(
                  context,
                  '查看离线文件',
                  () => navigate(1, type: '离线'),
                ),
              ),
            ),
          ),
        ),
      if (tab == 0) ...home(),
      if (tab == 1) ...fileHead(),
      if (tab == 2) ...[
        JadeGlassCard(
          radius: 18,
          padding: const EdgeInsets.all(4),
          child: Row(
            children: [
              for (final x in [false, true])
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      sent = x;
                      shares = [];
                      refresh();
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        gradient: sent == x
                            ? LinearGradient(
                                colors: skin.suite > 0
                                    ? [
                                        accent.withValues(
                                          alpha: p.isDark ? 0.34 : 0.16,
                                        ),
                                        skin.spec.highlight.withValues(
                                          alpha: p.isDark ? 0.20 : 0.24,
                                        ),
                                      ]
                                    : [
                                        p.tealTileBg,
                                        p.tealTileBg.withValues(alpha: 0.72),
                                      ],
                              )
                            : null,
                        border: sent == x
                            ? Border.all(
                                color: (skin.suite > 0
                                        ? skin.spec.highlight
                                        : accent)
                                    .withValues(alpha: 0.40),
                                width: 1,
                              )
                            : null,
                      ),
                      child: Text(
                        x ? '发出的' : '收到的',
                        style: TextStyle(
                          color: sent == x ? accent : p.textSecondary,
                          fontSize: 13.5,
                          fontWeight: sent == x
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        gap,
      ],
      if (tab == 3) ...transfers(),
      if ((tab == 1 || tab == 2) && count == 0 && !loading && error == null)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 64),
          child: Center(
            child: Text(
              tab == 1 ? '这里还没有文件' : '暂无有效分享',
              style: TextStyle(color: p.textSecondary),
            ),
          ),
        ),
    ];
    return PopScope(
      canPop: tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) back();
      },
      child: JadeGlassPageScaffold(
        title: ['私人云盘', '我的文件', '好友分享', '传输记录'][tab],
        onBack: back,
        trailing: tab <= 1
            ? _driveCircleBtn(
                context,
                Icons.add_rounded,
                () => guard(add),
                tooltip: '上传或新建文件夹',
                primary: true,
                themedKind: ShopThemedIconKind.plus,
                size: 38,
              )
            : null,
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              Expanded(
                child: RefreshIndicator(
                  onRefresh: refresh,
                  child: ListView.builder(
                    controller: scroll,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 15,
                      vertical: 10,
                    ),
                    itemCount: head.length + count,
                    itemBuilder: (c, i) {
                      if (i < head.length) return head[i];
                      final n = i - head.length;
                      if (tab == 2) return shareRow(shares[n]);
                      if (!grid) return row(data[n]);
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: Row(
                          spacing: 5,
                          children: [
                            for (int j = n * 3; j < n * 3 + 3; j++)
                              Expanded(
                                child: j >= data.length
                                    ? const SizedBox()
                                    : GestureDetector(
                                        onTap: () => guard(() => open(data[j])),
                                        onLongPress: () => mark(data[j]),
                                        child: AspectRatio(
                                          aspectRatio: 1,
                                          child: ClipRRect(
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                            child: _Thumb(
                                              data[j],
                                              cover: true,
                                              queue: q,
                                            ),
                                          ),
                                        ),
                                      ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 9),
                child: JadeGlassCard(
                  radius: 36,
                  padding: const EdgeInsets.all(5),
                  child: Row(
                    children: [
                      for (int n = 0; n < 4; n++)
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(28),
                            onTap: () => navigate(n),
                            child: AnimatedContainer(
                              duration: MediaQuery.disableAnimationsOf(context)
                                  ? Duration.zero
                                  : const Duration(milliseconds: 220),
                              padding: const EdgeInsets.symmetric(vertical: 7),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(28),
                                gradient: tab == n
                                    ? LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: skin.suite > 0
                                            ? [
                                                accent.withValues(
                                                  alpha: p.isDark ? 0.32 : 0.16,
                                                ),
                                                skin.spec.highlight.withValues(
                                                  alpha: p.isDark ? 0.18 : 0.24,
                                                ),
                                              ]
                                            : [
                                                accent.withValues(alpha: .15),
                                                accent.withValues(alpha: .08),
                                              ],
                                      )
                                    : null,
                                border: tab == n
                                    ? Border.all(
                                        color: (skin.suite > 0
                                                ? skin.spec.highlight
                                                : accent)
                                            .withValues(alpha: 0.36),
                                        width: 0.9,
                                      )
                                    : null,
                              ),
                              child: Column(
                                children: [
                                  n == 2
                                      ? ShopThemedIcon(
                                          kind: ShopThemedIconKind.friends,
                                          fallback: Icons.people_outline,
                                          size: 22,
                                          active: tab == n,
                                          color: tab == n
                                              ? accent
                                              : p.textSecondary,
                                        )
                                      : Icon(
                                          [
                                            Icons.cloud_outlined,
                                            Icons.folder_outlined,
                                            Icons.people_outline,
                                            Icons.swap_vert_rounded,
                                          ][n],
                                          size: 22,
                                          color: tab == n
                                              ? accent
                                              : p.textSecondary,
                                        ),
                                  const SizedBox(height: 2),
                                  Text(
                                    ['云盘', '文件', '分享', '传输'][n],
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: tab == n
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: tab == n
                                          ? accent
                                          : p.textSecondary,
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
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Thumb extends StatefulWidget {
  final DriveItem f;
  final bool cover;
  final DriveQueue? queue;
  final String? token;
  final bool showPlayBadge;
  const _Thumb(
    this.f, {
    this.cover = false,
    this.queue,
    this.token,
    this.showPlayBadge = true,
  });

  @override
  State<_Thumb> createState() => _ThumbState();
}

class _ThumbState extends State<_Thumb> {
  Future<String?>? _videoCoverFuture;
  String? _videoCoverPath;
  String? _resolvedKey;

  @override
  void initState() {
    super.initState();
    _syncVideoCover();
  }

  @override
  void didUpdateWidget(covariant _Thumb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.f.id != widget.f.id ||
        oldWidget.f.state != widget.f.state ||
        oldWidget.token != widget.token) {
      _syncVideoCover();
    }
  }

  void _syncVideoCover() {
    final f = widget.f;
    if (f.state != 'ready' || f.type != '视频') {
      _videoCoverFuture = null;
      _videoCoverPath = null;
      _resolvedKey = null;
      return;
    }
    final url = f.url(token: widget.token);
    if (_resolvedKey == url &&
        (_videoCoverPath != null || _videoCoverFuture != null)) {
      return;
    }
    _resolvedKey = url;
    final mem = VideoThumbnailCache.peek(url);
    if (mem != null) {
      _videoCoverPath = mem;
      _videoCoverFuture = Future<String?>.value(mem);
      return;
    }
    _videoCoverPath = null;
    _videoCoverFuture = _resolveVideoCover(f, url).then((path) {
      if (mounted && _resolvedKey == url && path != null) {
        setState(() => _videoCoverPath = path);
      }
      return path;
    });
  }

  Future<String?> _resolveVideoCover(DriveItem f, String url) async {
    final queue = widget.queue;
    if (queue != null && widget.token == null) {
      try {
        final stored = queue.offline.where((o) => o.id == f.id).firstOrNull;
        if (stored != null) {
          final local = await queue.file(stored);
          if (await local.exists() && await local.length() > 0) {
            final seeded = await VideoThumbnailCache.seedFromLocalVideo(
              localPath: local.path,
              targetUrl: url,
            );
            if (seeded != null) return seeded;
          }
        }
      } catch (_) {}
    }
    return VideoThumbnailCache.resolve(url);
  }

  Widget _playBadge() {
    final size = widget.cover ? 34.0 : 20.0;
    return Center(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.45),
          shape: BoxShape.circle,
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.85),
            width: widget.cover ? 1.4 : 1.0,
          ),
        ),
        child: Icon(
          Icons.play_arrow_rounded,
          color: Colors.white,
          size: widget.cover ? 22 : 14,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext c) {
    final f = widget.f;
    final cover = widget.cover;
    final fallback = ColoredBox(
      color: JadeGlassPalette.of(c).tealTileBg,
      child: Center(child: gem(f.type)),
    );
    Widget child = gem(f.type);
    if (f.state == 'ready' && f.type == '照片') {
      final url = f.url(token: widget.token, thumb: true);
      child = Image.network(
        AppConfig.requestUrl(url),
        headers: AppConfig.mediaHeaders(url),
        cacheWidth: cover ? 480 : 116,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback,
      );
    } else if (f.state == 'ready' && f.type == '视频') {
      final path = _videoCoverPath;
      if (path != null) {
        child = Stack(
          fit: StackFit.expand,
          children: [
            Image.file(
              File(path),
              fit: BoxFit.cover,
              cacheWidth: cover ? 480 : 140,
              errorBuilder: (_, _, _) => fallback,
            ),
            if (widget.showPlayBadge) _playBadge(),
          ],
        );
      } else {
        child = FutureBuilder<String?>(
          future: _videoCoverFuture,
          builder: (_, s) => s.data == null
              ? fallback
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.file(
                      File(s.data!),
                      fit: BoxFit.cover,
                      cacheWidth: cover ? 480 : 140,
                      errorBuilder: (_, _, _) => fallback,
                    ),
                    if (widget.showPlayBadge) _playBadge(),
                  ],
                ),
        );
      }
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(cover ? 0 : 12),
      child: SizedBox(
        width: cover ? double.infinity : 43,
        height: cover ? double.infinity : 43,
        child: child,
      ),
    );
  }
}

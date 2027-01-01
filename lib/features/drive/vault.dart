part of 'drive.dart';

String _slot(String owner) => 'vault.1.${hashKey(_key(owner))}';

Future<String?> _secret(
  BuildContext c,
  String title, {
  bool numeric = false,
}) async {
  String value = '';
  return showAppDialog<String>(
    context: c,
    builder: (ctx) => AppDialog(
      title: Text(title),
      content: TextField(
        autofocus: true,
        obscureText: true,
        enableSuggestions: false,
        autocorrect: false,
        keyboardType: numeric
            ? TextInputType.number
            : TextInputType.visiblePassword,
        inputFormatters: numeric
            ? [FilteringTextInputFormatter.digitsOnly]
            : null,
        decoration: _driveInputDecoration(
          ctx,
          hint: numeric ? '至少 6 位数字' : '请输入',
          icon: Icons.key,
        ),
        onChanged: (s) => value = s,
      ),
      actions: [
        AppModalAction(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('取消'),
        ),
        AppModalAction(
          onPressed: () => Navigator.pop(ctx, value),
          child: const Text('确定'),
        ),
      ],
    ),
  );
}

Future<bool> _bindVault(BuildContext c, String owner, Uint8List key) async {
  final pin = await _secret(c, '设置独立保险箱密码', numeric: true);
  if (!c.mounted || pin == null) return false;
  if (pin.length < 6) throw const TransferFailure('保险箱密码至少 6 位');
  if (pin != await _secret(c, '再次输入保险箱密码', numeric: true)) {
    throw const TransferFailure('两次输入不一致');
  }
  final salt = DriveQueue.requestId();
  final bind = await VaultCrypto.derive(pin, salt);
  final protected = await VaultCrypto.wrap(bind, key, 'pin:$owner');
  if (!c.mounted) return false;
  await _device.write(
    key: _slot(owner),
    value: jsonEncode({'salt': salt, 'wrapped': protected}),
  );
  await _device.delete(key: '${_slot(owner)}.bio');
  await _device.delete(key: '${_slot(owner)}.fails');
  return true;
}

class _VaultPage extends StatefulWidget {
  const _VaultPage({required this.owner, required this.source, this.incoming});
  final String owner;
  final List<DriveItem> source;
  final List<DriveItem>? incoming;
  @override
  State<_VaultPage> createState() => _VaultState();
}

class _VaultState extends State<_VaultPage> with WidgetsBindingObserver {
  String get owner => widget.owner;
  final session = GlobalUtil().token;
  String get slot => _slot(owner);
  Uint8List? root;
  String? recovery;
  String device = '';
  Future<void> status() async {
    final data = await request('Status');
    recovery = data['recovery'];
    device = await _device.read(key: '$slot.device') ?? '';
    if (device.isNotEmpty &&
        recovery!.isNotEmpty &&
        data['deviceHash'] is String &&
        hashKey(device) != data['deviceHash']) {
      for (final suffix in ['', '.bio', '.device', '.fails']) {
        await _device.delete(key: '$slot$suffix');
      }
      device = '';
    }
  }

  String dir = '', message = '', query = '';
  bool busy = false,
      trash = false,
      cover = false,
      external = false,
      stopped = false;
  final selected = <String>{};
  List<DriveItem> items = [];
  VideoSegments? playback;
  CancelToken? upload;
  bool get current =>
      mounted && !stopped && owner == _me && session == GlobalUtil().token;
  void check() {
    if (!current) throw const TransferFailure('请重新打开保险箱');
  }

  Data get auth {
    check();
    return {'vault': device};
  }

  Future<Data> request(String op, [Data data = const {}]) async {
    check();
    final r = await callDrive(owner, 'vault$op', {
      if (root != null) ...auth,
      ...data,
    });
    check();
    return r;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (Platform.isAndroid || Platform.isIOS) {
      unawaited(
        const MethodChannel('drive/privacy').invokeMethod<void>('protect'),
      );
    }
    run(() async {
      await status();
    });
  }

  void clear() {
    stopped = true;
    upload?.cancel();
    playback?.close();
    root?.fillRange(0, root!.length, 0);
    root = null;
    items = [];
  }

  @override
  void dispose() {
    clear();
    WidgetsBinding.instance.removeObserver(this);
    if (Platform.isAndroid || Platform.isIOS) {
      unawaited(
        const MethodChannel('drive/privacy').invokeMethod<void>('release'),
      );
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!current) return;
    setState(() => cover = state != AppLifecycleState.resumed);
    if ((state == AppLifecycleState.paused ||
            state == AppLifecycleState.hidden) &&
        !external) {
      final route = ModalRoute.of(context);
      clear();
      if (route?.isActive == true) {
        Navigator.of(context).popUntil((r) => r == route || r.isFirst);
        if (route!.isCurrent) Navigator.pop(context);
      }
    }
  }

  Future<void> run(Future<void> Function() job) async {
    if (busy || !current) return;
    setState(() {
      busy = true;
      message = '';
    });
    try {
      await job();
    } catch (e) {
      if (current) {
        message = errorText(e);
        if (root != null) {
          try {
            await refresh();
          } catch (_) {
            items = [];
          }
        }
      }
    } finally {
      if (current) setState(() => busy = false);
    }
  }

  Future<void> unlock(String mode) async {
    Uint8List? key;
    if (mode == 'create') {
      final password = await _secret(context, '验证全信登录密码');
      if (password == null || password.isEmpty) return;
      check();
      key = VaultCrypto.random();
      final backup = VaultCrypto.random();
      if (!mounted) return;
      final code = base64UrlEncode(backup);
      final saved = await showAppDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (c) => AppDialog(
          title: const Text('请单独保存恢复密钥'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('请将下方密钥保存在安全的地方。失去旧设备和密钥后，全信也无法恢复资料。'),
              gap,
              SelectableText(
                code,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          actions: [
            AppModalAction(
              onPressed: () => Navigator.pop(c),
              child: const Text('取消'),
            ),
            AppModalAction(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('已妥善保存'),
            ),
          ],
        ),
      );
      if (saved != true || !current) return;
      final wrapped = await VaultCrypto.wrap(backup, key, 'recovery:$owner');
      if (!mounted || !current || !await _bindVault(context, owner, key)) {
        return;
      }
      device = DriveQueue.requestId();
      await _device.write(key: '$slot.device', value: device);
      await request('Create', {
        'password': password,
        'masterProof': VaultCrypto.proof(key),
        'vault': device,
        'recovery': wrapped,
      });
      recovery = wrapped;
    } else if (mode == 'recover') {
      final code = await _secret(context, '输入恢复密钥');
      if (code == null) return;
      try {
        key = await VaultCrypto.unwrap(
          base64Url.decode(code.trim()),
          recovery!,
          'recovery:$owner',
        );
      } catch (_) {
        throw const TransferFailure('恢复密钥不正确');
      }
      if (!mounted || !current || !await _bindVault(context, owner, key)) {
        return;
      }
      device = DriveQueue.requestId();
      await _device.write(key: '$slot.device', value: device);
      await request('Recover', {
        'device': device,
        'masterProof': VaultCrypto.proof(key),
      });
    } else {
      key = await verify();
      if (key == null) return;
    }
    check();
    root = key;
    await refresh();
    if ((StorageUtil.getString(journal) ?? '').isNotEmpty) {
      await resumeMoves();
      return;
    }
    if (mounted && widget.incoming != null && current) {
      final ok = await confirm(
        context,
        '移入隐私保险箱？',
        '已有分享将撤销。历史备份、已下载或他人转存的副本不受影响。共用文件需先分离，可能耗时较长。',
      );
      if (ok && current) await move(widget.incoming!, true);
    }
  }

  Future<Uint8List?> verify({bool pinOnly = false}) async {
    final saved = await _device.read(key: slot);
    if (saved == null) throw const TransferFailure('新设备请在登录页扫码换机，或使用恢复密钥');
    final bio = await _device.containsKey(key: '$slot.bio');
    if (!pinOnly && bio) {
      try {
        if (await LocalAuthentication().authenticate(
          localizedReason: '解锁隐私保险箱',
          biometricOnly: true,
        )) {
          return VaultCrypto.parse((await _device.read(key: '$slot.bio'))!);
        }
      } catch (_) {
        /* Offer independent PIN if unavailable. */
      }
    }
    final failKey = '$slot.fails';
    int fails = int.tryParse(await _device.read(key: failKey) ?? '') ?? 0;
    if (fails >= 5) throw const TransferFailure('密码已连续输错 5 次，请使用恢复密钥');
    check();
    if (!mounted) return null;
    final pin = await _secret(context, '输入保险箱密码', numeric: true);
    if (pin == null) return null;
    final map = jsonDecode(saved);
    final secret = await VaultCrypto.derive(pin, map['salt']);
    try {
      final key = await VaultCrypto.unwrap(
        secret,
        map['wrapped'],
        'pin:$owner',
      );
      await _device.delete(key: failKey);
      return key;
    } on secure.SecretBoxAuthenticationError {
      await _device.write(key: failKey, value: '${++fails}');
      if (fails >= 5 && current) {
        await _device.delete(key: '$slot.bio');
        clear();
        final nav = GlobalNavigatorKey.navigatorState;
        AppConfig.setDriveTicket(null, null);
        WebSocketManager().disconnect();
        PushNotificationService.instance.endSession();
        GlobalUtil().resetSessionState();
        await StorageUtil.clearAuthenticatedSession();
        if (nav != null && nav.mounted) {
          nav.pushNamedAndRemoveUntil('/login', (_) => false);
        }
      }
      throw TransferFailure('保险箱密码错误，还可尝试 ${5 - fails} 次');
    }
  }

  Future<String> box(Data meta) =>
      VaultCrypto.wrap(root!, utf8.encode(jsonEncode(meta)), 'meta:$owner');
  Future<void> refresh() async {
    final rows = await pages(owner, 'vaultList', auth);
    final all = <DriveItem>[];
    for (final r in rows) {
      check();
      final decoded = jsonDecode(
        utf8.decode(await VaultCrypto.unwrap(root!, r['box'], 'meta:$owner')),
      );
      all.add(DriveItem({...r, 'name': decoded['name'], 'meta': decoded}));
    }
    check();
    items = all;
    selected.clear();
    setState(() {});
  }

  bool sortByName = false;
  bool moving = false, pauseRequested = false;
  String get journal => '$slot.pending';
  Future<void> resumeMoves() async {
    final encoded = StorageUtil.getString(journal);
    if (encoded == null || encoded.isEmpty) return;
    final data = jsonDecode(
      utf8.decode(await VaultCrypto.unwrap(root!, encoded, 'moves:$owner')),
    );
    if (!mounted || !current) return;
    final action = await choose(context, '有未完成的移动任务', [
      ('resume', Icons.play_arrow, '继续移动'),
      ('later', Icons.pause, '稍后处理'),
    ], subtitle: '未移动的文件仍保留原保护方式，原分享可能依然有效。');
    if (action == 'resume') {
      await execute(
        data['into'],
        data['dest'],
        Map<String, String>.from(data['parents']),
      );
    } else {
      message = '移动任务未完成，请从安全管理继续。';
    }
  }

  Future<void> move(List<DriveItem> picked, bool into) async {
    if ((StorageUtil.getString(journal) ?? '').isNotEmpty) {
      await resumeMoves();
      return;
    }
    if (!into &&
        !await confirm(context, '移出隐私保险箱？', '文件将由服务器管理解密密钥，可以重新分享。原分享不会恢复。')) {
      return;
    }
    check();
    final source = into ? widget.source : items;
    final target = into ? items : widget.source;
    if (!mounted) return;
    final dest = await choose(context, '选择目标位置', [
      ('root', Icons.home_outlined, into ? '保险箱根目录' : '普通云盘根目录'),
      for (final f in target.where((e) => e.folder && e.state == 'ready'))
        (f.id, Icons.folder_outlined, f.name),
    ]);
    if (dest == null) return;
    final pending = {for (final f in picked) f.id: f};
    final children = <String, List<DriveItem>>{};
    for (final f in source.where((e) => e.state == 'ready')) {
      children.putIfAbsent(f.parent, () => []).add(f);
    }
    final queue = picked.toList();
    for (int i = 0; i < queue.length; i++) {
      for (final child in children[queue[i].id] ?? <DriveItem>[]) {
        if (!pending.containsKey(child.id)) {
          pending[child.id] = child;
          queue.add(child);
        }
      }
    }
    final parents = {for (final f in pending.values) f.id: f.parent};
    final summary = await VaultCrypto.wrap(
      root!,
      utf8.encode(jsonEncode({'parents': parents, 'dest': dest, 'into': into})),
      'moves:$owner',
    );
    if (!await StorageUtil.setString(journal, summary)) {
      throw const TransferFailure('无法保存任务，请检查本地空间');
    }
    await execute(into, dest, parents);
  }

  Future<void> execute(
    bool into,
    String dest,
    Map<String, String> parents,
  ) async {
    check();
    pauseRequested = false;
    setState(() => moving = true);
    try {
      final ordinary = (await pages(
        owner,
        'list',
        {},
      )).map(DriveItem.new).toList();
      await refresh();
      final source = into ? ordinary : items, target = into ? items : ordinary;
      final pending = {
        for (final f in source)
          if (parents.containsKey(f.id) && f.state == 'ready') f.id: f,
      };
      final moved = {
        for (final f in target)
          if (parents.containsKey(f.id)) f.id,
      };
      if (pending.length + moved.length != parents.length) {
        throw const TransferFailure('部分文件已删除，请在安全管理中结束任务后重新选择');
      }
      int done = moved.length;
      while (pending.isNotEmpty) {
        check();
        if (pauseRequested) {
          message = '已暂停。未移动的文件仍保留原保护方式与分享权限。';
          break;
        }
        final f = pending.values.firstWhere(
          (e) => !pending.containsKey(parents[e.id]),
        );
        final parent = moved.contains(parents[f.id])
            ? parents[f.id]!
            : dest == 'root'
            ? ''
            : dest;
        if (into) {
          final data = await request('Key', {'id': f.id});
          final wrapped = await box({
            'name': data['name'],
            'key': data['key'],
            'digest': data['digest'],
          });
          await request('In', {
            'id': f.id,
            'parent': parent,
            'version': data['version'],
            'box': wrapped,
          });
          final q = DriveQueue.forOwner(owner);
          if (q.offline.any((e) => e.id == f.id)) await q.forget(f);
        } else {
          await request('Out', {
            'id': f.id,
            'parent': parent,
            'previous': f.data['box'],
            'name': f.name,
            if (!f.folder) 'key': f.data['meta']['key'],
            if (!f.folder) 'digest': f.data['meta']['digest'],
          });
        }
        pending.remove(f.id);
        moved.add(f.id);
        check();
        setState(() => message = '已移动 ${++done} / ${done + pending.length} 项');
      }
      if (pending.isEmpty) await StorageUtil.setString(journal, '');
      await refresh();
    } finally {
      if (current) setState(() => moving = false);
    }
  }

  Future<void> add() async {
    final type = await choose(context, '添加到保险箱', [
      ('media', Icons.photo_outlined, '照片或视频'),
      ('file', Icons.file_open_outlined, '选择文件'),
      ('folder', Icons.create_new_folder_outlined, '新建文件夹'),
    ]);
    if (!mounted || type == null || !current) return;
    if (type == 'folder') {
      final name = await inputName(context, '新建文件夹');
      if (name == null || name.isEmpty) return;
      await request('Folder', {
        'parent': dir,
        'request': DriveQueue.requestId(),
        'box': await box({'name': name}),
      });
    } else {
      final paths = <String>[];
      external = true;
      try {
        if (type == 'media') {
          paths.addAll(
            (await ImagePicker().pickMultipleMedia()).map((e) => e.path),
          );
        } else {
          final picked = await FilePicker.pickFiles(allowMultiple: true);
          if (picked != null) paths.addAll(picked.paths.whereType<String>());
        }
      } finally {
        external = false;
      }
      if (paths.isEmpty || !current) return;
      if (await verify() == null) return;
      for (final path in paths) {
        check();
        await sendFile(File(path));
      }
    }
    await refresh();
  }

  Future<String?> preview(File source) async {
    try {
      Uint8List? frame;
      final type = driveType(source.path);
      if (type == '视频') {
        frame = await thumbnail.VideoThumbnail.thumbnailData(
          video: source.path,
          maxWidth: 92,
          quality: 55,
          imageFormat: thumbnail.ImageFormat.JPEG,
        );
      } else if (type == '照片' && await source.length() <= 64 * 1024 * 1024) {
        final codec = await ui.instantiateImageCodec(
          await source.readAsBytes(),
          targetWidth: 38,
          targetHeight: 38,
          allowUpscaling: false,
        );
        try {
          final image = (await codec.getNextFrame()).image;
          try {
            frame = (await image.toByteData(
              format: ui.ImageByteFormat.png,
            ))?.buffer.asUint8List();
          } finally {
            image.dispose();
          }
        } finally {
          codec.dispose();
        }
      }
      if (frame != null && frame.length <= 5900) return base64Encode(frame);
    } catch (_) {
      /* Preview is optional. Never write plaintext thumbnails. */
    }
    return null;
  }

  Future<void> sendFile(File source) async {
    final size = await source.length();
    if (size <= 0 || size > driveQuota) {
      throw const TransferFailure('仅支持 5 GB 以内的非空文件');
    }
    final key = VaultCrypto.random(), job = DriveQueue.requestId();
    final tmp = await (await getTemporaryDirectory()).createTemp('box-');
    final plainSum = _DigestSink(), cipherSum = _DigestSink();
    final plainHash = sha256.startChunkedConversion(plainSum),
        cipherHash = sha256.startChunkedConversion(cipherSum);
    final cipher = File('${tmp.path}/sealed');
    try {
      final input = await source.open();
      try {
        final output = await cipher.open(mode: FileMode.write);
        try {
          for (int pos = 0; pos < size; pos += VaultCrypto.block) {
            check();
            final data = await input.read(min(size - pos, VaultCrypto.block));
            if (data.length != min(size - pos, VaultCrypto.block)) {
              throw const TransferFailure('源文件已变化');
            }
            plainHash.add(data);
            final record = await VaultCrypto.seal(
              key,
              data,
              'QXD1:$size:${pos ~/ VaultCrypto.block}',
            );
            cipherHash.add(record);
            await output.writeFrom(record);
            if (current && pos % (4 * 1024 * 1024) == 0) {
              setState(() => message = '本地加密 ${100 * pos ~/ size}%');
            }
          }
        } finally {
          await output.close();
        }
      } finally {
        await input.close();
      }
      plainHash.close();
      cipherHash.close();
      final digest = cipherSum.value;
      final original = plainSum.value;
      final wrapped = await box({
        'key': VaultCrypto.hex(key),
        'name': chatFileExportName(source.uri.pathSegments.last),
        'digest': original,
        'preview': await preview(source),
      });
      final data = await request('Begin', {
        'box': wrapped,
        'parent': dir,
        'bytes': size,
        'request': job,
        'digest': digest,
      });
      upload = CancelToken();
      await HttpUtil().transfers.upload(
        file: cipher,
        owner: owner,
        name: data['id'],
        kind: 'drive',
        vaultProof: auth['vault'],
        parent: dir,
        driveRequest: job,
        cancelToken: upload,
        onProgress: (n, t) {
          if (current) setState(() => message = '上传密文 ${100 * n ~/ t}%');
        },
      );
      if (current) setState(() => message = '上传完成');
    } finally {
      upload = null;
      await tmp.delete(recursive: true);
    }
  }

  Future<Uint8List> read(DriveItem f, int start, int end) async {
    final from = VaultCrypto.physical(start), to = VaultCrypto.physical(end);
    final response = await HttpUtil().get(
      f.url(),
      options: Options(
        responseType: ResponseType.bytes,
        extra: {transferAccountKey: owner},
        headers: {
          'X-Vault-Proof': auth['vault'],
          'Range': 'bytes=$from-${to - 1}',
          'Accept-Encoding': 'identity',
        },
      ),
    );
    check();
    if (response.statusCode != 206 || response.data.length != to - from) {
      throw const TransferFailure('保险箱数据长度异常');
    }
    return VaultCrypto.decryptRange(
      VaultCrypto.parse(f.data['meta']['key']),
      response.data,
      f.bytes,
      start,
    );
  }

  Future<void> view(DriveItem f) async {
    if (f.folder) {
      setState(() {
        dir = f.id;
        query = '';
      });
      return;
    }
    if (f.type == '视频') {
      final proxy = await VideoSegments.vault(
        owner,
        f.bytes,
        (a, b) => read(f, a, b),
      );
      playback = proxy;
      try {
        if (mounted && current) {
          await push(
            context,
            AppVideoPlayerPage(
              source: proxy.uri.toString(),
              allowSave: false,
              shared: true,
              resumeId: f.id,
            ),
          );
        }
      } finally {
        proxy.close();
        playback = null;
      }
    } else if (f.type == '照片' && f.bytes <= 64 * 1024 * 1024) {
      final photos = items
          .where(
            (v) =>
                v.type == '照片' &&
                v.bytes <= 64 * 1024 * 1024 &&
                v.state == 'ready' &&
                v.parent == f.parent,
          )
          .toList();
      final controller = PageController(initialPage: photos.indexOf(f));
      Future<Uint8List> load(DriveItem v) async {
        final out = BytesBuilder(copy: false);
        for (int i = 0; i < v.bytes; i += 1048576) {
          out.add(await read(v, i, min(i + 1048576, v.bytes)));
        }
        return out.takeBytes();
      }

      try {
        await push(
          context,
          JadeGlassPageScaffold(
            title: '私密照片',
            body: PageView.builder(
              controller: controller,
              itemCount: photos.length,
              itemBuilder: (c, i) => _VaultImage(
                key: ValueKey(photos[i].id),
                bytes: load(photos[i]),
              ),
            ),
          ),
        );
      } finally {
        controller.dispose();
      }
    } else {
      await export(f);
    }
  }

  Future<void> export(DriveItem f) async {
    if (!await confirm(context, '导出明文文件？', '导出后其他应用可能读取此文件，保险箱将无法保护这份副本。')) {
      return;
    }
    final folder = await (await getTemporaryDirectory()).createTemp(
      'vault-export-',
    );
    final tmp = File('${folder.path}/output');
    try {
      final out = await tmp.open(mode: FileMode.write);
      try {
        for (int i = 0; i < f.bytes; i += 1048576) {
          await out.writeFrom(await read(f, i, min(i + 1048576, f.bytes)));
        }
      } finally {
        await out.close();
      }
      check();
      await const MethodChannel(
        'com.yxcod.bigchat/file_export',
      ).invokeMethod<bool>('saveFile', {
        'sourcePath': tmp.path,
        'fileName': chatFileExportName(f.name),
      });
    } finally {
      await folder.delete(recursive: true);
    }
  }

  Future<void> edit(String action, List<DriveItem> files) async {
    if (action == 'out') {
      await move(files, false);
      return;
    }
    if (action == 'download') {
      await export(files.first);
      return;
    }
    var parent = dir;
    if (action == 'move') {
      final pick = await choose(context, '移动到', [
        ('root', Icons.home_outlined, '保险箱根目录'),
        for (final f in items.where(
          (e) => e.folder && e.state == 'ready' && !files.contains(e),
        ))
          (f.id, Icons.folder_outlined, f.name),
      ]);
      if (pick == null) return;
      parent = pick == 'root' ? '' : pick;
    }
    if (!mounted) return;
    if ((action == 'Trash' || action == 'Purge') &&
        !await confirm(
          context,
          action == 'Trash' ? '移到保险箱回收站？' : '永久删除？',
          action == 'Trash' ? '文件保留 30 天。请先清空非空文件夹。' : '永久删除后无法恢复。',
          danger: true,
        )) {
      return;
    }
    for (final f in files) {
      check();
      final args = {'id': f.id, 'previous': f.data['box']};
      if (action == 'rename' || action == 'move') {
        final meta = Data.from(f.data['meta']);
        if (action == 'rename') {
          if (!mounted) return;
          final name = await inputName(context, '重命名', f.name);
          if (name == null || name.isEmpty) return;
          meta['name'] = name;
        }
        await request('Edit', {
          ...args,
          'parent': action == 'move' ? parent : f.parent,
          'box': await box(meta),
        });
      } else {
        await request(action, args);
      }
    }
    await refresh();
  }

  Future<void> actions() async {
    final files = items.where((e) => selected.contains(e.id)).toList();
    if (files.isEmpty) return;
    final k = await choose(context, '已选 ${files.length} 项', [
      if (trash) ...[
        ('Restore', Icons.restore, '恢复'),
        ('Purge', Icons.delete_forever_outlined, '永久删除'),
      ] else ...[
        ('out', Icons.drive_file_move_outline, '移出保险箱'),
        ('move', Icons.folder_open, '移动到'),
        if (files.length == 1) ...[
          ('rename', Icons.edit_outlined, '重命名'),
          if (!files.first.folder)
            ('download', Icons.download_outlined, '下载到设备'),
        ],
        ('Trash', Icons.delete_outline, '移到回收站'),
      ],
    ]);
    if (k != null && current) await edit(k, files);
  }

  Future<void> settings() async {
    final bio = await _device.containsKey(key: '$slot.bio');
    check();
    if (!mounted) return;
    final a = await choose(context, '保险箱安全管理', [
      if ((StorageUtil.getString(journal) ?? '').isNotEmpty) ...[
        ('resume', Icons.play_arrow, '继续移动任务'),
        ('stop', Icons.stop_circle_outlined, '结束移动任务'),
      ],
      ('pair', Icons.qr_code, '安全换机'),
      ('pin', Icons.password, '修改独立密码'),
      ('bio', Icons.fingerprint, bio ? '关闭生物识别' : '开启指纹或面容解锁'),
      ('backup', Icons.lock_reset, '重新生成恢复密钥'),
      ('help', Icons.key, '恢复密钥与设备安全'),
    ]);
    if (!current || a == null) return;
    if (a == 'resume') {
      await resumeMoves();
      return;
    }
    if (a == 'stop' && mounted) {
      if (await confirm(
        context,
        '结束移动任务？',
        '已完成的文件不会回退，尚未移动的文件保留原来的访问和分享权限。',
      )) {
        await StorageUtil.setString(journal, '');
      }
      return;
    }
    if (a == 'help') {
      if (!mounted) return;
      await showAppDialog<void>(
        context: context,
        builder: (c) => AppDialog(
          title: const Text('设备与恢复'),
          content: const Text(
            '换机前请保留旧设备，在新手机登录页扫码。丢失设备后请使用创建时单独保存的恢复密钥。离开保险箱时自动锁定。',
          ),
          actions: [
            AppModalAction(
              onPressed: () => Navigator.pop(c),
              child: const Text('知道了'),
            ),
          ],
        ),
      );
      return;
    }
    if (await verify(pinOnly: true) == null || !current) return;
    if (a == 'backup' && mounted) {
      final next = VaultCrypto.random();
      final code = base64UrlEncode(next);
      final yes = await showAppDialog<bool>(
        context: context,
        builder: (c) => AppDialog(
          title: const Text('保存新恢复密钥'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('确认后请使用新密钥恢复。请妥善保存，勿发送给他人。'),
              gap,
              SelectableText(code),
            ],
          ),
          actions: [
            AppModalAction(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('取消'),
            ),
            AppModalAction(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('已保存'),
            ),
          ],
        ),
      );
      if (yes == true && current) {
        final wrapped = await VaultCrypto.wrap(next, root!, 'recovery:$owner');
        await request('Backup', {'recovery': wrapped});
        recovery = wrapped;
        message = '恢复密钥已更新';
      }
      return;
    }
    if (a == 'pin') {
      if (!mounted) return;
      await _bindVault(context, owner, root!);
      return;
    }
    if (a == 'bio') {
      if (bio) {
        await _device.delete(key: '$slot.bio');
      } else if (await LocalAuthentication().authenticate(
        localizedReason: '授权生物识别解锁',
        biometricOnly: true,
      )) {
        check();
        await _device.write(key: '$slot.bio', value: VaultCrypto.hex(root!));
      }
      return;
    }
    await _offer(this);
  }

  void toggle(String id) => setState(() {
    if (!selected.add(id)) selected.remove(id);
  });
  @override
  Widget build(BuildContext context) {
    final visible = items
        .where(
          (e) => trash
              ? e.state == 'trash'
              : e.state == 'ready' &&
                    (query.isEmpty
                        ? e.parent == dir
                        : e.name.toLowerCase().contains(query.toLowerCase())),
        )
        .toList();
    visible.sort(
      (a, b) => sortByName
          ? a.name.compareTo(b.name)
          : b.created.compareTo(a.created),
    );
    final p = JadeGlassPalette.of(context);
    final skin = ShopSkin.of(context);
    final spec = skin.spec;
    final dark = p.isDark;
    final accent = spec.accent(dark);
    final accentEnd = dark ? spec.accentEndDark : spec.accentEndLight;
    final onAccent =
        ThemeData.estimateBrightnessForColor(accent) == Brightness.dark
        ? Colors.white
        : Colors.black;
    return JadeGlassPageScaffold(
      title: trash ? '保险箱回收站' : '隐私保险箱',
      trailing: root == null
          ? null
          : IconButton(
              icon: const Icon(Icons.settings_outlined),
              onPressed: busy ? null : () => run(settings),
            ),
      body: cover
          ? const Center(child: Icon(Icons.lock_outline, size: 56))
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                children: [
                  if (busy)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(color: accent),
                      ),
                    ),
                  if (moving)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () => pauseRequested = true,
                        child: const Text('暂停移动'),
                      ),
                    ),
                  if (message.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: p.softChipBg,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: p.softChipBorder),
                        ),
                        child: Text(
                          message,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 13,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ),
                  if (root == null)
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 440),
                        child: JadeGlassCard(
                          padding: const EdgeInsets.fromLTRB(22, 28, 22, 24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Center(
                                child: Container(
                                  width: 82,
                                  height: 82,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: accent.withValues(
                                      alpha: dark ? 0.14 : 0.08,
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: Container(
                                    width: 64,
                                    height: 64,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(22),
                                      gradient: LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [
                                          accent,
                                          accentEnd,
                                        ],
                                      ),
                                      border: Border.all(
                                        color: Colors.white.withValues(
                                          alpha: dark ? 0.28 : 0.55,
                                        ),
                                        width: 1.2,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: accent.withValues(
                                            alpha: dark ? 0.36 : 0.26,
                                          ),
                                          blurRadius: 18,
                                          offset: const Offset(0, 7),
                                        ),
                                      ],
                                    ),
                                    child: Icon(
                                      recovery == ''
                                          ? Icons.verified_user_rounded
                                          : Icons.lock_person_rounded,
                                      size: 32,
                                      color: onAccent,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 18),
                              Text(
                                recovery == '' ? '创建隐私保险箱' : '仅限授权设备访问',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 21,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.2,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '直接上传时在手机加密。保险箱和普通云盘共享容量，文件移出后才能分享。',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 13.5,
                                  height: 1.55,
                                ),
                              ),
                              const SizedBox(height: 16),
                              Wrap(
                                alignment: WrapAlignment.center,
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final (icon, label) in const [
                                    (Icons.enhanced_encryption_outlined, '端侧加密'),
                                    (Icons.cloud_done_outlined, '共享容量'),
                                    (Icons.shield_outlined, '移出可分享'),
                                  ])
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: accent.withValues(
                                          alpha: dark ? 0.14 : 0.08,
                                        ),
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                        border: Border.all(
                                          color: accent.withValues(
                                            alpha: dark ? 0.28 : 0.18,
                                          ),
                                          width: 0.9,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(icon, size: 13.5, color: accent),
                                          const SizedBox(width: 4.5),
                                          Text(
                                            label,
                                            style: TextStyle(
                                              color: p.textPrimary,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 24),
                              if (recovery == null && !busy)
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size.fromHeight(48),
                                    foregroundColor: accent,
                                    side: BorderSide(
                                      color: accent.withValues(alpha: 0.45),
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    textStyle: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  onPressed: () => run(() async {
                                    await status();
                                  }),
                                  icon: const Icon(
                                    Icons.refresh_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('重试'),
                                ),
                              if (recovery != null)
                                DecoratedBox(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(16),
                                    gradient: LinearGradient(
                                      begin: Alignment.centerLeft,
                                      end: Alignment.centerRight,
                                      colors: busy
                                          ? [
                                              accent.withValues(alpha: 0.45),
                                              accentEnd.withValues(alpha: 0.45),
                                            ]
                                          : [accent, accentEnd],
                                    ),
                                    boxShadow: busy
                                        ? null
                                        : [
                                            BoxShadow(
                                              color: accent.withValues(
                                                alpha: dark ? 0.34 : 0.26,
                                              ),
                                              blurRadius: 14,
                                              offset: const Offset(0, 5),
                                            ),
                                          ],
                                  ),
                                  child: FilledButton.icon(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: Colors.transparent,
                                      disabledBackgroundColor:
                                          Colors.transparent,
                                      shadowColor: Colors.transparent,
                                      foregroundColor: onAccent,
                                      minimumSize: const Size.fromHeight(50),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(16),
                                      ),
                                      textStyle: const TextStyle(
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w600,
                                        letterSpacing: 0.3,
                                      ),
                                    ),
                                    onPressed: busy
                                        ? null
                                        : () => run(
                                            () => unlock(
                                              recovery == ''
                                                  ? 'create'
                                                  : 'open',
                                            ),
                                          ),
                                    icon: Icon(
                                      recovery == ''
                                          ? Icons.add_moderator_outlined
                                          : Icons.lock_open_rounded,
                                      size: 19,
                                    ),
                                    label: Text(
                                      recovery == '' ? '立即创建' : '解锁保险箱',
                                    ),
                                  ),
                                ),
                              if (recovery?.isNotEmpty == true) ...[
                                const SizedBox(height: 10),
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size.fromHeight(48),
                                    backgroundColor: p.softChipBg,
                                    foregroundColor: accent,
                                    side: BorderSide(
                                      color: accent.withValues(
                                        alpha: dark ? 0.40 : 0.28,
                                      ),
                                      width: 1.0,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    textStyle: const TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  onPressed: busy
                                      ? null
                                      : () => run(() => unlock('recover')),
                                  icon: const Icon(Icons.key_rounded, size: 18),
                                  label: const Text('使用恢复密钥'),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    )
                  else ...[
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        IconButton(
                          tooltip: sortByName ? '按时间排序' : '按名称排序',
                          onPressed: () =>
                              setState(() => sortByName = !sortByName),
                          icon: Icon(
                            sortByName ? Icons.sort_by_alpha : Icons.schedule,
                          ),
                        ),
                        if (!trash)
                          TextButton.icon(
                            onPressed: busy ? null : () => run(add),
                            icon: const Icon(Icons.add),
                            label: const Text('添加'),
                          ),
                        TextButton(
                          onPressed: busy
                              ? null
                              : () => setState(() {
                                  trash = !trash;
                                  selected.clear();
                                  query = '';
                                  dir = '';
                                }),
                          child: Text(trash ? '返回保险箱' : '回收站'),
                        ),
                        TextButton(
                          onPressed: () => setState(() {
                            if (selected.length == visible.length) {
                              selected.clear();
                            } else {
                              selected.addAll(visible.map((f) => f.id));
                            }
                          }),
                          child: Text(
                            selected.isNotEmpty &&
                                    selected.length == visible.length
                                ? '取消全选'
                                : '全选',
                          ),
                        ),
                        if (selected.isNotEmpty)
                          FilledButton(
                            onPressed: busy ? null : () => run(actions),
                            child: Text('操作 (${selected.length})'),
                          ),
                      ],
                    ),
                    if (!trash)
                      TextField(
                        key: ValueKey(dir),
                        onChanged: (s) => setState(() {
                          query = s;
                          selected.clear();
                        }),
                        decoration: _driveInputDecoration(
                          context,
                          hint: '搜索保险箱',
                          icon: Icons.search,
                        ),
                      ),
                    if (dir.isNotEmpty && !trash)
                      TextButton(
                        onPressed: () => setState(() {
                          dir = items.firstWhere((e) => e.id == dir).parent;
                          query = '';
                          selected.clear();
                        }),
                        child: const Text('返回上一级'),
                      ),
                    gap,
                    if (visible.isEmpty)
                      Center(child: Text(trash ? '回收站为空，删除后保留 30 天' : '暂无文件')),
                    for (final f in visible)
                      JadeGlassCard(
                        child: ListTile(
                          textColor: p.textPrimary,
                          leading: f.data['meta']['preview'] is String
                              ? _VaultImage(
                                  bytes: Future.value(
                                    base64Decode(f.data['meta']['preview']),
                                  ),
                                  small: true,
                                  key: ValueKey(f.id),
                                )
                              : Icon(
                                  f.folder
                                      ? Icons.folder_rounded
                                      : f.type == '视频'
                                      ? Icons.movie_outlined
                                      : f.type == '照片'
                                      ? Icons.photo_outlined
                                      : Icons.description_outlined,
                                  color: accent,
                                ),
                          title: Text(
                            f.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(f.folder ? '文件夹' : sizeText(f.bytes)),
                          trailing: Checkbox(
                            value: selected.contains(f.id),
                            onChanged: busy ? null : (_) => toggle(f.id),
                          ),
                          onLongPress: busy ? null : () => toggle(f.id),
                          onTap: busy
                              ? null
                              : () => trash || selected.isNotEmpty
                                    ? toggle(f.id)
                                    : run(() => view(f)),
                        ),
                      ),
                  ],
                ],
              ),
            ),
    );
  }
}

class _DigestSink implements Sink<Digest> {
  late String value;
  @override
  void add(Digest x) {
    value = x.toString();
  }

  @override
  void close() {}
}

class _VaultImage extends StatefulWidget {
  const _VaultImage({
    required this.bytes,
    required super.key,
    this.small = false,
  });
  final Future<Uint8List> bytes;
  final bool small;
  @override
  State<_VaultImage> createState() => _VaultImageState();
}

class _VaultImageState extends State<_VaultImage> {
  ui.Image? image;
  bool failed = false;
  @override
  void initState() {
    super.initState();
    decode();
  }

  Future<void> decode() async {
    try {
      final data = await widget.bytes;
      if (!mounted) return;
      final codec = await ui.instantiateImageCodec(data);
      try {
        final frame = (await codec.getNextFrame()).image;
        if (!mounted) {
          frame.dispose();
          return;
        }
        setState(() => image = frame);
      } finally {
        codec.dispose();
      }
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  @override
  void dispose() {
    image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (failed) return const Icon(Icons.broken_image_outlined);
    if (widget.small) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: RawImage(image: image, width: 42, height: 42, fit: BoxFit.cover),
      );
    }
    return Center(
      child: image == null
          ? const CircularProgressIndicator()
          : InteractiveViewer(
              maxScale: 6,
              child: RawImage(image: image, fit: BoxFit.contain),
            ),
    );
  }
}

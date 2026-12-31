part of 'drive.dart';

class DriveTask {
  DriveTask(this.data);
  final Data data;
  String get name => data['name'];
  String get job => data['job'];
  String get state => data['state'];
  bool get upload => data['source'] != null;
  bool get done => state == '已完成' || state == '已存在';
  CancelToken? token;
  int bytes = 0, speed = 0;
  String? error;
}

// Keep transfers alive across navigation. Restored jobs resume only on a
// deliberate tap: picked temporary files and network conditions may change.
class DriveQueue extends ChangeNotifier {
  static final _all = <String, DriveQueue>{};
  static DriveQueue forOwner(String owner) =>
      _all.putIfAbsent(owner, () => DriveQueue._(owner));
  DriveQueue._(this.owner) {
    try {
      final v = jsonDecode(StorageUtil.getString(key) ?? '[]') as List;
      for (final row in v) {
        final job = DriveTask(row);
        if (!job.done) job.data['state'] = '已暂停';
        jobs.add(job);
      }
    } on FormatException {
      return;
    }
  }
  final String owner;
  final jobs = <DriveTask>[];
  String get key => '${_key(owner)}.tasks';
  int revision = 0;
  Timer? _watch;
  bool get wifiOnly => StorageUtil.getBool('$key.wifi') ?? false;
  Future<void> setWifiOnly(bool value) async {
    await StorageUtil.setBool('$key.wifi', value);
    notifyListeners();
    await _checkNetwork();
  }

  Future<bool> _allowed() async {
    if (!wifiOnly) return true;
    try {
      return true ==
          await const MethodChannel(
            'com.yxcod.bigchat/network',
          ).invokeMethod<bool>('wifi').timeout(const Duration(seconds: 2));
    } catch (_) {
      return false;
    }
  }

  Future<void> _checkNetwork() async {
    final active = jobs.where((t) => t.token != null && t.upload).toList();
    if (active.isEmpty) {
      _watch?.cancel();
      _watch = null;
    } else if (owner != _me || !await _allowed()) {
      for (final t in active) {
        if (owner != _me || wifiOnly) pause(t);
      }
    }
  }

  void persist() {
    final completed = jobs.where((t) => t.done).skip(60).toSet();
    jobs.removeWhere(completed.contains);
    StorageUtil.setString(key, jsonEncode(jobs.map((t) => t.data).toList()));
    notifyListeners();
  }

  static String requestId() {
    final random = Random.secure();
    return sha256
        .convert(List.generate(32, (_) => random.nextInt(256)))
        .toString();
  }

  Future<File> file(DriveItem f) async {
    if (!RegExp(r'^[a-f0-9]{32}$').hasMatch(f.id)) {
      throw const FormatException();
    }
    final path = await getApplicationSupportDirectory();
    return File(
      '${path.path}/${_key(owner)}/${f.id}/${chatFileExportName(f.name)}',
    );
  }

  String get offlineKey => '${_key(owner)}.offline';
  List<DriveItem> get offline =>
      (jsonDecode(StorageUtil.getString(offlineKey) ?? '[]') as List)
          .cast<Data>()
          .map(DriveItem.new)
          .toList();
  Future<void> forget(DriveItem f) async {
    final path = await file(f);
    if (await path.exists()) await path.delete();
    await StorageUtil.setString(
      offlineKey,
      jsonEncode([
        for (final x in offline)
          if (x.id != f.id) x.data,
      ]),
    );
    notifyListeners();
  }

  void add(DriveTask t) {
    if (owner != _me || jobs.any((j) => j.job == t.job && !j.done)) return;
    jobs.insert(0, t);
    persist();
    unawaited(run(t));
  }

  void upload(
    String source,
    String name,
    String parent, {
    bool scratch = false,
    bool normalizeName = true,
  }) {
    add(
      DriveTask({
        'job': requestId(),
        'source': source,
        'name': normalizeName
            ? driveDefaultUploadName(name)
            : chatFileExportName(name, fallback: '文件'),
        'parent': parent,
        'state': '等待中',
        'scratch': scratch,
      }),
    );
  }

  void download(DriveItem f) => add(
    DriveTask({'job': f.id, 'name': f.name, 'item': f.data, 'state': '等待中'}),
  );
  void pause(DriveTask t) {
    t.token?.cancel('暂停');
  }

  Future<void> remove(DriveTask t) async {
    if (t.token != null) return;
    final id = t.data['reserved'];
    if (!t.done && id != null) {
      try {
        await callDrive(owner, 'batch', {
          'action': 'cancel',
          'ids': [id],
        });
      } on TransferFailure {
        // A completed or expired reservation must never delete a published file.
        final rows = await pages(owner, 'list', {});
        if (rows.any((e) => e['id'] == id && e['state'] == 'pending')) rethrow;
      }
    }
    if (t.data['scratch'] == true && t.data['source'] != null) await clean(t);
    jobs.remove(t);
    revision++;
    persist();
  }

  Future<void> clean(DriveTask t) async {
    final base = (await getTemporaryDirectory()).path;
    final f = File(t.data['source']);
    if (f.parent.path == '$base/drive_import' && await f.exists()) {
      await f.delete();
    }
  }

  Future<void> run(DriveTask t) async {
    if (t.token != null || t.done || owner != _me) return;
    final token = t.token = CancelToken();
    t.error = null;
    t.data['state'] = '准备中';
    t.speed = 0;
    persist();
    final clock = Stopwatch()..start();
    int? prior;
    void report(int bytes, int total) {
      t.data['size'] = total;
      t.bytes = bytes;
      t.data['state'] = bytes >= total - 1
          ? '正在校验'
          : t.upload
          ? '上传中'
          : '下载中';
      prior ??= bytes;
      if (clock.elapsedMilliseconds > 600) {
        t.speed = ((bytes - prior!) * 1000 / clock.elapsedMilliseconds).round();
        prior = bytes;
        clock.reset();
      }
      notifyListeners();
    }

    try {
      if (t.upload) {
        if (!await _allowed()) {
          t.data['state'] = '已暂停';
          t.error = '请连接 Wi-Fi 后点击继续';
          return;
        }
        _watch ??= Timer.periodic(
          const Duration(seconds: 2),
          (_) => _checkNetwork(),
        );
        final source = File(t.data['source']);
        if (!await source.exists()) {
          throw const TransferFailure('来源文件已失效，请取消任务并重新选择');
        }
        final result = await HttpUtil().transfers.upload(
          file: source,
          owner: owner,
          name: t.name,
          kind: 'drive',
          parent: t.data['parent'],
          driveRequest: t.job,
          cancelToken: token,
          preserveOnCancel: true,
          reserved: (id) {
            t.data['reserved'] = id;
            persist();
          },
          onProgress: report,
        );
        t.data['state'] = result.data['existing'] == true ? '已存在' : '已完成';
        final uploadedId =
            (result.data is Map && result.data['item'] is Map
                ? result.data['item']['id']?.toString()
                : null) ??
            t.data['reserved']?.toString();
        if (driveType(t.name) == '视频' &&
            uploadedId != null &&
            uploadedId.isNotEmpty) {
          await VideoThumbnailCache.seedFromLocalVideo(
            localPath: source.path,
            targetUrl: DriveItem({'id': uploadedId}).url(),
          );
        }
        if (t.data['scratch'] == true) {
          try {
            await clean(t);
          } on FileSystemException {
            // Temporary cache can be evicted later.
          }
        }
        t.data['source'] = '';
      } else {
        final f = DriveItem(t.data['item']), path = await file(f);
        if (owner != _me) throw const TransferFailure('登录状态已变化');
        await HttpUtil().transfers.download(
          f.url(),
          path.path,
          cancelToken: token,
          onProgress: report,
        );
        if (await path.length() != f.bytes) {
          throw const TransferFailure('离线文件不完整');
        }
        await StorageUtil.setString(
          offlineKey,
          jsonEncode([
            f.data,
            for (final x in offline)
              if (x.id != f.id) x.data,
          ]),
        );
        t.data['state'] = '已完成';
      }
    } catch (e) {
      t.data['state'] = token.isCancelled ? '已暂停' : '未完成';
      if (!token.isCancelled) t.error = errorText(e);
    } finally {
      t.token = null;
      if (!jobs.any((j) => j.upload && j.token != null)) {
        _watch?.cancel();
        _watch = null;
      }
      revision++;
      persist();
    }
  }
}

Future<void> saveChatToDrive(
  BuildContext context,
  String source,
  String name,
) async {
  final owner = _me;
  final uri = Uri.tryParse(AppConfig.resourceUrl(source));
  if (owner.isEmpty ||
      uri == null ||
      !AppConfig.isServer(uri) ||
      !const {
        '/api/file/download',
        '/api/video/download',
        '/api/image/download',
      }.contains(uri.path) ||
      uri.queryParameters['privacy'] == '1') {
    return tip(context, '该消息不可转存');
  }
  File? scratch;
  try {
    if (!await _authorizeSave(context, owner)) return;
    if (!await DriveQueue.forOwner(owner)._allowed()) {
      if (context.mounted) tip(context, '请连接 Wi-Fi 后转存');
      return;
    }
    if (!context.mounted || owner != _me) return;
    tip(context, '正在读取聊天附件，完成后将上传至云盘');
    final root = await getTemporaryDirectory();
    final dest = scratch = File(
      '${root.path}/drive_import/${DriveQueue.requestId()}',
    );
    await dest.parent.create(recursive: true);
    if (_me != owner) return;
    final r = await HttpUtil().downloadFile(uri.toString(), dest.path);
    if ((r.headers.value('cache-control') ?? '').contains('no-store') ||
        _me != owner) {
      throw const TransferFailure('暂时无法转存此文件');
    }
    DriveQueue.forOwner(owner).upload(dest.path, name, '', scratch: true);
    scratch = null;
    if (context.mounted) tip(context, '已加入私人云盘传输列表');
  } catch (e) {
    if (context.mounted) tip(context, errorText(e));
  } finally {
    if (scratch != null && await scratch.exists()) await scratch.delete();
  }
}

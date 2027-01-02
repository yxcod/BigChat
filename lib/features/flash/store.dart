part of 'flash.dart';

final flash = FlashStore();
const _storage = FlutterSecureStorage(
  iOptions: IOSOptions(
    accessibility: KeychainAccessibility.unlocked_this_device,
  ),
);
const _slice = 36864;
const _maxSize = 256 * _slice;
const _closed = {'closed', 'left'};
const _live = {'live', 'lobby', 'pending'};
final _packetKey = RegExp(r'^[a-f0-9]{64}$');

// Account-specific, device-only keys. Never put the message bodies in the
// ordinary conversation snapshot, search index, push content or upload queue.
class FlashStore extends ChangeNotifier {
  String owner = '';
  final rooms = <int, FlashData>{};
  final records = <int, List<FlashData>>{};
  final _mediaCache = <String, Uint8List>{};
  final _videoThumbCache = <String, Uint8List>{};
  final _gone = <int>{};
  final _keys = <int, secure.SecretKey>{};
  final _aes = secure.AesGcm.with256bits();
  Directory? _root;
  int? reading;
  int _rev = 0;
  int _serverTime = 0;
  final _elapsed = Stopwatch();
  int get now =>
      _elapsed.isRunning ? _serverTime + _elapsed.elapsedMilliseconds : _clock;
  int get unread => tiles
      .where((r) => !ended(r) && r['state'] == 'live' && r['mute'] != true)
      .fold<int>(0, (n, r) => n + (r['unread'] as int? ?? 0));
  bool get current => owner.isNotEmpty && owner == _me;
  final syncing = <int>{}, failed = <int>{};
  bool _polling = false, _again = false;
  Future<void> _tail = Future.value();
  @visibleForTesting
  Future<FlashData> Function(FlashData)? request;
  @visibleForTesting
  Directory? testPath;
  @visibleForTesting
  String? testAccount;

  @visibleForTesting
  void resetForTest() {
    _tail = Future.value();
    _polling = false;
    _again = false;
    owner = '';
    _root = null;
    reading = null;
    _rev = 0;
    _elapsed.stop();
    rooms.clear();
    _keys.clear();
    _gone.clear();
    records.clear();
    _mediaCache.clear();
    _videoThumbCache.clear();
    syncing.clear();
    failed.clear();
  }
  String get _actor => testAccount ?? _me;
  bool ended(FlashData r) =>
      _closed.contains(r['state']) ||
      (_live.contains(r['state']) && r['expires'] <= now);
  String label(FlashData r) {
    if (r['state'] == 'left') return '已退出';
    if (ended(r)) return '已解散';
    if (r['state'] == 'lobby') return '等待入群';
    if (r['state'] == 'formal') return '正式群';
    if (r['state'] == 'pending') return '待确认';
    return '⚡ ${_remaining(r['expires'])}';
  }

  List<FlashData> get tiles => !current
      ? []
      : rooms.values.where((r) => r['state'] != 'lobby' || !ended(r)).toList();
  Future<T> _serial<T>(Future<T> Function() task) {
    final f = _tail.then((_) => task());
    _tail = f.then<void>((_) {}, onError: (Object _) {});
    return f;
  }

  String _prefix(int id) => 'flash.${_hash(owner)}.$id';
  Directory _dir(int id) => Directory('${_root!.path}/$id');
  File _deleted(int id) => File('${_root!.path}/$id.gone');
  File _file(int id, String name) => File('${_dir(id).path}/$name');
  Future<void> _save(int id, String name, FlashData item) async {
    final key = _keys[id]!;
    final box = await _aes.encrypt(
      utf8.encode(jsonEncode(item)),
      secretKey: key,
      aad: utf8.encode(name),
    );
    final target = _file(id, name);
    final tmp = File('${target.path}.new');
    await tmp.writeAsBytes(box.concatenation(), flush: true);
    await tmp.rename(target.path);
  }

  Future<FlashData> _read(int id, String name) async {
    final box = secure.SecretBox.fromConcatenation(
      await _file(id, name).readAsBytes(),
      nonceLength: 12,
      macLength: 16,
    );
    return jsonDecode(
          utf8.decode(
            await _aes.decrypt(
              box,
              secretKey: _keys[id]!,
              aad: utf8.encode(name),
            ),
          ),
        )
        as FlashData;
  }

  Future<void> _key(int id, {bool create = false}) async {
    if (_keys.containsKey(id)) return;
    final name = _prefix(id);
    String? raw = await _storage.read(key: name);
    if (raw == null) {
      if (!create) throw '本机记录密钥不可用';
      raw = base64Encode(await (await _aes.newSecretKey()).extractBytes());
      await _storage.write(key: name, value: raw);
    }
    _keys[id] = secure.SecretKey(base64Decode(raw));
  }

  Future<void> bind() async {
    final actor = _actor;
    if (actor == owner && _root != null) return;
    await _serial(() async {
      if (actor != _actor || (owner == actor && _root != null)) return;
      owner = actor;
      _rev++;
      _root = null;
      reading = null;
      _elapsed.stop();
      rooms.clear();
      _keys.clear();
      _gone.clear();
      records.clear();
      _mediaCache.clear();
      _videoThumbCache.clear();
      syncing.clear();
      failed.clear();
      if (actor.isEmpty) {
        notifyListeners();
        return;
      }
      final where = testPath ?? await getApplicationSupportDirectory();
      _root = await Directory(
        '${where.path}/flash-v1/${_hash(actor)}',
      ).create(recursive: true);
      await for (final f in _root!.list()) {
        final n = f.uri.pathSegments.where((v) => v.isNotEmpty).last;
        final id = int.tryParse(n.split('.').first);
        if (id == null) continue;
        if (n.endsWith('.gone') || await _deleted(id).exists()) {
          _gone.add(id);
          continue;
        }
        if (f is! Directory) continue;
        try {
          await _key(id);
          rooms[id] = await _read(id, 'room');
        } catch (_) {
          continue;
        }
      }
      notifyListeners();
    });
  }

  Future<FlashData> api(String op, [FlashData fields = const {}]) async {
    final a = owner;
    if (a.isEmpty || a != _actor) throw '请重新登录';
    final data = {
      'op': op,
      ...fields,
      if (op == 'create') ...{'temporary': true, 'createUserName': a},
    };
    late FlashData v;
    try {
      v = request != null
          ? await request!(data)
          : FlashData.from(
              (await HttpUtil().post(
                op == 'create' ? '/api/group/createGroup' : '/api/flash',
                data: data,
                options: Options(extra: {transferAccountKey: a}),
              )).data,
            );
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      if (status != null) throw '闪聊服务暂不可用（$status），请稍后重试';
      throw '网络连接异常，请检查网络后重试';
    } catch (_) {
      throw '连接闪聊服务失败，请检查网络及服务端版本';
    }
    if (owner != a || a != _actor) throw '账号已切换';
    if (v['now'] is int && (!_elapsed.isRunning || v['now'] >= now - 1000)) {
      _serverTime = v['now'];
      _elapsed
        ..reset()
        ..start();
    }
    if (v['code'] != 100) {
      throw switch (v['code']) {
        400 => '请检查群名称、成员及输入内容',
        403 => '没有操作权限，或邀请码已失效',
        404 || 410 => '闪聊已结束',
        409 => '请刷新群状态，建群与升级至少需要两人',
        429 => '操作过于频繁或已达建群上限',
        _ => '暂时无法使用闪聊服务',
      };
    }
    return v;
  }

  Future<void> _put(FlashData v) async {
    final id = v['id'] as int;
    if (_gone.contains(id) || await _deleted(id).exists()) return;
    final old = rooms[id];
    if (old == null && _closed.contains(v['state'])) return;
    if (old != null && _closed.contains(old['state'])) return;
    if (old?['state'] == 'formal' &&
        v['state'] != 'formal' &&
        v['state'] != 'left') {
      return;
    }
    if (old?['state'] == 'formal' && v['state'] == 'left') {
      // A later ordinary-group removal is handled by the ordinary client.
      rooms.remove(id);
      if (await _file(id, 'room').exists()) await _file(id, 'room').delete();
      return;
    }
    final room = <String, dynamic>{...?old, ...v};
    if (v['members'] == null && old != null) room['members'] = old['members'];
    if (v['state'] == 'closed' && old?['state'] == 'lobby') {
      rooms.remove(id);
      if (await _file(id, 'room').exists()) await _file(id, 'room').delete();
      return;
    }
    await _dir(id).create(recursive: true);
    await _key(id, create: !await _file(id, 'room').exists());
    if (!rooms.containsKey(id) || jsonEncode(rooms[id]) != jsonEncode(room)) {
      await _save(id, 'room', room);
    }
    rooms[id] = room;
  }

  Future<FlashData> action(String op, [FlashData body = const {}]) async {
    await bind();
    _rev++;
    final actor = owner;
    final result = await api(op, body);
    final r = result['room'] as FlashData?;
    if (r != null) {
      await _serial(() async {
        if (owner != actor || owner != _actor) return;
        _rev++;
        await _put(r);
        notifyListeners();
      });
    }
    if (r?['state'] == 'formal') unawaited(migrate(r!['id']));
    return result;
  }

  Future<void> sync() async {
    if (_polling) {
      _again = true;
      return;
    }
    _polling = true;
    try {
      await bind();
      if (owner.isEmpty) return;
      final rev = _rev;
      final result = await api('list');
      await _serial(() async {
        if (rev != _rev || owner != _actor) return;
        final seen = <int>{};
        for (final r in (result['rooms'] as List).cast<FlashData>()) {
          seen.add(r['id']);
          await _put(r);
        }
        for (final id in rooms.keys.toList()) {
          if (!seen.contains(id) && rooms[id]!['state'] == 'formal') {
            await _put({'id': id, 'state': 'left'});
          } else if (!seen.contains(id) && rooms[id]!['state'] == 'live') {
            await _put({'id': id, 'state': 'closed', 'expires': now});
          }
        }
        notifyListeners();
      });
      for (final id in rooms.keys.toList()) {
        if (rooms[id]?['state'] == 'formal') unawaited(migrate(id));
      }
    } catch (_) {
      /* Offline history must remain readable. */
    } finally {
      _polling = false;
      if (_again) {
        _again = false;
        unawaited(sync());
      }
    }
  }

  Future<void> erase(int id) => _serial(() async {
    if (owner != _actor || rooms[id] == null || !ended(rooms[id]!)) {
      throw '当前会话不可删除';
    }
    _rev++;
    await _deleted(id).writeAsString('1', flush: true);
    _gone.add(id);
    _keys.remove(id);
    records.remove(id);
    _mediaCache.removeWhere((k, _) => k.startsWith('$id:'));
    _videoThumbCache.removeWhere((k, _) => k.startsWith('$id:'));
    rooms.remove(id);
    notifyListeners();
    try {
      await _storage.delete(key: _prefix(id));
    } finally {
      if (await _dir(id).exists()) await _dir(id).delete(recursive: true);
    }
  });
  Future<void> local(int id) => _serial(() async {
    if (owner != _actor || !rooms.containsKey(id)) return;
    reading = id;
    final rows = <FlashData>[];
    await for (final f in _dir(id).list()) {
      final n = f.uri.pathSegments.last;
      if (!n.endsWith('.0')) continue;
      try {
        final packet = await _read(id, n);
        final msg = jsonDecode(packet['raw']) as FlashData;
        msg['proof'] = packet;
        rows.add(msg);
      } catch (_) {
        continue;
      }
    }
    rows.sort((a, b) => (a['at'] as int).compareTo(b['at']));
    records[id] = rows;
    rooms[id]!['unread'] = 0;
    rooms[id]!.remove('mentioned');
    await _save(id, 'room', rooms[id]!);
    notifyListeners();
  });
  Future<void> receive(FlashData event) async {
    if (event['type'] == 'flashChanged') {
      await sync();
      return;
    }
    if (event['type'] != 'flashPacket') return;
    try {
      final a = _actor;
      await bind();
      final msg = jsonDecode(event['raw']) as FlashData;
      final id = msg['room'] as int;
      if (!rooms.containsKey(id) && !_gone.contains(id)) {
        final r = await api('status', {'id': id});
        await _serial(() async {
          if (a == owner && a == _actor) await _put(r['room']);
        });
      }
      await _serial(() async {
        final room = rooms[id];
        if (a != owner ||
            a != _actor ||
            room == null ||
            _gone.contains(id) ||
            _closed.contains(room['state']) ||
            !_packetKey.hasMatch(msg['key'])) {
          return;
        }
        final part = msg['part'] as int;
        if (part < 0 || part > 256) return;
        final name = '${msg['key']}.$part';
        if (await _file(id, name).exists()) return;
        final packet = {'raw': event['raw'], 'mac': event['mac']};
        await _save(id, name, packet);
        if (part == 0) {
          msg['proof'] = packet;
          records[id]?.add(msg);
          room['last'] = _preview(msg).characters.take(100).toString();
          room['updated'] = msg['at'];
          if (msg['sender'] != a && reading != id) {
            room['unread'] = (room['unread'] ?? 0) + 1;
            if (msg['mention'] == a) room['mentioned'] = true;
          }
          await _save(id, 'room', room);
          notifyListeners();
        }
        if (room['state'] == 'formal') unawaited(migrate(id));
      });
    } catch (_) {
      if (event['mine'] == true) throw '本机保存失败，请检查剩余空间';
    }
  }

  Future<void> send(
    int id,
    FlashData body, {
    Uint8List? bytes,
    void Function(double)? progress,
  }) async {
    final actor = owner;
    final r = rooms[id];
    if (r == null || ended(r) || r['state'] != 'live') throw '当前群聊已结束';
    final nonce = _nonce();
    Future<void> post(int part, FlashData fields) async {
      if (owner != actor) throw '账号已切换';
      final result = await api('send', {
        'id': id,
        'nonce': nonce,
        'part': part,
        ...fields,
      });
      await receive({...result['packet'], 'mine': true});
    }

    if (bytes != null) {
      if (bytes.isEmpty || bytes.length > _maxSize) throw '附件需在 9 MB 以内';
      body = {
        ...body,
        'digest': sha256.convert(bytes).toString(),
        'size': bytes.length,
      };
      for (int start = 0; start < bytes.length; start += _slice) {
        final end = min(start + _slice, bytes.length);
        await post(start ~/ _slice + 1, {
          'data': base64Encode(Uint8List.sublistView(bytes, start, end)),
        });
        progress?.call(end / bytes.length);
      }
    }
    await post(0, body);
  }

  Uint8List? cachedMedia(int id, String key) => _mediaCache['$id:$key'];

  Uint8List? cachedVideoThumb(int id, String key) =>
      _videoThumbCache['$id:$key'];

  void rememberVideoThumb(int id, String key, Uint8List bytes) {
    final cacheKey = '$id:$key';
    _videoThumbCache.remove(cacheKey);
    _videoThumbCache[cacheKey] = bytes;
    while (_videoThumbCache.length > 24) {
      _videoThumbCache.remove(_videoThumbCache.keys.first);
    }
  }

  void _rememberMedia(int id, String key, Uint8List bytes) {
    final cacheKey = '$id:$key';
    _mediaCache.remove(cacheKey);
    _mediaCache[cacheKey] = bytes;
    while (_mediaCache.length > 24) {
      _mediaCache.remove(_mediaCache.keys.first);
    }
  }

  Future<Uint8List> media(int id, FlashData msg, {bool cloud = false}) async {
    final key = msg['key']?.toString() ?? '';
    final cached = key.isEmpty ? null : _mediaCache['$id:$key'];
    if (cached != null) return cached;
    final data = BytesBuilder(copy: false);
    for (int i = 1; data.length < msg['size'] && i <= 256; i++) {
      final name = '$key.$i';
      FlashData piece;
      if (await _file(id, name).exists()) {
        piece = jsonDecode((await _read(id, name))['raw']);
      } else if (cloud) {
        final res = await api('history', {
          'id': id,
          'key': key,
          'part': i,
        });
        if (res['rows'].isEmpty) throw '该附件尚未补交完整';
        piece = res['rows'].first;
      } else {
        throw '未接收完整附件，服务器没有临时备份';
      }
      data.add(base64Decode(piece['data']));
    }
    final bytes = data.takeBytes();
    if (sha256.convert(bytes).toString() != msg['digest']) throw '附件不完整';
    if (key.isNotEmpty) _rememberMedia(id, key, bytes);
    return bytes;
  }

  Future<void> migrate(int id) async {
    if (rooms[id]?['state'] != 'formal' || !syncing.add(id)) return;
    final a = owner;
    failed.remove(id);
    try {
      final all = await _dir(id)
          .list()
          .where(
            (f) => RegExp(
              r'^[0-9a-f]{64}\.\d+$',
            ).hasMatch(f.uri.pathSegments.last),
          )
          .toList();
      all.sort((a, b) => a.path.compareTo(b.path));
      final ack = _file(id, 'accepted');
      final done = await ack.exists()
          ? (await ack.readAsLines()).toSet()
          : <String>{};
      for (final f in all) {
        final n = f.uri.pathSegments.last;
        if (done.contains(n) ||
            !await _file(id, '${n.split('.').first}.0').exists()) {
          continue;
        }
        if (a != owner || owner != _actor || rooms[id]?['state'] != 'formal') {
          return;
        }
        final packet = await _read(id, n);
        await api('import', {'id': id, ...packet});
        await ack.writeAsString('$n\n', mode: FileMode.append, flush: true);
      }
    } catch (_) {
      if (a == owner) failed.add(id);
    } finally {
      if (a == owner) {
        syncing.remove(id);
        notifyListeners();
      }
    }
  }

  Future<void> mute(int id) => _serial(() async {
    final r = rooms[id]!;
    r['mute'] = r['mute'] != true;
    await _save(id, 'room', r);
    notifyListeners();
  });
}

String _preview(FlashData m) => switch (m['kind']) {
  'text' => m['body'],
  'image' => '[图片]',
  'video' => '[视频]',
  'audio' => '[语音]',
  'reaction' => '[表情回应]',
  'recall' => '已撤回一条消息',
  _ => '[文件] ${m['body']}',
};

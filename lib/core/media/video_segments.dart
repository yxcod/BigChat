import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';
import '../config/app_config.dart';
import '../../utils/storageUtil.dart';

/// One playback lease. Loopback URL contains only a random nonce.
class VideoSegments {
  static const blockSize = 1024 * 1024, limitKey = 'qx.video.segment.limit';
  static int get limit =>
      const [512, 1024, 2048, 4096].contains(StorageUtil.getInt(limitKey))
      ? StorageUtil.getInt(limitKey)!
      : 2048;
  static Future<Directory> root() async =>
      Directory('${(await getTemporaryDirectory()).path}/qx_video_blocks');
  static Future<void> trim({bool clear = false, Directory? directory}) async {
    try {
      final dir = directory ?? await root();
      if (!await dir.exists()) return;
      final files = <(File, FileStat)>[];
      var size = 0;
      await for (final e in dir.list(followLinks: false)) {
        if (e is! File) continue;
        final stat = await e.stat();
        if (!e.path.endsWith('.block') &&
            DateTime.now().difference(stat.modified).inHours < 1) {
          continue;
        }
        files.add((e, stat));
        size += stat.size;
      }
      files.sort((a, b) => a.$2.modified.compareTo(b.$2.modified));
      for (final pair in files) {
        if (!clear && size <= limit * blockSize) break;
        try {
          await pair.$1.delete();
          size -= pair.$2.size;
        } on FileSystemException {
          continue;
        }
      }
    } on FileSystemException {
      return;
    }
  }

  final Uri upstream;
  final String account;
  final String Function() active;
  final bool persistent;
  final Directory directory;
  final Map<String, String> headers;
  final _client = HttpClient()
    ..autoUncompress = false
    ..connectionTimeout = const Duration(seconds: 12);
  final _pending = <int, Future<Uint8List>>{}, _memory = <int, Uint8List>{};
  HttpServer? _server;
  late String _key, _etag;
  late int length;
  late Uri uri;
  bool _closed = false;
  int hits = 0, requests = 0;
  static int _writes = 0;
  static Future<void>? _cleaning;
  VideoSegments._(
    this.upstream,
    this.account,
    this.active,
    this.headers,
    this.directory,
    this.persistent,
  );
  static Future<VideoSegments> start({
    required Uri source,
    required String account,
    required String Function() active,
    required Map<String, String> headers,
    Directory? directory,
    bool persistent = true,
  }) async {
    if (!AppConfig.isServer(source) &&
        !(source.scheme == 'http' &&
            source.host == '127.0.0.1' &&
            headers.isEmpty)) {
      throw const HttpException('无效的媒体来源');
    }
    final proxy = VideoSegments._(
      source,
      account,
      active,
      headers,
      directory ?? await root(),
      persistent,
    );
    try {
      await proxy._start();
      return proxy;
    } catch (_) {
      proxy.close();
      rethrow;
    }
  }

  void _guard() {
    if (_closed || account.isEmpty || active() != account) {
      throw const HttpException('播放已结束');
    }
  }

  Future<HttpClientResponse> _request(
    int start,
    int end, {
    bool probe = false,
  }) async {
    _guard();
    final target = Uri.parse(AppConfig.requestUrl(upstream.toString()));
    try {
      final q = await _client.getUrl(target);
      q.followRedirects = false;
      headers.forEach(q.headers.set);
      q.headers.set('Accept-Encoding', 'identity');
      q.headers.set('Range', 'bytes=$start-$end');
      if (!probe) q.headers.set('If-Range', _etag);
      final r = await q.close().timeout(const Duration(seconds: 20));
      if (r.statusCode != 206 || r.contentLength != end - start + 1) {
        await r.listen((_) {}, onError: (_) {}).cancel();
        if (const {502, 503, 504}.contains(r.statusCode)) {
          AppConfig.routes.failed(target);
        }
        throw HttpException('无法读取视频片段 ${r.statusCode}');
      }
      return r;
    } on SocketException {
      if (!_closed) AppConfig.routes.failed(target);
      rethrow;
    } on TimeoutException {
      if (!_closed) AppConfig.routes.failed(target);
      rethrow;
    }
  }

  Future<void> _start() async {
    // Revalidate permissions even for a warm disk cache.
    final r = await _request(0, 0, probe: true);
    await r.drain<void>().timeout(const Duration(seconds: 12));
    final range = r.headers.value('content-range') ?? '';
    length = int.tryParse(range.split('/').last) ?? 0;
    _etag = r.headers.value('etag') ?? '';
    if (length <= 0 ||
        range != 'bytes 0-0/$length' ||
        _etag.isEmpty ||
        (r.headers.value('cache-control') ?? '').contains('no-store')) {
      throw const HttpException('媒体不支持缓存');
    }
    _key = sha256
        .convert(
          utf8.encode(
            jsonEncode([
              account,
              AppConfig.transferIdentity(upstream.toString()),
              _etag,
              length,
            ]),
          ),
        )
        .toString();
    if (persistent) await directory.create(recursive: true);
    _guard();
    await _listen();
  }

  Future<void> _listen() async {
    final server = _server = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    final random = Random.secure();
    final nonce = base64UrlEncode(
      List.generate(24, (_) => random.nextInt(256)),
    );
    uri = Uri.parse('http://127.0.0.1:${server.port}/$nonce.mp4');
    server.listen(_serve, onError: (_) {});
  }

  Future<Uint8List> Function(int, int)? _secureRead;
  static Future<VideoSegments> vault(
    String owner,
    int size,
    Future<Uint8List> Function(int, int) read,
  ) async {
    final proxy = VideoSegments._(
      Uri(),
      owner,
      () => AppConfig.sessionAccount?.call() ?? '',
      const {},
      Directory(''),
      false,
    );
    proxy._secureRead = read;
    proxy._key = 'memory';
    proxy.length = size;
    proxy._guard();
    await proxy._listen();
    return proxy;
  }

  Future<Uint8List> _block(int index) async {
    final start = index * blockSize, end = min(start + blockSize, length) - 1;
    final file = File('${directory.path}/$_key-$index.block');
    if (persistent) {
      try {
        if (await file.exists() && await file.length() == end - start + 1) {
          final bytes = await file.readAsBytes();
          if (bytes.length == end - start + 1) {
            hits++;
            unawaited(
              file.setLastModified(DateTime.now()).catchError((_) => file),
            );
            return bytes;
          }
        }
      } on FileSystemException {
        // Cache is best effort. Keep streaming.
      }
    } else if (_memory.containsKey(index)) {
      hits++;
      return _memory[index]!;
    }
    if (_secureRead != null) {
      final data = await _secureRead!(start, end + 1);
      _guard();
      if (data.length != end - start + 1) throw const HttpException('视频片段不完整');
      if (_memory.length >= 4) _memory.remove(_memory.keys.first);
      return _memory[index] = data;
    }
    final r = await _request(start, end);
    requests++;
    if (r.headers.value('etag') != _etag ||
        r.headers.value('content-range') != 'bytes $start-$end/$length') {
      await r.listen((_) {}, onError: (_) {}).cancel();
      throw const HttpException('文件已更新');
    }
    final b = BytesBuilder(copy: false);
    await for (final data in r.timeout(const Duration(seconds: 30))) {
      _guard();
      b.add(data);
    }
    if (b.length != end - start + 1) throw const HttpException('视频片段不完整');
    final bytes = b.takeBytes();
    if (persistent) {
      final part = File('${file.path}.${uri.port}.tmp');
      try {
        await part.writeAsBytes(bytes);
        await part.rename(file.path);
        if (++_writes % 32 == 1 && _cleaning == null) {
          _cleaning = trim(
            directory: directory,
          ).whenComplete(() => _cleaning = null);
        }
      } on FileSystemException {
        // Cache is best effort. Keep streaming.
      }
    } else {
      if (_memory.length >= 12) _memory.remove(_memory.keys.first);
      _memory[index] = bytes;
    }
    return bytes;
  }

  int _serving = 0;
  Future<void> _serve(HttpRequest req) async {
    final res = req.response;
    var ended = false;
    unawaited(
      res.done.then<void>(
        (_) {
          ended = true;
        },
        onError: (_) {
          ended = true;
        },
      ),
    );
    _serving++;
    try {
      if (req.uri.path != uri.path ||
          !['GET', 'HEAD'].contains(req.method) ||
          _serving > 8) {
        res.statusCode = 403;
        return;
      }
      _guard();
      final range = req.headers.value('range');
      int lo = 0, hi = length - 1;
      if (range != null) {
        final m = RegExp(r'^bytes=(\d*)-(\d*)$').firstMatch(range);
        if (m == null || range == 'bytes=-') {
          res.statusCode = 416;
          return;
        }
        if (m[1]!.isEmpty) {
          lo = max(0, length - int.parse(m[2]!));
        } else {
          lo = int.parse(m[1]!);
          hi = min(hi, int.tryParse(m[2]!) ?? hi);
        }
        if (lo > hi) {
          res.statusCode = 416;
          res.headers.set(
            'Content-Range',
            'bytes *'
                '/$length',
          );
          return;
        }
        res.statusCode = 206;
        res.headers.set('Content-Range', 'bytes $lo-$hi/$length');
      }
      res.headers.set('Accept-Ranges', 'bytes');
      res.headers.set('Cache-Control', 'no-store');
      res.headers.set('Content-Type', 'video/mp4');
      res.contentLength = hi - lo + 1;
      if (req.method == 'HEAD') return;
      while (lo <= hi && !ended) {
        _guard();
        final index = lo ~/ blockSize;
        final bytes = await (_pending[index] ??= _block(index).whenComplete(() {
          _pending.remove(index);
        }));
        _guard();
        final offset = lo % blockSize,
            n = min(hi - lo + 1, bytes.length - offset);
        res.add(Uint8List.sublistView(bytes, offset, offset + n));
        await res.flush();
        lo += n;
      }
    } catch (_) {
      try {
        res.statusCode = 502;
        res.contentLength = 0;
      } catch (_) {}
    } finally {
      _serving--;
      try {
        await res.close();
      } catch (_) {}
    }
  }

  void close() {
    _closed = true;
    _client.close(force: true);
    _server?.close(force: true);
    _memory.clear();
  }
}

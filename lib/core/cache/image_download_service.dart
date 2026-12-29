import 'dart:async';

import 'package:flutter_base/core/config/app_config.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:http/http.dart' as http;

/// Opt-in process-local counters. Never retain image URLs, keys or headers.
class ImageDiagnostics {
  static ImageDiagnostics? active;
  int previews = 0, warm = 0, originalsOnDisk = 0, diskHits = 0;
  int failed = 0, skipped = 0, fallback = 0, reported = 0;
  int resumed = 0, recoveredBytes = 0;
  int serverQueue = 0, serverWork = 0;
  int frames = 0, frameMs = 0;
  int lookups = 0, lookupMs = 0;
  final thumbs = ImageTransfers();
  final originals = ImageTransfers();

  void frame(Stopwatch watch) {
    frameMs += watch.elapsedMilliseconds;
    frames++;
  }

  String summary() => [
    '列表预览 $previews 次，内存直接显示 $warm 次',
    '本地原图命中 $originalsOnDisk 次，磁盘文件命中 $diskHits 次',
    if (lookups > 0) '原图缓存查询均值 ${lookupMs ~/ lookups} ms（$lookups 次）',
    '解码到首帧均值 ${frames == 0 ? "—" : "${frameMs ~/ frames} ms"}（$frames 次）',
    '跳过排队 $skipped 次，下载失败 $failed 次',
    if (resumed > 0)
      '断点续传成功 $resumed 次，复用 ${(recoveredBytes / 1024).toStringAsFixed(1)} KiB',
    thumbs.summary('缩略图'),
    originals.summary('原图'),
    if (reported > 0)
      '服务器报告 $reported 次，回传源文件 $fallback 次\n平均排队 ${serverQueue ~/ reported} ms，处理 ${serverWork ~/ reported} ms'
    else
      '尚未收到服务端缩略图耗时数据',
  ].join('\n\n');
}

class ImageTransfers {
  int count = 0, bytes = 0, queueMs = 0, headersMs = 0, bodyUs = 0;
  String summary(String name) {
    if (count == 0) return '$name暂无下载记录';
    final rate = bodyUs == 0
        ? '—'
        : (bytes * 1000000 / 1024 / bodyUs).toStringAsFixed(0);
    return '$name $count 次，共 ${(bytes / 1024).toStringAsFixed(1)} KiB\n'
        '平均排队 ${queueMs ~/ count} ms，等待响应头 ${headersMs ~/ count} ms\n'
        '平均接收 ${bodyUs ~/ count ~/ 1000} ms，单请求接收速率 $rate KiB/s';
  }
}

class _Pending {
  _Pending(this.key, this.priority);
  final String key;
  final int priority;
  final ready = Completer<void>();
  final waiting = Stopwatch()..start();
}

/// WebHelper still deduplicates requests by cache key. Own the queue here so a
/// tapped photo can overtake list work even when many items are being built.
class ImageDownloadService extends FileService {
  ImageDownloadService(this.keyFor, {http.Client? client})
    : _client = client ?? http.Client() {
    // Do not hide requests behind WebHelper's separate FIFO of ten.
    concurrentFetches = 128;
  }

  final String Function(String) keyFor;
  final http.Client _client;
  final _pending = <_Pending>[];
  final _views = <String, List<bool Function()>>{};
  int _active = 0, _limit = 4, _fast = 0;
  int get limit => _limit;

  static bool _onScreen() => true;

  void Function() retain(String key, {bool Function() visible = _onScreen}) {
    final watchers = _views.putIfAbsent(key, () => []);
    watchers.add(visible);
    return () {
      watchers.remove(visible);
      if (watchers.isNotEmpty) return;
      _views.remove(key);
      // A replacement tile may bind the same key in this frame.
      scheduleMicrotask(() {
        if (_views.containsKey(key)) return;
        _pending.removeWhere((item) {
          if (item.key != key || item.priority == 0) return false;
          ImageDiagnostics.active?.skipped++;
          item.ready.completeError(const ImageSkipped());
          return true;
        });
      });
    };
  }

  int _rank(_Pending item) {
    if (item.priority == 0) return 0;
    final watchers = _views[item.key];
    if (watchers != null && !watchers.any((visible) => visible())) return 3;
    return item.waiting.elapsedMilliseconds > 1500 ? 1 : item.priority;
  }

  void _pump() {
    while (_pending.isNotEmpty && _active < _limit) {
      var best = _pending.first;
      var rank = _rank(best);
      for (final item in _pending.skip(1)) {
        if (rank == 0) break;
        final candidate = _rank(item);
        if (candidate < rank) {
          best = item;
          rank = candidate;
        }
      }
      // Only prefetch within Flutter's existing cache extent when idle.
      if (rank == 3 && _active > 0) return;
      if (rank != 0 && _active >= _limit - 1) return;
      _pending.remove(best);
      _active++;
      best.ready.complete();
    }
  }

  @override
  Future<FileServiceResponse> get(
    String url, {
    Map<String, String>? headers,
  }) async {
    final uri = Uri.parse(AppConfig.requestUrl(url));
    final auth = AppConfig.mediaHeaders(uri.toString());
    final thumb = uri.queryParameters['thumb'] == '1';
    final priority = !thumb
        ? 0
        : uri.queryParameters['side'] == '128'
        ? 2
        : 1;
    final item = _Pending(keyFor(url), priority);
    _pending.add(item);
    _pump();
    await item.ready.future;
    final stats = uri.queryParameters['privacy'] == '1'
        ? null
        : ImageDiagnostics.active;
    final queued = item.waiting.elapsedMilliseconds;
    final watch = Stopwatch()..start();
    var abort = Completer<void>();
    var released = false;
    void finish(bool success) {
      if (released) return;
      released = true;
      if (!success) stats?.failed++;
      if (thumb) {
        final ms = watch.elapsedMilliseconds;
        if (!success || ms > 1500) {
          if (_limit > 3) _limit--;
          _fast = 0;
        } else if (ms < 350 && ++_fast >= 6) {
          if (_limit < 6) _limit++;
          _fast = 0;
        } else if (ms >= 350) {
          _fast = 0;
        }
      }
      _active--;
      _pump();
    }

    try {
      final req = http.AbortableRequest('GET', uri, abortTrigger: abort.future);
      if (headers != null) req.headers.addAll(headers);
      if (auth.isNotEmpty) {
        req.followRedirects = false;
        req.headers.addAll(auth);
      }
      final response = await _client
          .send(req)
          .timeout(const Duration(seconds: 15));
      final headerMs = watch.elapsedMilliseconds;
      final code = response.statusCode;
      if (const {502, 503, 504}.contains(code)) AppConfig.routes.failed(uri);
      if (code != 200 && code != 202) {
        // The cache manager ignores the body of validators and errors.
        await response.stream.listen(null).cancel();
        finish(code == 304);
        return HttpGetResponse(response);
      }
      // A full disk can make the cache manager fail before listening.
      final unclaimed = Timer(const Duration(seconds: 15), () {
        if (!abort.isCompleted) abort.complete();
        finish(false);
      });
      Stream<List<int>> body() async* {
        unclaimed.cancel();
        final transfer = Stopwatch()..start();
        var bytes = 0;
        var complete = false;
        try {
          final length = response.contentLength;
          final tag = response.headers['etag'];
          final resumable =
              code == 200 &&
              (uri.path.endsWith('/api/image/download') ||
                  uri.path.endsWith('/api/group/resource/download')) &&
              uri.queryParameters['privacy'] != '1' &&
              response.headers['accept-ranges'] == 'bytes' &&
              !response.headers.containsKey('content-encoding') &&
              !(response.headers['cache-control'] ?? '').contains('no-store') &&
              length != null &&
              length > 0 &&
              tag != null &&
              tag.startsWith('"') &&
              tag.endsWith('"');
          var current = response;
          var saved = 0;
          while (true) {
            try {
              await for (final chunk in current.stream.timeout(
                Duration(seconds: resumable && saved == 0 ? 8 : 15),
              )) {
                bytes += chunk.length;
                if (resumable && bytes > length) {
                  throw const FormatException('Unexpected image length');
                }
                yield chunk;
              }
              if (resumable && bytes != length) {
                throw http.ClientException('Incomplete image');
              }
              break;
            } catch (error) {
              // Never retry a completed request, an HTTP error or a cancelled
              // consumer. Resume once within this same cache write.
              if (!resumable ||
                  saved != 0 ||
                  bytes == 0 ||
                  bytes >= length ||
                  (error is! TimeoutException &&
                      error is! http.ClientException)) {
                rethrow;
              }
              saved = bytes;
              abort.complete();
              abort = Completer<void>();
              final retry = http.AbortableRequest(
                'GET',
                uri,
                abortTrigger: abort.future,
              );
              if (headers != null) retry.headers.addAll(headers);
              if (auth.isNotEmpty) {
                retry.followRedirects = false;
                retry.headers.addAll(auth);
              }
              retry.headers.remove('If-None-Match');
              retry.headers.remove('If-Modified-Since');
              retry.headers['Range'] = 'bytes=$saved-';
              retry.headers['If-Range'] = tag;
              current = await _client
                  .send(retry)
                  .timeout(const Duration(seconds: 15));
              if (current.statusCode != 206 ||
                  current.headers['etag'] != tag ||
                  current.headers['content-range'] !=
                      'bytes $saved-${length - 1}/$length' ||
                  current.contentLength != length - saved ||
                  current.headers.containsKey('content-encoding') ||
                  current.headers['x-image-preview'] !=
                      response.headers['x-image-preview'] ||
                  current.headers['content-type'] !=
                      response.headers['content-type']) {
                await current.stream.listen(null).cancel();
                throw const FormatException('Image changed during resume');
              }
            }
          }
          if (saved > 0 && stats != null) {
            stats.resumed++;
            stats.recoveredBytes += saved;
          }
          complete = true;
          if (stats != null && stats == ImageDiagnostics.active) {
            final sample = thumb ? stats.thumbs : stats.originals;
            sample.count++;
            sample.queueMs += queued;
            sample.headersMs += headerMs;
            sample.bodyUs += transfer.elapsedMicroseconds;
            sample.bytes += bytes;
            if (thumb && response.headers.containsKey('x-image-preview')) {
              stats.reported++;
              if (response.headers['x-image-preview'] == 'source') {
                stats.fallback++;
              }
              stats.serverQueue +=
                  int.tryParse(response.headers['x-preview-queue-ms'] ?? '') ??
                  0;
              stats.serverWork +=
                  int.tryParse(response.headers['x-preview-work-ms'] ?? '') ??
                  0;
            }
          }
        } finally {
          if (!complete && !abort.isCompleted) abort.complete();
          finish(complete);
        }
      }

      return HttpGetResponse(
        http.StreamedResponse(
          body(),
          code,
          headers: response.headers,
          contentLength: response.contentLength,
        ),
      );
    } catch (error) {
      if (error is TimeoutException || error is http.ClientException) {
        AppConfig.routes.failed(uri);
      }
      if (!abort.isCompleted) abort.complete();
      finish(false);
      rethrow;
    }
  }
}

class ImageSkipped implements Exception {
  const ImageSkipped();
}

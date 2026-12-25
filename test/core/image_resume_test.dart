import 'dart:async';
import 'dart:io';

import 'package:flutter_base/core/cache/app_image_cache.dart';
import 'package:flutter_base/core/cache/image_download_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

const _url = 'https://server/api/image/download?thumb=1&side=320';

class _Broken extends http.BaseClient {
  _Broken(this.mode);
  final String mode;
  final calls = <http.BaseRequest>[];
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    calls.add(request);
    final first = calls.length == 1;
    Stream<List<int>> data() async* {
      if (first) {
        yield [1, 2, 3];
        throw TimeoutException('idle');
      }
      yield [4, 5];
      if (mode == 'twice') throw TimeoutException('idle');
      yield [6];
    }

    return http.StreamedResponse(
      data(),
      first || mode == 'full' ? 200 : 206,
      contentLength: first ? 6 : 3,
      headers: {
        if (mode != 'old') 'accept-ranges': 'bytes',
        'etag': !first && mode == 'changed' ? '"v2"' : '"v1"',
        if (!first)
          'content-range': mode == 'offset' ? 'bytes 2-5/6' : 'bytes 3-5/6',
        if (mode == 'private') 'cache-control': 'no-store',
        'x-image-preview': !first && mode == 'source' ? 'source' : '320',
      },
    );
  }
}

void main() {
  tearDown(() => ImageDiagnostics.active = null);
  test('中断后仅补齐缺少的字节，保留原来的图片版本', () async {
    final stats = ImageDiagnostics.active = ImageDiagnostics();
    final client = _Broken('ok');
    final svc = ImageDownloadService(AppImageCache.cacheKey, client: client);
    final result = await svc.get(_url, headers: {'If-None-Match': '"v0"'});
    expect(await result.content.expand((b) => b).toList(), [1, 2, 3, 4, 5, 6]);
    expect(client.calls.length, 2);
    expect(client.calls.last.headers['Range'], 'bytes=3-');
    expect(client.calls.last.headers['If-Range'], '"v1"');
    expect(client.calls.last.headers.containsKey('If-None-Match'), isFalse);
    expect(stats.resumed, 1);
    expect(stats.recoveredBytes, 3);
    expect(stats.thumbs.bytes, 6);
  });
  for (final mode in [
    'old',
    'private',
    'privacy',
    'offset',
    'changed',
    'full',
    'source',
    'twice',
  ]) {
    test('不拼接错误响应或重复重试 $mode', () async {
      final client = _Broken(mode);
      final svc = ImageDownloadService(AppImageCache.cacheKey, client: client);
      final result = await svc.get(
        mode == 'privacy' ? '$_url&privacy=1' : _url,
      );
      final skip = ['old', 'private', 'privacy'].contains(mode);
      await expectLater(
        result.content.drain<void>(),
        throwsA(
          skip || mode == 'twice'
              ? isA<TimeoutException>()
              : isA<FormatException>(),
        ),
      );
      expect(client.calls.length, skip ? 1 : 2);
    });
  }
  test('真实 HTTP 连接中断后继续写入同一条响应流', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final client = http.Client();
    addTearDown(() async {
      client.close();
      await server.close(force: true);
    });
    var calls = 0;
    server.listen((req) async {
      calls++;
      final resp = req.response;
      resp.headers.set('Accept-Ranges', 'bytes');
      resp.headers.set('ETag', '"test"');
      if (calls == 1) {
        resp.contentLength = 6;
        final socket = await resp.detachSocket();
        socket.add([1, 2, 3]);
        await socket.flush();
        await socket.close();
      } else {
        expect(req.headers.value('range'), 'bytes=3-');
        resp.statusCode = 206;
        resp.headers.set('Content-Range', 'bytes 3-5/6');
        resp.contentLength = 3;
        resp.add([4, 5, 6]);
        await resp.close();
      }
    });
    final svc = ImageDownloadService(AppImageCache.cacheKey, client: client);
    final resp = await svc.get(
      'http://127.0.0.1:${server.port}/api/image/download',
    );
    expect(await resp.content.expand((v) => v).toList(), [1, 2, 3, 4, 5, 6]);
    expect(calls, 2);
  });
}

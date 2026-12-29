import 'dart:async' show Completer;
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_base/core/network/large_transfer.dart';
import 'package:flutter_base/core/network/media_capacity.dart';
import 'package:flutter_base/core/media/chat_file.dart';
import 'package:flutter_base/core/media/video_media.dart';

void main() {
  late Directory temp;
  late HttpServer server;
  late Dio dio;
  late LargeTransfer client;
  late File source, output;
  late Future<void> Function(HttpRequest) handler;
  late String user;
  const route = '/api/file/download?userName=alice&fileName=test.bin';
  final bytes = Uint8List.fromList(
    List.generate(transferChunk * 2 + 123, (i) => i % 251),
  );
  final digest = sha256.convert(bytes).toString();
  final tag = '"sha256-$digest"';

  setUp(() async {
    user = 'alice';
    temp = await Directory.systemTemp.createTemp('qx-transfer-');
    source = await File('${temp.path}/file.bin').writeAsBytes(bytes);
    output = File('${temp.path}/out/file.bin');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      try {
        await handler(req);
      } finally {
        await req.response.close();
      }
    });
    dio = Dio(
      BaseOptions(
        baseUrl: 'http://127.0.0.1:${server.port}',
        headers: {'Content-Type': 'application/json;charset=UTF-8'},
      ),
    );
    client = LargeTransfer(
      dio,
      () => user,
      cacheRoot: Directory('${temp.path}/staging'),
      backoff: Duration.zero,
    );
  });
  tearDown(() async {
    dio.close(force: true);
    await server.close(force: true);
    await temp.delete(recursive: true);
  });

  void ack(HttpRequest req, int offset, {bool done = false}) {
    req.response.headers.contentType = ContentType.json;
    req.response.write(
      jsonEncode({
        'code': 100,
        'offset': offset,
        'complete': done,
        if (done) 'sha256': digest,
      }),
    );
  }

  test(
    'drive duplicate receipt avoids sending content; quota denial stops before append',
    () async {
      var count = 0;
      handler = (req) async {
        await req.drain();
        final q = req.uri.queryParameters;
        expect(q['op'], 'status');
        expect(q['kind'], 'drive');
        expect(q['request'], digest);
        expect(q['parent'], 'folder');
        if (++count == 1) {
          ack(req, bytes.length, done: true);
        } else {
          req.response.statusCode = 452;
        }
      };
      Future<Response> send() => client.upload(
        file: source,
        owner: user,
        name: 'test.bin',
        kind: 'drive',
        driveRequest: digest,
        parent: 'folder',
      );
      expect((await send()).data['complete'], isTrue);
      await expectLater(
        send(),
        throwsA(
          isA<TransferFailure>().having(
            (e) => e.message,
            'reason',
            contains('云盘空间不足'),
          ),
        ),
      );
      expect(count, 2);
    },
  );

  test(
    'raw upload resumes, retries lost chunk and finish receipts without duplicates',
    () async {
      final seen = <String>[];
      final sink = BytesBuilder()..add(bytes.sublist(0, 501));
      final progress = <int>[];
      String? requestId;
      handler = (req) async {
        final q = req.uri.queryParameters;
        expect(req.uri.path, '/api/transfer');
        expect(q['name'], '演示 文件.mp4');
        expect(q['userName'], user);
        expect(q['request'], requestId ??= q['request']);
        expect(q['request'], hasLength(64));
        expect(req.headers.value('X-File-SHA256'), digest);
        final body = await req.fold<BytesBuilder>(
          BytesBuilder(),
          (a, b) => a..add(b),
        );
        final op = q['op']!;
        seen.add(op);
        if (op == 'append') {
          expect(body.length, lessThanOrEqualTo(transferChunk));
          final start = int.parse(q['offset']!);
          if (start == sink.length) sink.add(body.toBytes());
          if (seen.length == 2) {
            req.response.statusCode = 503;
            return;
          }
        } else {
          expect(body.length, 0);
        }
        if (op == 'finish' && seen.where((s) => s == 'finish').length == 1) {
          req.response.statusCode = 502;
          return;
        }
        ack(req, sink.length, done: op == 'finish');
      };
      await client.upload(
        file: source,
        owner: user,
        name: '演示 文件.mp4',
        kind: 'album',
        groupId: 5,
        onProgress: (n, total) {
          expect(total, bytes.length);
          if (n == total) expect(seen.last, 'finish');
          if (progress.isNotEmpty) expect(n, greaterThan(progress.last));
          progress.add(n);
        },
      );
      expect(progress.last, bytes.length);
      expect(sha256.convert(sink.takeBytes()).toString(), digest);
      expect(seen, [
        'status',
        'append',
        'append',
        'append',
        'finish',
        'finish',
      ]);
    },
  );

  test('rejects wrong account, 507 and unverified final receipt', () async {
    int count = 0;
    handler = (req) async {
      await req.drain<void>();
      if (++count == 1) {
        req.response.statusCode = 507;
        return;
      }
      ack(req, bytes.length);
    };
    Future<void> send(String owner) async {
      await client.upload(
        file: source,
        owner: owner,
        name: 'test.bin',
        kind: 'file',
      );
    }

    await expectLater(send('bob'), throwsA(isA<TransferFailure>()));
    expect(count, 0);
    await expectLater(
      send(user),
      throwsA(predicate<Object>(serverStorageFull)),
    );
    expect(count, 1);
    await expectLater(send(user), throwsA(isA<TransferFailure>()));
    expect(count, 3);
  });

  void serve(
    HttpRequest req, {
    bool corrupt = false,
    bool badRange = false,
    bool replace = false,
    bool noStore = false,
  }) {
    final res = req.response;
    final range = req.headers.value('range');
    final start = range == null || replace
        ? 0
        : int.parse(range.substring(6, range.length - 1));
    if (start > 0) {
      expect(req.headers.value('if-range'), tag);
      res.statusCode = 206;
      res.headers.set(
        'Content-Range',
        'bytes ${badRange ? 0 : start}-${bytes.length - 1}/${bytes.length}',
      );
    }
    res.headers.set('ETag', tag);
    res.headers.set('X-Content-SHA256', digest);
    if (noStore) res.headers.set('Cache-Control', 'no-store');
    final data = bytes.sublist(start);
    if (corrupt) data[0] ^= 1;
    res.contentLength = data.length;
    res.add(data);
  }

  test(
    'broken connection resumes at actual disk length and publishes exact bytes',
    () async {
      int count = 0;
      handler = (req) async {
        if (++count == 1) {
          final socket = await req.response.detachSocket(writeHeaders: false);
          socket.write(
            'HTTP/1.1 200 OK\r\nContent-Length: ${bytes.length}\r\nETag: $tag\r\nX-Content-SHA256: $digest\r\nConnection: close\r\n\r\n',
          );
          socket.add(bytes.sublist(0, 125000));
          await socket.flush();
          await socket.close();
          return;
        }
        expect(req.headers.value('range'), 'bytes=125000-');
        serve(req);
      };
      final response = await client.download(route, output.path);
      expect(response.headers.value('content-length'), '${bytes.length}');
      expect(count, 2);
      expect(sha256.convert(await output.readAsBytes()).toString(), digest);
    },
  );

  for (final mode in [
    'resume',
    'badRange',
    'replace',
    'noStore',
    'otherAccount',
  ]) {
    test('cancel then $mode', () async {
      final token = CancelToken();
      int calls = 0;
      handler = (req) async {
        if (++calls == 2) {
          expect(
            req.headers.value('range'),
            mode == 'noStore' || mode == 'otherAccount' ? isNull : isNotNull,
          );
        }
        serve(
          req,
          badRange: mode == 'badRange',
          replace: mode == 'replace',
          noStore: mode == 'noStore',
        );
      };
      await expectLater(
        client.download(
          route,
          output.path,
          cancelToken: token,
          onProgress: (n, _) {
            if (n > 100000) token.cancel();
          },
        ),
        throwsA(isA<DioException>()),
      );
      expect(await output.exists(), isFalse);
      if (mode == 'otherAccount') user = 'bob';
      final retry = client.download(route, output.path);
      if (mode == 'badRange') {
        await expectLater(retry, throwsA(isA<TransferFailure>()));
        expect(await output.exists(), isFalse);
      } else {
        await retry;
        expect(sha256.convert(await output.readAsBytes()).toString(), digest);
      }
      expect(calls, 2);
    });
  }

  test('preview switches to streaming before writing a long video', () async {
    handler = (req) async => serve(req);
    await expectLater(
      client.download(route, output.path, streamAbove: 4096),
      throwsA(isA<PreferStreaming>()),
    );
    expect(await output.exists(), isFalse);
    expect(await client.cacheRoot!.list().isEmpty, isTrue);
  });

  test('authentication failure does not retry', () async {
    var attempts = 0;
    handler = (req) async {
      attempts++;
      req.response.statusCode = 403;
    };
    await expectLater(
      client.download(route, output.path),
      throwsA(isA<DioException>()),
    );
    expect(attempts, 1);
    expect(await output.exists(), isFalse);
  });

  test('cancel during upload sends cleanup and never commits', () async {
    final token = CancelToken();
    final cancelled = Completer<void>();
    handler = (req) async {
      final op = req.uri.queryParameters['op'];
      expect(op, isNot('finish'));
      await req.drain<void>();
      if (op == 'append') {
        token.cancel();
        return;
      }
      ack(req, 0);
      if (op == 'cancel') cancelled.complete();
    };
    await expectLater(
      client.upload(
        file: source,
        owner: user,
        name: 'file.bin',
        kind: 'file',
        cancelToken: token,
      ),
      throwsA(isA<DioException>()),
    );
    await cancelled.future.timeout(const Duration(seconds: 5));
  });

  if (const bool.fromEnvironment('QX_TRANSFER_STRESS')) {
    test(
      '513 MiB loopback upload and download',
      () async {
        // SHA-256 of 513 MiB of zeros, generated independently using OpenSSL.
        const expected =
            'a3e2acbb469e4e59dde406f912e754c933c1ac0fb0092a3634d61d5073309c0c';
        const length = 513 * 1024 * 1024;
        final handle = await source.open(mode: FileMode.write);
        await handle.truncate(length);
        await handle.close();
        var offset = 0;
        final base = ProcessInfo.currentRss;
        var peak = base;
        void record(int n, int total) {
          final rss = ProcessInfo.currentRss;
          if (rss > peak) peak = rss;
        }

        handler = (req) async {
          final res = req.response;
          if (req.method == 'GET') {
            res.contentLength = length;
            res.headers.set('etag', '"sha256-$expected"');
            res.headers.set('x-content-sha256', expected);
            await res.addStream(source.openRead());
            return;
          }
          expect(req.headers.value('x-file-sha256'), expected);
          final q = req.uri.queryParameters;
          expect(int.parse(q['offset']!), offset);
          expect(req.contentLength, lessThanOrEqualTo(transferChunk));
          await for (final data in req) {
            offset += data.length;
          }
          res.headers.contentType = ContentType.json;
          res.write(
            jsonEncode({
              'code': 100,
              'offset': offset,
              'complete': q['op'] == 'finish',
              'sha256': expected,
            }),
          );
        };
        final stopwatch = Stopwatch()..start();
        await client.upload(
          file: source,
          owner: user,
          name: 'stress.bin',
          kind: 'file',
          onProgress: record,
          cancelToken: CancelToken(),
        );
        expect(offset, length);
        final uploadMs = stopwatch.elapsedMilliseconds;
        stopwatch.reset();
        await client.download(
          route,
          output.path,
          cancelToken: CancelToken(),
          onProgress: record,
        );
        expect(await output.length(), length);
        printOnFailure('RSS $peak');
        // ignore: avoid_print
        print(
          '513 MiB debug loopback: upload ${uploadMs}ms, download ${stopwatch.elapsedMilliseconds}ms, sampled process RSS (bytes) $base -> $peak',
        );
      },
      timeout: const Timeout(Duration(minutes: 4)),
    );
  }

  test('changed bytes never replace an existing file', () async {
    await output.create(recursive: true);
    await output.writeAsString('old');
    handler = (req) async => serve(req, corrupt: true);
    await expectLater(
      client.download(route, output.path),
      throwsA(isA<TransferFailure>()),
    );
    expect(await output.readAsString(), 'old');
  });
  test(
    'large video accepts 4 GiB sparse file, private limit retained',
    () async {
      final file = File('${temp.path}/large.mp4');
      final handle = await file.open(mode: FileMode.write);
      await handle.truncate(transferLimit);
      await handle.close();
      await validateVideoFile(file.path);
      expect(await validateChatFile(file.path), transferLimit);
      await expectLater(
        validateVideoFile(file.path, privacy: true),
        throwsA(isA<TransferFailure>()),
      );
      await expectLater(
        validateChatFile(file.path, privacy: true),
        throwsA(isA<TransferFailure>()),
      );
    },
  );
}

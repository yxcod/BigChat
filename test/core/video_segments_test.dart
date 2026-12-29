import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_base/core/media/video_segments.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'Range seek, coalescing, cross-session hits, isolated accounts, ETag and revocation',
    () async {
      final dir = Directory.systemTemp.createTempSync();
      final client = HttpClient();
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final src = Uri.parse('http://127.0.0.1:${server.port}/movie');
      String tag = '"v1"', actor = 'alice';
      var allowed = true;
      int loads = 0;
      const length = VideoSegments.blockSize * 2 + 12;
      server.listen((q) async {
        final r = q.response;
        if (!allowed) {
          r.statusCode = 403;
          await r.close();
          return;
        }
        final request = q.headers
            .value('range')!
            .substring(6)
            .split('-')
            .map(int.parse)
            .toList();
        final a = request.first, b = request.last;
        if (a != b) loads++;
        r.statusCode = 206;
        r.headers.set('Content-Range', 'bytes $a-$b/$length');
        r.headers.set('ETag', tag);
        r.contentLength = b - a + 1;
        r.add(
          Uint8List.fromList(List.generate(b - a + 1, (i) => (a + i) % 251)),
        );
        await r.close();
      });
      Future<VideoSegments> start({bool persist = true}) => VideoSegments.start(
        source: src,
        account: actor,
        active: () => actor,
        headers: {},
        directory: dir,
        persistent: persist,
      );
      final active = <VideoSegments>[];
      addTearDown(() async {
        for (final x in active) {
          x.close();
        }
        client.close(force: true);
        await server.close(force: true);
        await dir.delete(recursive: true);
      });
      Future<void> read(VideoSegments x, int a, int b) async {
        final q = await client.getUrl(x.uri);
        q.headers.set('Range', 'bytes=$a-$b');
        final r = await q.close();
        expect(r.statusCode, 206);
        final data = await r.fold<List<int>>([], (v, e) => v..addAll(e));
        expect(data, List.generate(b - a + 1, (i) => (i + a) % 251));
      }

      final first = await start();
      active.add(first);
      await Future.wait([read(first, 50, 81), read(first, 55, 79)]);
      expect(loads, 1);
      await read(
        first,
        VideoSegments.blockSize - 20,
        VideoSegments.blockSize + 20,
      );
      expect(loads, 2);
      first.close();
      final second = await start();
      active.add(second);
      await read(second, 70, 90);
      expect(loads, 2);
      await read(second, length - 5, length - 1);
      expect(loads, 3);
      actor = 'bob';
      final third = await start();
      active.add(third);
      await read(third, 50, 80);
      expect(loads, 4);
      tag = '"v2"';
      final next = await start();
      active.add(next);
      await read(next, 50, 80);
      expect(loads, 5);
      final shared = await start(persist: false);
      active.add(shared);
      await read(shared, 50, 80);
      await read(shared, 50, 80);
      expect(loads, 6);
      allowed = false;
      await expectLater(start(), throwsA(isA<HttpException>()));
      await VideoSegments.trim(clear: true, directory: dir);
      expect(dir.listSync(), isEmpty);
    },
  );
}

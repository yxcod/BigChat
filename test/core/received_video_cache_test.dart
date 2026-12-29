import 'dart:io';

import 'package:flutter_base/core/media/video_media.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const url =
      'https://media.test/api/video/download?userName=alice&videoName=alice_bob_1.mov';
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('received_video_');
  });
  tearDown(() => root.delete(recursive: true));

  test('接收完成后重新打开同一视频只读取本地文件', () async {
    var downloads = 0;
    Future<int> receive(String path) async {
      downloads++;
      final sink = File(path).openWrite();
      for (var i = 0; i < 64; i++) {
        sink.add(List.filled(65536, i));
      }
      await sink.close();
      expect(await cachedVideoPath(url, rootDirectory: root), isNull);
      return 64 * 65536;
    }

    final local = await cacheReceivedVideo(
      url,
      rootDirectory: root,
      download: receive,
    );
    final replay = await cacheReceivedVideo(
      '$url&v=2',
      rootDirectory: root,
      download: receive,
    );
    expect(replay, local);
    expect(await File(replay).length(), 64 * 65536);
    expect(downloads, 1);
    await File(local).delete();
    await cacheReceivedVideo(url, rootDirectory: root, download: receive);
    expect(downloads, 2);
  });

  for (final interrupted in [false, true]) {
    test(interrupted ? '中途退出不会遗留半个视频' : '收到的字节不足时不发布缓存', () async {
      await expectLater(
        cacheReceivedVideo(
          url,
          rootDirectory: root,
          download: (path) async {
            await File(path).writeAsBytes([1, 2]);
            if (interrupted) throw StateError('取消');
            return 100;
          },
        ),
        throwsStateError,
      );
      expect(await cachedVideoPath(url, rootDirectory: root), isNull);
      expect(root.listSync(recursive: true).whereType<File>(), isEmpty);
      final retry = await cacheReceivedVideo(
        url,
        rootDirectory: root,
        download: (path) async {
          await File(path).writeAsBytes([3, 4, 5]);
          return null;
        },
      );
      expect(await File(retry).readAsBytes(), [3, 4, 5]);
    });
  }
}

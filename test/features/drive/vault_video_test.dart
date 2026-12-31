import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_base/core/media/video_segments.dart';
import 'package:flutter_base/core/config/app_config.dart';

void main() {
  test('保险箱代理跨块拖动，只读目标片段，不使用磁盘缓存', () async {
    const n = VideoSegments.blockSize;
    AppConfig.sessionAccount = () => 'test';
    final offsets = <int>[];
    final proxy = await VideoSegments.vault('test', 3 * n + 5, (a, b) async {
      offsets.add(a);
      return Uint8List.fromList(List.generate(b - a, (i) => (a + i) % 251));
    });
    final client = HttpClient();
    try {
      final req = await client.getUrl(proxy.uri);
      req.headers.set('Range', 'bytes=${3 * n - 3}-${3 * n + 4}');
      final r = await req.close();
      expect(r.statusCode, 206);
      final out = await r.fold<List<int>>([], (a, b) => a..addAll(b));
      expect(out, List.generate(8, (i) => (3 * n - 3 + i) % 251));
      expect(offsets, [2 * n, 3 * n]);
    } finally {
      proxy.close();
      client.close(force: true);
      AppConfig.sessionAccount = null;
    }
  });
}

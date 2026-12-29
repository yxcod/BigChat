import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_base/core/network/media_capacity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('空间不足只映射 HTTP 507', () {
    final request = RequestOptions(path: '/api/image/upload');
    for (final code in [507, 403, 500, 413]) {
      final e = DioException(
        requestOptions: request,
        response: Response(requestOptions: request, statusCode: code),
      );
      expect(serverStorageFull(e), code == 507);
      expect(uploadFailure(e, '其它错误'), switch (code) {
        507 => '服务器空间不足发送失败',
        413 => contains('单次上传限制'),
        _ => '其它错误',
      });
    }
    expect(uploadFailure(Exception('507'), '网络错误'), '网络错误');
  });
  test('只预检需落盘的大文件，排除直传和下载', () {
    for (final path in [
      'image',
      'audio',
      'video',
      'file',
      'group/resource',
      'group/resource/cover',
    ]) {
      expect(needsMediaCheck('/api/$path/upload', 1024 * 1024), isTrue);
      expect(needsMediaCheck('/api/$path/upload', 100), isFalse);
      expect(needsMediaCheck('/api/$path/download', 2 << 20), isFalse);
    }
    expect(needsMediaCheck('/lan/upload', 5 << 20), isFalse);
  });
  test('预检返回 507 时保留错误，旧服务器 404 可继续，文件不被消耗', () async {
    final form = FormData.fromMap({
      'file': MultipartFile.fromBytes(
        Uint8List(1024 * 1024),
        filename: 'f.bin',
      ),
    });
    final req = RequestOptions(path: '/api/file/upload', data: form);
    for (final status in [507, 404, 200]) {
      var calls = 0;
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (q, h) {
            calls++;
            expect(q.path, '/api/media/capacity');
            expect(q.data, {'bytes': form.length});
            final r = Response(requestOptions: q, statusCode: status);
            if (status == 200) return h.resolve(r);
            h.reject(DioException(requestOptions: q, response: r));
          },
        ),
      );
      try {
        await checkMediaCapacity(dio, req);
        expect(status, isNot(507));
      } catch (e) {
        expect(status, 507);
        expect(serverStorageFull(e), isTrue);
      }
      expect(calls, 1);
      expect(form.isFinalized, isFalse);
      dio.close();
    }
  });
}

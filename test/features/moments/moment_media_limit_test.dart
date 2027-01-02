import 'dart:io';
import 'package:flutter_base/features/moments/data/moment_media_uploader.dart';
import 'package:flutter_base/utils/http.dart';
import 'package:flutter_test/flutter_test.dart';

class _UploadProbe implements HttpUtil {
  int uploads = 0;
  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #uploadImageFile) {
      uploads++;
      throw StateError('upload reached');
    }
    return super.noSuchMethod(invocation);
  }
}

void main() {
  test('动态多图逐张检查，50 MB 可上传，超过 1 字节提示具体序号', () async {
    final dir = await Directory.systemTemp.createTemp('moment-limit');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/photo.jpg');
    final out = await file.open(mode: FileMode.write);
    await out.writeFrom([0xff, 0xd8, 0xff]);
    await out.truncate(50 * 1024 * 1024);
    await out.close();
    final http = _UploadProbe();
    final uploader = ServerMomentMediaUploader(httpUtil: http);
    Future<void> send() async {
      await uploader.upload(
        authorId: 'test',
        localPaths: ['https://example.invalid/old.jpg', file.path],
      );
    }

    await expectLater(
      send(),
      throwsA(
        isA<StateError>().having((e) => e.message, 'message', 'upload reached'),
      ),
    );
    expect(http.uploads, 1);
    await file.writeAsBytes([0], mode: FileMode.append);
    await expectLater(
      send(),
      throwsA(predicate((e) => e.toString().contains('第2张图片压缩后仍超过50MB'))),
    );
    expect(http.uploads, 1);
  });
}

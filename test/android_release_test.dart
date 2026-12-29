import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_base/features/updates/release.dart';

void main() {
  final sample = <String, dynamic>{
    'packageName': 'com.yxcod.bigchat',
    'versionCode': 2002,
    'versionName': '1.0.1',
    'fileSize': 12345,
    'abi': 'arm64-v8a',
    'sha256': 'a' * 64,
    'publishDate': '2026-12-23',
    'changes': ['改进更新'],
    'minSupportedVersionCode': 2001,
  };
  test('只接受正式包，下载地址由实际版本号构造', () {
    final release = parseHistory([
      {...sample, 'url': 'https://example.com/'},
    ]).single;
    expect(release.url, 'https://www.quanxinapp.com/android/2002.apk');
    expect(release.newerThan(2001), isTrue);
    expect(release.newerThan(2002), isFalse);
    expect(release.newerThan(3000), isFalse);
    expect(release.requiredFor(2000), isTrue);
  });
  test('拒绝损坏或不适用的版本信息', () {
    for (final e in {
      'packageName': 'com.yxcod.bigchat.dev',
      'sha256': 'bad',
      'abi': 'x86',
      'fileSize': 0,
      'versionCode': -1,
      'changes': [false],
      'minSupportedVersionCode': 2003,
    }.entries) {
      expect(
        () => parseHistory([
          {...sample, e.key: e.value},
        ]),
        throwsFormatException,
      );
    }
  });
  test('历史记录的版本号必须严格递减', () {
    final older = {...sample, 'versionCode': 2001};
    expect(parseHistory([sample, older]), hasLength(2));
    for (final value in [
      [],
      [older, sample],
      [sample, sample],
      [null],
    ]) {
      expect(() => parseHistory(value), throwsFormatException);
    }
  });

  test('旧客户端记录与不支持的补丁回退完整包', () {
    final patch = {
      'from': 2001,
      'to': 2002,
      'fileSize': 1234,
      'sha256': 'b' * 64,
      'baseSha256': 'a' * 64,
      'format': 'QX01',
    };
    AndroidRelease release(Object? patches) =>
        AndroidRelease.parse({...sample, 'patches': patches});
    expect(release([patch]).patchFor(2001)?['bytes'], 1234);
    expect(release([patch]).patchFor(2000), isNull);
    for (final invalid in [
      null,
      'bad',
      [],
      [null],
      for (final change in [
        {'to': 2003},
        {'fileSize': 10000},
        {'sha256': 'bad'},
        {'format': 'QX02'},
        {'baseSha256': 0},
      ])
        [
          {...patch, ...change},
        ],
    ]) {
      expect(release(invalid).patchFor(2001), isNull);
    }
  });
}

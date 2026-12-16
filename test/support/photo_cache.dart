import 'dart:convert';

import 'package:flutter_base/core/cache/app_image_cache.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';

// Exercise the real cache manager and download completion logic, isolating
// each test from platform directories, SQLite and external requests.
PhotoRequests installPhotoCache() {
  final requests = PhotoRequests();
  AppImageCache.useTestConfig(
    Config(
      'test-photos',
      repo: NonStoringObjectProvider(),
      fileSystem: MemoryCacheSystem(),
      fileService: requests,
    ),
  );
  AppImageCache.manager.store.cleanupRunMinInterval = Duration.zero;
  addTearDown(() => AppImageCache.useTestConfig(null));
  return requests;
}

class PhotoRequests extends FileService {
  final urls = <String>[];
  @override
  Future<FileServiceResponse> get(
    String url, {
    Map<String, String>? headers,
  }) async {
    urls.add(url);
    return PhotoResponse();
  }
}

class PhotoResponse implements FileServiceResponse {
  static final bytes = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
  );
  @override
  Stream<List<int>> get content => Stream.value(bytes);
  @override
  int get contentLength => bytes.length;
  @override
  int get statusCode => 200;
  @override
  DateTime get validTill => DateTime.now().add(const Duration(days: 1));
  @override
  String? get eTag => null;
  @override
  String get fileExtension => '.png';
}

// The engine decodes images outside the fake clock.
Future<void> waitForPhoto(WidgetTester tester, bool Function() ready) async {
  for (var i = 0; i < 80 && !ready(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
  expect(ready(), isTrue);
}

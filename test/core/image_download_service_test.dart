import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_base/core/cache/app_image_cache.dart';
import 'package:flutter_base/core/cache/image_download_service.dart';
import 'package:flutter_base/features/settings/presentation/about_page.dart';
import 'package:flutter_base/shared/widgets/photo_preview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../support/photo_cache.dart';

const original =
    'https://server/api/image/download?userName=viewer&key=secret&imageName=pic.jpg';
String small(int i, {int? side}) =>
    AppImageCache.thumbnailUrl('$original&version=$i', side: side);

class _Controlled extends http.BaseClient {
  final requests = <String>[];
  final streams = <StreamController<List<int>>>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final controller = StreamController<List<int>>();
    streams.add(controller);
    requests.add(request.url.toString());
    return http.StreamedResponse(
      controller.stream,
      200,
      headers: {
        'x-image-preview': 'source',
        'x-preview-queue-ms': '14',
        'x-preview-work-ms': '3',
      },
    );
  }

  Future<void> finish(int index) async {
    streams[index].add([1, 2, 3]);
    await streams[index].close();
    await Future<void>.delayed(Duration.zero);
  }
}

Future<void> read(ImageDownloadService service, String url) async {
  final file = await service.get(url);
  await file.content.drain<void>();
}

void main() {
  tearDown(() => ImageDiagnostics.active = null);

  test('原图有预留通道，列表优先于排队头像，响应体读完前保持限流', () async {
    final client = _Controlled();
    final service = ImageDownloadService(
      AppImageCache.cacheKey,
      client: client,
    );
    final stats = ImageDiagnostics.active = ImageDiagnostics();
    final urls = [
      small(1),
      small(2),
      small(3),
      small(4, side: 128),
      small(5),
      original,
    ];
    final jobs = [for (final url in urls) read(service, url)];
    await Future<void>.delayed(Duration.zero);
    expect(client.requests, [...urls.take(3), original]);
    await client.finish(3);
    expect(client.requests, hasLength(4));
    await client.finish(0);
    expect(client.requests.last, small(5));
    await client.finish(1);
    expect(client.requests.last, small(4, side: 128));
    for (final i in [2, 4, 5]) {
      await client.finish(i);
    }
    await Future.wait(jobs);
    expect(stats.thumbs.bytes, 15);
    expect(stats.originals.bytes, 3);
    expect(stats.reported, 5);
    expect(stats.fallback, 5);
    expect(stats.serverQueue, 70);
    expect(stats.serverWork, 15);
    for (final part in ['secret', 'viewer', 'pic.jpg', 'https://']) {
      expect(stats.summary(), isNot(contains(part)));
    }
  });

  test('只取消没有使用者的排队缩略图，复用同一资源时继续下载', () async {
    final client = _Controlled();
    final service = ImageDownloadService(
      AppImageCache.cacheKey,
      client: client,
    );
    final stats = ImageDiagnostics.active = ImageDiagnostics();
    final active = [for (int i = 0; i < 3; i++) read(service, small(i))];
    final url = small(4);
    final one = service.retain(AppImageCache.cacheKey(url));
    final two = service.retain(
      AppImageCache.cacheKey(url.replaceFirst('secret', 'renewed')),
    );
    final pending = expectLater(
      read(service, url),
      throwsA(isA<ImageSkipped>()),
    );
    one();
    await Future<void>.delayed(Duration.zero);
    expect(stats.skipped, 0);
    two();
    await pending;
    expect(stats.skipped, 1);
    expect(client.requests, hasLength(3));
    for (int i = 0; i < 3; i++) {
      await client.finish(i);
    }
    await Future.wait(active);
    final retry = read(service, url);
    await Future<void>.delayed(Duration.zero);
    await client.finish(3);
    await retry;
    expect(client.requests.last, url);
  });

  test('屏幕外只在空闲时加载，等待时滚入屏幕会提升优先级', () async {
    final client = _Controlled();
    final service = ImageDownloadService(
      AppImageCache.cacheKey,
      client: client,
    );
    var visible = false;
    service.retain(AppImageCache.cacheKey(small(2)), visible: () => false);
    service.retain(AppImageCache.cacheKey(small(3)), visible: () => visible);
    final jobs = [
      for (final i in [1, 2, 3]) read(service, small(i)),
    ];
    await Future<void>.delayed(Duration.zero);
    expect(client.requests, [small(1)]);
    visible = true;
    await client.finish(0);
    expect(client.requests, [small(1), small(3)]);
    await client.finish(1);
    expect(client.requests.last, small(2));
    await client.finish(2);
    await Future.wait(jobs);
  });

  test('304、失败和中断都释放通道，成功后逐步恢复并发', () async {
    final stats = ImageDiagnostics.active = ImageDiagnostics();
    final client = MockClient((req) async {
      final index = int.parse(req.url.queryParameters['version']!);
      if (index == 0) return http.Response('', 304);
      if (index == 1) return http.Response('', 503);
      if (index == 2) throw http.ClientException('offline');
      return http.Response('ok', 200);
    });
    final service = ImageDownloadService(
      AppImageCache.cacheKey,
      client: client,
    );
    expect((await service.get(small(0))).statusCode, 304);
    expect((await service.get(small(1))).statusCode, 503);
    await expectLater(
      service.get(small(2)),
      throwsA(isA<http.ClientException>()),
    );
    expect(service.limit, 3);
    expect(stats.failed, 2);
    for (var i = 3; i < 24; i++) {
      await read(service, small(i));
    }
    expect(service.limit, 6);
    expect(stats.thumbs.count, 21);
  });

  testWidgets('诊断按需开启，缓存首帧可见，关闭时清空', (tester) async {
    PackageInfo.setMockInitialValues(
      appName: '全信',
      packageName: 'test',
      version: '1.0',
      buildNumber: '1',
      buildSignature: '',
    );
    final requests = installPhotoCache();
    Future<void> show() async {
      await tester.pumpWidget(const MaterialApp(home: AboutPage()));
      await tester.pumpAndSettle();
      await tester.longPress(find.text('全信'));
      await tester.pumpAndSettle();
    }

    await show();
    await tester.tap(find.text('开始统计'));
    await tester.pumpAndSettle();
    final stats = ImageDiagnostics.active!;
    Widget photo() => MaterialApp(
      home: PhotoPreview(
        image: AppImageCache.provider('$original&version=diag'),
      ),
    );
    await tester.pumpWidget(photo());
    await waitForPhoto(tester, () => stats.frames > 0);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(photo());
    expect(stats.previews, 2);
    expect(stats.warm, 1);
    expect(requests.urls, hasLength(1));
    await show();
    await tester.tap(find.text('关闭并清空'));
    await tester.pumpAndSettle();
    expect(ImageDiagnostics.active, isNull);
  });
}

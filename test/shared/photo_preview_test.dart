import 'dart:io';
import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_base/core/cache/app_image_cache.dart';
import 'package:flutter_base/shared/widgets/photo_preview.dart';
import 'package:flutter_base/shared/widgets/user_avatar.dart';
import 'package:flutter_base/shared/widgets/fullscreen_image_viewer.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/photo_cache.dart';

const photo =
    'https://server/api/image/download?userName=a&imageName=pic.png&key=first';
const album =
    'https://server/api/group/resource/download?userName=a&resourceId=17';

Widget tiles(List<String> urls) => MaterialApp(
  home: Column(
    children: [
      for (final url in urls)
        PhotoPreview(image: AppImageCache.provider(url), width: 80, height: 80),
    ],
  ),
);

List<ImageProvider> providers(WidgetTester tester) => tester
    .widgetList<Image>(find.byType(Image))
    .map((widget) => widget.image)
    .toList();

void main() {
  testWidgets('重复头像只下载一次缩略图，刷新凭据仍命中相同图片', (tester) async {
    final requests = installPhotoCache();
    const url = '$photo&version=avatars';
    final renewed = url.replaceFirst('first', 'renewed');
    await tester.pumpWidget(
      const MaterialApp(
        home: Row(
          children: [
            UserAvatar(imageUrl: url, radius: 20),
            UserAvatar(imageUrl: url, radius: 20),
          ],
        ),
      ),
    );
    await tester.pump();
    await waitForPhoto(
      tester,
      () => imageCache
          .statusForKey(AppImageCache.thumbnailProvider(url, side: 128))
          .keepAlive,
    );
    expect(requests.urls, [AppImageCache.thumbnailUrl(url, side: 128)]);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      MaterialApp(home: UserAvatar(imageUrl: renewed, radius: 30)),
    );
    expect(tester.widget<RawImage>(find.byType(RawImage)).image, isNotNull);
    expect(requests.urls, hasLength(1));
    await tester.pump(Duration.zero);
  });

  testWidgets('本地原图按格子尺寸解码，打开大图复用已有预览，不补下载缩略图', (tester) async {
    final requests = installPhotoCache();
    const url = '$photo&version=grid';
    await AppImageCache.manager.putFile(
      url,
      PhotoResponse.bytes,
      key: AppImageCache.cacheKey(url),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: PhotoPreview(
          image: AppImageCache.provider(url),
          maxDecodeSide: 512,
        ),
      ),
    );
    await waitForPhoto(tester, () => AppImageCache.warmOriginal(url) != null);
    final display = providers(tester).single as ResizeImage;
    expect(display.width, 512);
    expect(display.height, 512);
    expect(AppImageCache.warmOriginal('$url&privacy=1'), isNull);
    showFullscreenPhoto(tester.element(find.byType(PhotoPreview)), url);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 240));
    final viewer = tester.widget<FullscreenImageViewer>(
      find.byType(FullscreenImageViewer),
    );
    expect(viewer.previewProvider, display);
    expect(viewer.imageProvider, AppImageCache.provider(url));
    expect(requests.urls, isEmpty);
    await tester.pump(Duration.zero);
  });

  test('相同资源的并发原图查找共享一次读取，隐私图片不加入', () async {
    installPhotoCache();
    final first = AppImageCache.localOriginal(photo);
    final second = AppImageCache.localOriginal(
      photo.replaceFirst('first', 'renewed'),
    );
    expect(identical(first, second), true);
    expect(
      identical(first, AppImageCache.localOriginal('$photo&privacy=1')),
      false,
    );
    await first;
    final later = AppImageCache.localOriginal(photo);
    expect(identical(first, later), false);
    await later;
  });

  test(
    'uploaded bytes seed the original only for non-private photos',
    () async {
      final requests = installPhotoCache();
      final dir = await Directory.systemTemp.createTemp('photo-test');
      addTearDown(() => dir.delete(recursive: true));
      final source = await File(
        '${dir.path}/pick.png',
      ).writeAsBytes(PhotoResponse.bytes);
      expect(
        await AppImageCache.cacheUploadedFile('$photo&privacy=1', source.path),
        isNull,
      );
      expect(await AppImageCache.localOriginal(photo), isNull);
      expect(
        await AppImageCache.cacheUploadedFile(photo, source.path),
        isNotNull,
      );
      final file = await AppImageCache.localOriginal(photo);
      expect(await file!.readAsBytes(), orderedEquals(PhotoResponse.bytes));
      expect(requests.urls, isEmpty);
    },
  );

  testWidgets('an evicted file falls back to the thumbnail on re-entry', (
    tester,
  ) async {
    final requests = installPhotoCache();
    const url = '$photo&version=evicted';
    final file = await AppImageCache.manager.putFile(
      url,
      PhotoResponse.bytes,
      key: AppImageCache.cacheKey(url),
    );
    await tester.pumpWidget(tiles([url]));
    await waitForPhoto(tester, () => providers(tester).isNotEmpty);
    expect(providers(tester).single, isA<ResizeImage>());
    await tester.pumpWidget(const SizedBox.shrink());
    await file.delete();
    await tester.pumpWidget(tiles([url]));
    await tester.pump();
    expect(providers(tester).single, AppImageCache.thumbnailProvider(url));
    expect(requests.urls, [AppImageCache.thumbnailUrl(url)]);
    await tester.pump(Duration.zero);
  });

  testWidgets(
    'a disk hit after a token refresh never requests either size, even if stale',
    (tester) async {
      final requests = installPhotoCache();
      final cached = await AppImageCache.manager.putFile(
        photo,
        PhotoResponse.bytes,
        key: AppImageCache.cacheKey(photo),
        maxAge: const Duration(days: -1),
      );
      await tester.pumpWidget(tiles([photo.replaceFirst('first', 'renewed')]));
      await waitForPhoto(tester, () => providers(tester).isNotEmpty);
      final display = providers(tester).single as ResizeImage;
      expect((display.imageProvider as FileImage).file.path, cached.path);
      expect(requests.urls, isEmpty);
      await tester.pumpWidget(tiles(['$photo&version=2']));
      await tester.pump();
      expect(requests.urls, [AppImageCache.thumbnailUrl('$photo&version=2')]);
      await tester.pump(Duration.zero);
    },
  );

  testWidgets(
    'saving a group photo upgrades every matching tile but not another resource',
    (tester) async {
      final requests = installPhotoCache();
      final other = album.replaceFirst('17', '18');
      await tester.pumpWidget(tiles([album, album, other]));
      await tester.pump();
      expect(
        requests.urls,
        unorderedEquals([
          AppImageCache.thumbnailUrl(album),
          AppImageCache.thumbnailUrl(other),
        ]),
      );
      await AppImageCache.manager.getSingleFile(
        album,
        key: AppImageCache.cacheKey(album),
      );
      await waitForPhoto(
        tester,
        () => providers(tester).whereType<ResizeImage>().length == 2,
      );
      expect(providers(tester).last, AppImageCache.thumbnailProvider(other));
      expect(requests.urls.where((url) => url == album), hasLength(1));
      expect(requests.urls, hasLength(3));
      await tester.pump(Duration.zero);
    },
  );

  testWidgets(
    'an unreadable original falls back to the thumbnail, without requesting the original',
    (tester) async {
      final requests = installPhotoCache();
      const bad = '$photo&version=corrupt';
      await AppImageCache.manager.putFile(
        bad,
        Uint8List.fromList([1, 2, 3]),
        key: AppImageCache.cacheKey(bad),
      );
      await tester.pumpWidget(tiles([bad]));
      await waitForPhoto(tester, () => providers(tester).isNotEmpty);
      expect(providers(tester).single, isA<CachedNetworkImageProvider>());
      expect(requests.urls, [AppImageCache.thumbnailUrl(bad)]);
      expect(tester.takeException(), isNull);
      await tester.pump(Duration.zero);
    },
  );

  testWidgets(
    'privacy bypasses an existing disk entry with the same photo name',
    (tester) async {
      final requests = installPhotoCache();
      await AppImageCache.manager.putFile(
        photo,
        PhotoResponse.bytes,
        key: AppImageCache.cacheKey(photo),
      );
      const private = '$photo&privacy=1';
      await tester.pumpWidget(
        MaterialApp(
          home: PhotoPreview(
            image: AppImageCache.provider(private),
            builder: (provider) => Text((provider as NetworkImage).url),
          ),
        ),
      );
      expect(find.text(AppImageCache.thumbnailUrl(private)), findsOneWidget);
      expect(await AppImageCache.localOriginal(private), isNull);
      expect(requests.urls, isEmpty);
      await tester.pump(Duration.zero);
    },
  );
}

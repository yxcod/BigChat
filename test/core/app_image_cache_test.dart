import 'package:flutter/widgets.dart';
import 'package:flutter_base/core/cache/app_image_cache.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('分级缩略图缓存互不覆盖，默认尺寸沿用旧缓存', () {
    const original =
        'https://server/api/image/download?userName=me&imageName=a.jpg&key=old';
    final keys = <String>{AppImageCache.cacheKey(original)};
    for (final side in [128, 320, 448, 960]) {
      final thumb = AppImageCache.thumbnailUrl(original, side: side);
      expect(
        Uri.parse(thumb).queryParameters['side'],
        side == 448 ? isNull : '$side',
      );
      final key = AppImageCache.cacheKey(thumb);
      expect(keys.add(key), isTrue);
      expect(AppImageCache.cacheKey(thumb.replaceFirst('old', 'new')), key);
    }
    expect(
      AppImageCache.thumbnailUrl(original, side: 4096),
      AppImageCache.thumbnailUrl(original),
    );
  });

  test('authenticated URLs for the same image share a stable cache key', () {
    const first =
        'http://server/api/image/download?key=token-a&userName=alice&imageName=head.jpg';
    const second =
        'http://server/api/image/download?key=token-b&userName=alice&imageName=head.jpg';

    expect(AppImageCache.cacheKey(first), AppImageCache.cacheKey(second));
  });

  test('a changed image file invalidates the previous cache key', () {
    const oldAvatar =
        'http://server/api/image/download?key=token&userName=alice&imageName=head-v1.jpg';
    const newAvatar =
        'http://server/api/image/download?key=token&userName=alice&imageName=head-v2.jpg';

    expect(
      AppImageCache.cacheKey(oldAvatar),
      isNot(AppImageCache.cacheKey(newAvatar)),
    );
  });

  test('a changed avatar version invalidates a reused file name', () {
    const oldAvatar =
        'http://server/api/image/download?key=token&userName=alice&imageName=head.jpg&version=100';
    const newAvatar =
        'http://server/api/image/download?key=token&userName=alice&imageName=head.jpg&version=200';

    expect(
      AppImageCache.cacheKey(oldAvatar),
      isNot(AppImageCache.cacheKey(newAvatar)),
    );
  });

  test('external images retain their full URL as the cache identity', () {
    const url = 'https://images.example.com/photo.jpg?v=2';
    expect(AppImageCache.cacheKey(url), url);
  });

  test('legacy server photo thumbnails preserve identity and authentication', () {
    const original =
        'https://server/base/api/image/download?key=a%2Bb&userName=A%20B&imageName=%E7%8C%AB%2B.jpg&version=10';
    final preview = AppImageCache.thumbnailUrl(original);
    expect(Uri.parse(preview).queryParameters, {
      ...Uri.parse(original).queryParameters,
      'thumb': '1',
    });
    expect(AppImageCache.thumbnailUrl(preview), preview);
    final key = AppImageCache.cacheKey(preview);
    expect(key, isNot(AppImageCache.cacheKey(original)));
    expect(
      key,
      AppImageCache.cacheKey(preview.replaceFirst('a%2Bb', 'renewed')),
    );
    expect(
      key,
      isNot(
        AppImageCache.cacheKey(
          preview.replaceFirst('version=10', 'version=11'),
        ),
      ),
    );
  });

  test('privacy bypasses the disk cache for both photo sizes', () {
    const original =
        'http://server/api/image/download?userName=b&imageName=old.jpg&privacy=1';
    final preview = AppImageCache.thumbnailProvider(original) as NetworkImage;
    expect(Uri.parse(preview.url).queryParameters['privacy'], '1');
    expect(Uri.parse(preview.url).queryParameters['thumb'], '1');
    expect((AppImageCache.provider(original) as NetworkImage).url, original);
  });

  test('group album preview retains resource and membership parameters', () {
    const url =
        'http://server/api/group/resource/download?resourceId=12&userName=b';
    final thumb = AppImageCache.thumbnailUrl(url);
    expect(Uri.parse(thumb).queryParameters, {
      'resourceId': '12',
      'userName': 'b',
      'thumb': '1',
    });
    expect(AppImageCache.cacheKey(thumb), isNot(AppImageCache.cacheKey(url)));
  });

  test('local files, external URLs and other APIs are unchanged', () {
    for (final path in [
      '/tmp/photo.jpg',
      'https://example.org/photo.jpg?token=keep',
      'https://server/api/video/download?userName=a&imageName=clip',
      'https://server/api/image/download?userName=a',
    ]) {
      expect(AppImageCache.thumbnailUrl(path), path);
    }
  });
}

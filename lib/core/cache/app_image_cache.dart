import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

class AppImageCache {
  const AppImageCache._();

  static CacheManager get manager => _testManager ?? _manager;
  static CacheManager? _testManager;

  @visibleForTesting
  static void useTestConfig(Config? config) {
    _testManager = config == null ? null : _ImageCacheManager(config);
  }

  static final CacheManager _manager = _ImageCacheManager(
    Config(
      'big-chat-images-v2',
      stalePeriod: const Duration(days: 30),
      maxNrOfCacheObjects: 800,
    ),
  );

  // Only files written to disk can upgrade a tile. Never retain a second
  // image index or keep decoded originals alive for the lifetime of the app.
  static final _writes = StreamController<String>.broadcast();
  static Stream<String> get writes => _writes.stream;

  static void _notifyOriginal(String url, String key) {
    if (_writes.hasListener &&
        Uri.tryParse(url)?.queryParameters['thumb'] != '1') {
      _writes.add(key);
    }
  }

  static Future<File?> localOriginal(String url) async {
    if (Uri.tryParse(url)?.queryParameters['privacy'] == '1') return null;
    try {
      final entry = await manager
          .getFileFromCache(cacheKey(url))
          .timeout(const Duration(seconds: 2));
      return entry != null && await entry.file.length() > 0 ? entry.file : null;
    } catch (_) {
      // An eviction or unavailable cache must not block the thumbnail.
      return null;
    }
  }

  /// Keep the stored URL intact for full-screen viewing, sharing and saving.
  /// Old messages and moments only have the original URL.
  static String thumbnailUrl(String imageUrl) {
    final uri = Uri.tryParse(imageUrl);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        (uri.queryParameters['userName'] ?? '').isEmpty) {
      return imageUrl;
    }
    final photo =
        uri.path.endsWith('/api/image/download') &&
        (uri.queryParameters['imageName'] ?? '').isNotEmpty;
    final groupResource =
        uri.path.endsWith('/api/group/resource/download') &&
        (uri.queryParameters['resourceId'] ?? '').isNotEmpty;
    if (!photo && !groupResource) return imageUrl;
    return uri
        .replace(queryParameters: {...uri.queryParametersAll, 'thumb': '1'})
        .toString();
  }

  static ImageProvider<Object> thumbnailProvider(String imageUrl) =>
      provider(thumbnailUrl(imageUrl));

  /// Uses the server-side image identity instead of the authenticated URL.
  /// A renewed token therefore keeps hitting disk cache, while a changed
  /// imageName automatically creates a new cache entry.
  static String cacheKey(String imageUrl) {
    final uri = Uri.tryParse(imageUrl);
    if (uri == null) return imageUrl;

    final ownerId = uri.queryParameters['userName'];
    final imageName = uri.queryParameters['imageName'];
    if (ownerId == null ||
        ownerId.isEmpty ||
        imageName == null ||
        imageName.isEmpty) {
      return imageUrl;
    }
    final version = uri.queryParameters['version']?.trim() ?? '';
    final kind = uri.queryParameters['thumb'] == '1'
        ? 'server-thumb-v1'
        : 'server-image';
    return '$kind:${Uri.encodeComponent(ownerId)}:'
        '${Uri.encodeComponent(imageName)}'
        '${version.isEmpty ? '' : ':${Uri.encodeComponent(version)}'}';
  }

  static ImageProvider<Object> provider(String imageUrl) {
    if (Uri.tryParse(imageUrl)?.queryParameters['privacy'] == '1') {
      return NetworkImage(imageUrl);
    }
    return CachedNetworkImageProvider(
      imageUrl,
      cacheKey: cacheKey(imageUrl),
      cacheManager: manager,
    );
  }

  /// Seeds the same disk cache used by network images with an uploaded local
  /// file. The uploader can therefore keep rendering the original bytes even
  /// after the UI has switched to the server resource id.
  static Future<String?> cacheUploadedFile(
    String imageUrl,
    String localPath,
  ) async {
    try {
      if (Uri.tryParse(imageUrl)?.queryParameters['privacy'] == '1') {
        return null;
      }
      final source = File(localPath);
      if (!await source.exists() || await source.length() <= 0) return null;
      final extension = localPath.split('.').last.toLowerCase();
      final cached = await manager.putFileStream(
        imageUrl,
        source.openRead(),
        key: cacheKey(imageUrl),
        fileExtension: extension.length <= 5 ? extension : 'jpg',
      );
      _notifyOriginal(imageUrl, cacheKey(imageUrl));
      return cached.path;
    } catch (_) {
      return null;
    }
  }

  static Future<void> clear() => manager.emptyCache();
}

// CachedNetworkImage uses getFileStream, while saving uses downloadFile via
// getSingleFile. Notify only after a complete download, even if the viewer
// has already been dismissed. A cache hit or progress event is not a write.
class _ImageCacheManager extends CacheManager {
  _ImageCacheManager(super.config);

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) {
    return super
        .getFileStream(
          url,
          key: key,
          headers: headers,
          withProgress: withProgress,
        )
        .map((response) {
          if (response is FileInfo && response.source == FileSource.Online) {
            AppImageCache._notifyOriginal(url, key ?? url);
          }
          return response;
        });
  }

  @override
  Future<FileInfo> downloadFile(
    String url, {
    String? key,
    Map<String, String>? authHeaders,
    bool force = false,
  }) async {
    final result = await super.downloadFile(
      url,
      key: key,
      authHeaders: authHeaders,
      force: force,
    );
    AppImageCache._notifyOriginal(url, key ?? url);
    return result;
  }
}

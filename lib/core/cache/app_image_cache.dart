import 'dart:async';
import 'dart:io';

import 'package:flutter_base/core/config/app_config.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import 'image_download_service.dart';

class AppImageCache {
  const AppImageCache._();

  static CacheManager get manager => _testManager ?? _manager;
  static CacheManager? _testManager;

  @visibleForTesting
  static void useTestConfig(Config? config) {
    _resetHints();
    _testManager = config == null ? null : _ImageCacheManager(config);
  }

  static final downloads = ImageDownloadService(cacheKey);

  static final CacheManager _manager = _ImageCacheManager(
    Config(
      'big-chat-images-v2',
      stalePeriod: const Duration(days: 30),
      maxNrOfCacheObjects: 800,
      fileService: downloads,
    ),
  );

  // Keep only a bounded set of keys, never streams or decoded pixels. Flutter
  // remains responsible for evicting decoded frames under memory pressure.
  static final _previews = <String, ({ResizeImage image, Object key})>{};
  static final _lookups = <String, Future<File?>>{};
  static final _writes = StreamController<String>.broadcast();
  static Stream<String> get writes => _writes.stream;

  static void _resetHints() {
    _previews.clear();
    _lookups.clear();
  }

  static void rememberPreview(String url, ResizeImage image, Object imageKey) {
    if (Uri.tryParse(url)?.queryParameters['privacy'] == '1') return;
    final key = cacheKey(url);
    _previews.remove(key);
    _previews[key] = (image: image, key: imageKey);
    if (_previews.length > 128) _previews.remove(_previews.keys.first);
  }

  static ResizeImage? warmOriginal(String url) {
    if (Uri.tryParse(url)?.queryParameters['privacy'] == '1') return null;
    final key = cacheKey(url);
    final entry = _previews[key];
    if (entry == null) return null;
    if (imageCache.statusForKey(entry.key).keepAlive) return entry.image;
    _previews.remove(key);
    return null;
  }

  static void _notifyOriginal(String url, String key) {
    final params = Uri.tryParse(url)?.queryParameters;
    if (params?['thumb'] == '1' || params?['privacy'] == '1') return;
    _lookups.remove(key);
    _previews.remove(key);
    if (_writes.hasListener) _writes.add(key);
  }

  static Future<File?> localOriginal(String url) {
    if (Uri.tryParse(url)?.queryParameters['privacy'] == '1') {
      return Future.value();
    }
    final key = cacheKey(url);
    return _lookups.putIfAbsent(key, () {
      late final Future<File?> pending;
      pending = _readOriginal(key).whenComplete(() {
        if (identical(_lookups[key], pending)) _lookups.remove(key);
      });
      return pending;
    });
  }

  static Future<File?> _readOriginal(String key) async {
    final stats = ImageDiagnostics.active;
    final watch = stats == null ? null : (Stopwatch()..start());
    try {
      final entry = await manager
          .getFileFromCache(key)
          .timeout(const Duration(seconds: 2));
      if (entry != null && await entry.file.length() > 0) return entry.file;
      _previews.remove(key);
      return null;
    } catch (_) {
      // An eviction or unavailable cache must not block the thumbnail.
      return null;
    } finally {
      if (stats != null && watch != null) {
        stats.lookups++;
        stats.lookupMs += watch.elapsedMilliseconds;
      }
    }
  }

  /// Keep the stored URL intact for full-screen viewing, sharing and saving.
  /// Old messages and moments only have the original URL.
  static String thumbnailUrl(String imageUrl, {int? side}) {
    imageUrl = AppConfig.resourceUrl(imageUrl);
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
        .replace(
          queryParameters: {
            ...uri.queryParametersAll,
            'thumb': '1',
            if (side == 128 || side == 320 || side == 960) 'side': '$side',
          },
        )
        .toString();
  }

  static ImageProvider<Object> thumbnailProvider(
    String imageUrl, {
    int? side,
  }) => provider(thumbnailUrl(imageUrl, side: side));

  /// Uses the server-side image identity instead of the authenticated URL.
  /// A renewed token therefore keeps hitting disk cache, while a changed
  /// imageName automatically creates a new cache entry.
  static String cacheKey(String imageUrl) {
    final normalized = AppConfig.resourceUrl(imageUrl);
    final uri = Uri.tryParse(normalized);
    final account = AppConfig.sessionAccount?.call();
    final key = _cacheKey(normalized);
    return uri != null &&
            AppConfig.isServer(uri) &&
            account != null &&
            account.isNotEmpty
        ? 'viewer:${Uri.encodeComponent(account)}:$key'
        : key;
  }

  static String _cacheKey(String imageUrl) {
    final uri = Uri.tryParse(imageUrl);
    if (uri == null) return imageUrl;

    final ownerId = uri.queryParameters['userName'];
    final imageName = uri.queryParameters['imageName'];
    if (ownerId == null ||
        ownerId.isEmpty ||
        imageName == null ||
        imageName.isEmpty) {
      return AppConfig.diskIdentity(imageUrl);
    }
    final version = uri.queryParameters['version']?.trim() ?? '';
    final side = uri.queryParameters['side'];
    final sized = const {'128', '320', '960'}.contains(side);
    final kind = uri.queryParameters['thumb'] == '1'
        ? sized
              ? 'server-thumb-v2-$side'
              : 'server-thumb-v1'
        : 'server-image';
    return '$kind:${Uri.encodeComponent(ownerId)}:'
        '${Uri.encodeComponent(imageName)}'
        '${version.isEmpty ? '' : ':${Uri.encodeComponent(version)}'}';
  }

  static ImageProvider<Object> provider(String imageUrl) {
    imageUrl = AppConfig.resourceUrl(imageUrl);
    if (Uri.tryParse(imageUrl)?.queryParameters['privacy'] == '1') {
      return NetworkImage(AppConfig.requestUrl(imageUrl), headers: AppConfig.mediaHeaders(imageUrl));
    }
    return _AppImageProvider(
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

  static Future<void> clear() {
    _resetHints();
    return manager.emptyCache();
  }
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
          if (response is FileInfo && response.source == FileSource.Cache) {
            ImageDiagnostics.active?.diskHits++;
          }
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

class _AppImageProvider extends CachedNetworkImageProvider {
  const _AppImageProvider(super.url, {super.cacheKey, super.cacheManager});

  @override
  ImageStreamCompleter loadImage(
    CachedNetworkImageProvider key,
    ImageDecoderCallback decode,
  ) {
    final stats = ImageDiagnostics.active;
    final watch = stats == null ? null : Stopwatch();
    final stream = super.loadImage(
      key,
      watch == null
          ? decode
          : (buffer, {getTargetSize}) {
              watch.start();
              return decode(buffer, getTargetSize: getTargetSize);
            },
    );
    // Offscreen tiles can be gone by the time the cancelled stream completes.
    stream.addEphemeralErrorListener((error, stack) {
      if (error is! ImageSkipped) {
        Error.throwWithStackTrace(error, stack ?? StackTrace.current);
      }
    });
    if (stats == null || watch == null) return stream;
    late final ImageStreamListener listener;
    listener = ImageStreamListener((info, _) {
      info.dispose();
      if (watch.isRunning) stats.frame(watch);
      stream.removeListener(listener);
    }, onError: (_, _) => stream.removeListener(listener));
    stream.addListener(listener);
    return stream;
  }
}

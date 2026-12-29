import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:flutter_base/core/config/app_config.dart';
import 'package:flutter_base/core/media/video_segments.dart';
import 'package:flutter_base/utils/gloabl.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_thumbnail/video_thumbnail.dart';

class VideoThumbnailCache {
  VideoThumbnailCache._();

  static final Map<String, Future<String?>> _pending = {};
  static final Map<String, String> _memoryPaths = {};
  static final Queue<Completer<void>> _remoteWaiters = Queue<Completer<void>>();
  static int _activeRemoteJobs = 0;
  static const int _maxRemoteJobs = 2;
  static const MethodChannel _nativeChannel = MethodChannel(
    'com.yxcod.bigchat/video_cover',
  );

  /// Synchronous in-memory lookup so scrolling grids/lists never flicker back
  /// to a placeholder once a video cover has been resolved in this session.
  static String? peek(String source) {
    final normalized = AppConfig.resourceUrl(source.trim());
    if (normalized.isEmpty) return null;
    final cached = _memoryPaths[normalized];
    if (cached != null && File(cached).existsSync()) return cached;
    return null;
  }

  static Future<String?> resolve(String source, {Directory? rootDirectory}) {
    final normalized = AppConfig.resourceUrl(source.trim());
    if (normalized.isEmpty) return Future<String?>.value();
    return _pending.putIfAbsent(
      normalized,
      () => _generate(normalized, rootDirectory: rootDirectory).whenComplete(() {
        // Do not return the removed Future. Returning it makes whenComplete
        // wait on itself and leaves every successful cover resolution pending.
        _pending.remove(normalized);
      }),
    );
  }

  /// Extracts Frame 0 from a local video file and caches it directly under
  /// [targetUrl]'s cache identity, so newly uploaded Drive videos display
  /// their first-frame cover immediately without re-downloading any bytes.
  static Future<String?> seedFromLocalVideo({
    required String localPath,
    required String targetUrl,
    Directory? rootDirectory,
  }) async {
    final normalizedTarget = AppConfig.resourceUrl(targetUrl.trim());
    if (localPath.trim().isEmpty || normalizedTarget.isEmpty) return null;
    try {
      final root = rootDirectory ?? await getApplicationSupportDirectory();
      final directory = Directory('${root.path}/video_thumbnails_v2');
      await directory.create(recursive: true);
      final destination = _destinationFor(directory, normalizedTarget);
      if (await _isUsableFile(destination.path)) {
        _memoryPaths[normalizedTarget] = destination.path;
        return destination.path;
      }
      final localCover = await resolve(localPath, rootDirectory: root);
      if (localCover == null || !await _isUsableFile(localCover)) return null;
      if (File(localCover).absolute.path != destination.absolute.path) {
        await File(localCover).copy(destination.path);
      }
      if (await _isUsableFile(destination.path)) {
        _memoryPaths[normalizedTarget] = destination.path;
        return destination.path;
      }
    } catch (_) {}
    return null;
  }

  static File _destinationFor(Directory directory, String normalizedSource) =>
      File(
        '${directory.path}/${_stableHash(AppConfig.diskIdentity(normalizedSource))}.jpg',
      );

  static Future<T> _withRemoteSlot<T>(Future<T> Function() action) async {
    if (_activeRemoteJobs >= _maxRemoteJobs) {
      final waiter = Completer<void>();
      _remoteWaiters.add(waiter);
      await waiter.future;
    }
    _activeRemoteJobs++;
    try {
      return await action();
    } finally {
      _activeRemoteJobs--;
      if (_remoteWaiters.isNotEmpty) {
        _remoteWaiters.removeFirst().complete();
      }
    }
  }

  static bool _isRemoteUrl(String source) =>
      source.startsWith('http://') || source.startsWith('https://');

  static Future<String?> _generate(
    String source, {
    Directory? rootDirectory,
  }) async {
    try {
      final root = rootDirectory ?? await getApplicationSupportDirectory();
      // v2 uses the real first frame. Keep it separate from the previous
      // 200ms cache so existing installs refresh their covers once.
      final directory = Directory('${root.path}/video_thumbnails_v2');
      await directory.create(recursive: true);
      final destination = _destinationFor(directory, source);
      if (await destination.exists() && await destination.length() > 0) {
        _memoryPaths[source] = destination.path;
        return destination.path;
      }
      if (await destination.exists()) await destination.delete();

      if (!_isRemoteUrl(source)) {
        final path = await _extractFromSource(
          source: source,
          headers: const {},
          directory: directory,
          destination: destination,
          nativeTimeoutMs: 2500,
        );
        if (path != null) _memoryPaths[source] = path;
        return path;
      }

      return await _withRemoteSlot(() async {
        // Re-check disk in case another call or upload seed populated it while queued.
        if (await destination.exists() && await destination.length() > 0) {
          _memoryPaths[source] = destination.path;
          return destination.path;
        }
        final headers = AppConfig.mediaHeaders(source);
        final uri = Uri.tryParse(source);
        final owner = GlobalUtil().userName?.trim() ?? '';

        // Authenticated / extension-less endpoints like `/api/drive/download?id=...`
        // cannot be probed reliably by iOS AVURLAsset directly. Route through our
        // local range-caching `.mp4` proxy (fetching only the header/first-frame
        // block, which also accelerates subsequent playback!).
        VideoSegments? proxy;
        if (uri != null &&
            AppConfig.isServer(uri) &&
            owner.isNotEmpty &&
            headers.isNotEmpty) {
          try {
            proxy = await VideoSegments.start(
              source: uri,
              account: owner,
              active: () => GlobalUtil().userName?.trim() ?? '',
              headers: headers,
              persistent: true,
            ).timeout(const Duration(seconds: 10));
          } catch (_) {
            proxy = null;
          }
        }

        try {
          if (proxy != null) {
            final proxied = await _extractFromSource(
              source: proxy.uri.toString(),
              headers: const {},
              directory: directory,
              destination: destination,
              nativeTimeoutMs: 8000,
            );
            if (proxied != null) {
              _memoryPaths[source] = proxied;
              return proxied;
            }
          }

          final direct = await _extractFromSource(
            source: AppConfig.requestUrl(source),
            headers: headers,
            directory: directory,
            destination: destination,
            nativeTimeoutMs: 6000,
          );
          if (direct != null) _memoryPaths[source] = direct;
          return direct;
        } finally {
          proxy?.close();
        }
      });
    } catch (_) {
      return null;
    }
  }

  static Future<String?> _extractFromSource({
    required String source,
    required Map<String, String> headers,
    required Directory directory,
    required File destination,
    required int nativeTimeoutMs,
  }) async {
    // AVAssetImageGenerator is considerably more reliable for iPhone HEVC
    // and HDR clips. Use it first on iOS and cap every native/plugin attempt
    // so a problematic asset can never leave the UI spinning.
    if (Platform.isIOS) {
      final native = await _generateNative(
        source,
        destination,
        headers: headers,
        timeoutMs: nativeTimeoutMs,
      );
      if (native != null) return native;
    }

    String? generated;
    for (final timeMs in const [0, 250]) {
      try {
        generated = await VideoThumbnail.thumbnailFile(
          video: source,
          headers: headers,
          thumbnailPath: directory.path,
          imageFormat: ImageFormat.JPEG,
          maxWidth: 720,
          timeMs: timeMs,
          quality: 82,
        ).timeout(const Duration(seconds: 12));
        if (generated != null && await _isUsableFile(generated)) break;
      } catch (_) {
        generated = null;
      }
    }
    if (generated == null || !await _isUsableFile(generated)) {
      return Platform.isIOS
          ? null
          : _generateNative(
              source,
              destination,
              headers: headers,
              timeoutMs: nativeTimeoutMs,
            );
    }
    final generatedFile = File(generated);
    if (generatedFile.absolute.path != destination.absolute.path) {
      if (await destination.exists()) await destination.delete();
      try {
        await generatedFile.rename(destination.path);
      } on FileSystemException {
        await generatedFile.copy(destination.path);
      }
    }
    return destination.path;
  }

  static Future<String?> _generateNative(
    String source,
    File destination, {
    Map<String, String> headers = const {},
    int timeoutMs = 2500,
  }) async {
    try {
      // AVFoundation writes to a path chosen by Dart. Some iOS/Flutter engine
      // combinations deliver the method-channel reply late even though the
      // JPEG is already complete, so file readiness is authoritative here.
      final nativeResult = _nativeChannel
          .invokeMethod<String>('generate', {
            'sourcePath': source,
            'outputPath': destination.path,
            if (headers.isNotEmpty) 'headers': headers,
          })
          .then<String?>((path) => path, onError: (_, _) => null);
      final attempts = (timeoutMs / 50).ceil().clamp(1, 200);
      for (var attempt = 0; attempt < attempts; attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        final exists = await destination.exists();
        final length = exists ? await destination.length() : 0;
        if (length > 0) return destination.path;
      }
      final nativePath = await nativeResult.timeout(
        const Duration(milliseconds: 400),
        onTimeout: () => null,
      );
      return nativePath != null && await _isUsableFile(nativePath)
          ? nativePath
          : null;
    } catch (_) {
      return null;
    }
  }

  static Future<bool> _isUsableFile(String path) async {
    final file = File(path);
    return await file.exists() && await file.length() > 0;
  }

  static String _stableHash(String value) {
    var hash = 0xcbf29ce484222325;
    for (final byte in value.codeUnits) {
      hash ^= byte;
      hash = (hash * 0x100000001b3) & 0x7fffffffffffffff;
    }
    return hash.toRadixString(16).padLeft(16, '0');
  }
}

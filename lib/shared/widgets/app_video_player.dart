import 'dart:async';
import 'package:video_thumbnail/video_thumbnail.dart';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import '../../core/media/video_segments.dart';
import '../../features/privacy/application/privacy_settings_service.dart';
import '../../utils/storageUtil.dart';
import 'dart:io';

import 'package:flutter_base/core/config/app_config.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import 'app_modal.dart';
import '../../core/cache/app_image_cache.dart';
import '../../core/media/video_media.dart';
import '../../core/network/large_transfer.dart';
import '../../core/media/chat_media_saver.dart';
import '../../core/media/video_thumbnail_cache.dart';
import '../../features/chat/application/chat_attachment_upload.dart';
import '../../utils/http.dart';
import 'media_progress_ring.dart';

class AppVideoPreview extends StatefulWidget {
  const AppVideoPreview({
    super.key,
    required this.source,
    this.isLocal = false,
    this.width = 210,
    this.height = 150,
    this.uploadProgress,
    this.uploadSpeedBytesPerSecond,
    this.uploadFailed = false,
    this.autoCacheRemote = false,
    this.fileName,
    this.coverSource,
    this.coverIsLocal = false,
    this.allowSave = true,
    this.cacheBeforePlay = false,
    this.onLongPress,
  });

  final String source;
  final bool isLocal;
  final double width;
  final double height;
  final double? uploadProgress;
  final double? uploadSpeedBytesPerSecond;
  final bool uploadFailed;
  final bool autoCacheRemote;
  final String? fileName;
  final String? coverSource;
  final bool coverIsLocal;
  final bool allowSave;
  final bool cacheBeforePlay;
  final VoidCallback? onLongPress;

  @override
  State<AppVideoPreview> createState() => _AppVideoPreviewState();
}

class _AppVideoPreviewState extends State<AppVideoPreview> {
  VideoPlayerController? _controller;
  Object? _previewError;
  int _loadGeneration = 0;
  String? _playbackSource;
  bool _playbackIsLocal = false;
  CancelToken? _previewDownloadCancelToken;
  bool _isDownloading = false;
  double? _downloadProgress;
  String? _thumbnailPath;
  bool _coverFailed = false;

  bool get _isUploading =>
      widget.uploadProgress != null && widget.uploadProgress! < 1;
  bool get _isTransferring => _isUploading || _isDownloading;

  @override
  void initState() {
    super.initState();
    _initializePreview();
  }

  @override
  void didUpdateWidget(covariant AppVideoPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source ||
        oldWidget.isLocal != widget.isLocal ||
        oldWidget.autoCacheRemote != widget.autoCacheRemote ||
        oldWidget.cacheBeforePlay != widget.cacheBeforePlay ||
        oldWidget.fileName != widget.fileName ||
        oldWidget.coverSource != widget.coverSource ||
        oldWidget.coverIsLocal != widget.coverIsLocal) {
      _coverFailed = false;
      _initializePreview();
    }
  }

  Future<void> _initializePreview() async {
    final generation = ++_loadGeneration;
    _previewDownloadCancelToken?.cancel('视频预览已更新');
    _previewDownloadCancelToken = null;
    final previous = _controller;
    _controller = null;
    _previewError = null;
    _playbackSource = null;
    _playbackIsLocal = false;
    _isDownloading = false;
    _downloadProgress = null;
    _thumbnailPath = null;
    if (mounted) setState(() {});
    await previous?.dispose();
    if (!mounted || generation != _loadGeneration) return;

    if (widget.source.trim().isEmpty ||
        (widget.isLocal && !File(widget.source).existsSync())) {
      if (mounted && generation == _loadGeneration) {
        setState(() => _previewError = StateError('视频文件不存在'));
      }
      return;
    }

    var resolvedSource = widget.source;
    var resolvedIsLocal = widget.isLocal;
    if (!resolvedIsLocal) {
      final cachedPath = await cachedVideoPath(
        widget.source,
        suggestedFileName: widget.fileName,
      );
      if (!mounted || generation != _loadGeneration) return;
      if (cachedPath != null) {
        resolvedSource = cachedPath;
        resolvedIsLocal = true;
      }
    }

    final coverSource = widget.coverSource?.trim() ?? '';
    final hasUsableCover =
        !_coverFailed &&
        coverSource.isNotEmpty &&
        (!widget.coverIsLocal || File(coverSource).existsSync());
    // Do not fetch a large chat video to generate a missing cover while
    // scrolling. The player owns the download once the user taps.
    if (hasUsableCover || (widget.cacheBeforePlay && !resolvedIsLocal)) {
      setState(() {
        _playbackSource = resolvedSource;
        _playbackIsLocal = resolvedIsLocal;
      });
      return;
    }

    final thumbnailPath = await VideoThumbnailCache.resolve(resolvedSource);
    if (!mounted || generation != _loadGeneration) return;
    if (thumbnailPath != null) {
      setState(() {
        _thumbnailPath = thumbnailPath;
        _playbackSource = resolvedSource;
        _playbackIsLocal = resolvedIsLocal;
        _previewError = null;
      });
      return;
    }

    if (!resolvedIsLocal && widget.autoCacheRemote) {
      try {
        resolvedSource = await _downloadPreviewToCache(
          widget.source,
          generation,
        );
        resolvedIsLocal = true;
      } on PreferStreaming {
        if (!mounted || generation != _loadGeneration) return;
        setState(() {
          _playbackSource = resolvedSource;
          _playbackIsLocal = false;
          _isDownloading = false;
          _downloadProgress = null;
        });
        return;
      } catch (error) {
        // Keep the network-preview fallback available when automatic
        // receiving fails; tapping the bubble can still open the player.
        debugPrint('Automatic video receive failed: $error');
      }
      if (!mounted || generation != _loadGeneration) return;
      if (resolvedIsLocal) {
        final downloadedThumbnail = await VideoThumbnailCache.resolve(
          resolvedSource,
        );
        if (!mounted || generation != _loadGeneration) return;
        if (downloadedThumbnail != null) {
          setState(() {
            _thumbnailPath = downloadedThumbnail;
            _playbackSource = resolvedSource;
            _playbackIsLocal = true;
            _previewError = null;
            _isDownloading = false;
            _downloadProgress = null;
          });
          return;
        }
      }
    }

    _playbackSource = resolvedSource;
    _playbackIsLocal = resolvedIsLocal;
    VideoPlayerController createController() => resolvedIsLocal
        ? VideoPlayerController.file(File(resolvedSource))
        : VideoPlayerController.networkUrl(
            Uri.parse(AppConfig.requestUrl(resolvedSource)),
            httpHeaders: AppConfig.mediaHeaders(resolvedSource),
          );

    try {
      try {
        await _initializeController(createController(), generation);
      } catch (_) {
        // A freshly uploaded remote file can briefly be unavailable to the
        // receiver. Retry once instead of permanently showing a broken cover.
        if (resolvedIsLocal || !mounted || generation != _loadGeneration) {
          rethrow;
        }
        await Future<void>.delayed(const Duration(milliseconds: 350));
        if (!mounted || generation != _loadGeneration) return;
        await _initializeController(createController(), generation);
      }
    } catch (error) {
      if (mounted && generation == _loadGeneration) {
        setState(() {
          _previewError = error;
          _isDownloading = false;
          _downloadProgress = null;
        });
      }
    }
  }

  Future<String> _downloadPreviewToCache(String source, int generation) async {
    final cachePath = await videoCachePath(
      source,
      suggestedFileName: widget.fileName,
    );
    final temporary = File('$cachePath.preview.part');
    if (await temporary.exists()) await temporary.delete();
    final cancelToken = CancelToken();
    _previewDownloadCancelToken = cancelToken;
    if (mounted && generation == _loadGeneration) {
      setState(() {
        _isDownloading = true;
        _downloadProgress = 0;
      });
    }

    try {
      await HttpUtil().downloadFile(
        source,
        temporary.path,
        streamAbove: 32 * 1024 * 1024,
        cancelToken: cancelToken,
        onReceiveProgress: (received, total) {
          if (!mounted || generation != _loadGeneration || total <= 0) return;
          final progress = (received / total).clamp(0.0, 1.0);
          final previousProgress = _downloadProgress ?? 0;
          if (progress < 1 && progress - previousProgress < 0.01) return;
          setState(() => _downloadProgress = progress);
        },
      );
      if (!await temporary.exists() || await temporary.length() <= 0) {
        throw StateError('接收的视频文件为空');
      }
      final cached = File(cachePath);
      if (await cached.exists()) await cached.delete();
      await temporary.rename(cachePath);
      return cachePath;
    } finally {
      if (_previewDownloadCancelToken == cancelToken) {
        _previewDownloadCancelToken = null;
      }
      if (await temporary.exists()) await temporary.delete();
    }
  }

  Future<void> _initializeController(
    VideoPlayerController controller,
    int generation,
  ) async {
    _controller = controller;
    try {
      await controller.initialize();
    } catch (_) {
      if (_controller == controller) _controller = null;
      await controller.dispose();
      rethrow;
    }

    if (!mounted || generation != _loadGeneration) {
      if (_controller == controller) _controller = null;
      await controller.dispose();
      return;
    }

    // Initialization already exposes the first decoded frame. Seeking and
    // pausing are only best-effort: some remote codecs reject a tiny seek even
    // though normal playback works, which must not turn into a cover error.
    try {
      await controller.seekTo(Duration.zero);
    } catch (error) {
      debugPrint('Video preview initial seek was skipped: $error');
    }
    try {
      await controller.pause();
    } catch (error) {
      debugPrint('Video preview initial pause was skipped: $error');
    }

    if (mounted && generation == _loadGeneration) {
      setState(() {
        _previewError = null;
        _isDownloading = false;
        _downloadProgress = null;
      });
    }
  }

  @override
  void dispose() {
    _loadGeneration++;
    _previewDownloadCancelToken?.cancel('视频预览已关闭');
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _openPlayer() async {
    if (_isTransferring || widget.uploadFailed) return;
    // Retain the URL for chat videos so a cache cleared since preview can
    // be restored, and an unreadable local copy can be replaced.
    final useOriginal = widget.cacheBeforePlay || _playbackSource == null;
    final source = useOriginal ? widget.source : _playbackSource!;
    final isLocal = useOriginal ? widget.isLocal : _playbackIsLocal;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AppVideoPlayerPage(
          source: source,
          isLocal: isLocal,
          fileName: widget.fileName,
          allowSave: widget.allowSave,
          cacheBeforePlay: widget.cacheBeforePlay && widget.allowSave,
        ),
      ),
    );
    // The player may have downloaded the remote video into the shared cache.
    // Refresh the bubble after returning so it can immediately use that file.
    if (mounted) await _initializePreview();
  }

  Widget _cover() {
    final coverSource = widget.coverSource?.trim() ?? '';
    if (!_coverFailed &&
        coverSource.isNotEmpty &&
        (!widget.coverIsLocal || File(coverSource).existsSync())) {
      return widget.coverIsLocal
          ? Image.file(
              File(coverSource),
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => _coverErrorFallback(),
            )
          : Image(
              image: AppImageCache.provider(coverSource),
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => _coverErrorFallback(),
            );
    }
    final thumbnailPath = _thumbnailPath;
    if (thumbnailPath != null) {
      return Image.file(
        File(thumbnailPath),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _fallbackCover(),
      );
    }
    final controller = _controller;
    if (controller != null && controller.value.isInitialized) {
      final size = controller.value.size;
      return ClipRect(
        child: FittedBox(
          fit: BoxFit.cover,
          child: SizedBox(
            width: size.width > 0 ? size.width : widget.width,
            height: size.height > 0 ? size.height : widget.height,
            child: VideoPlayer(controller),
          ),
        ),
      );
    }
    return _fallbackCover();
  }

  Widget _coverErrorFallback() {
    if (!_coverFailed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _coverFailed) return;
        setState(() => _coverFailed = true);
        _initializePreview();
      });
    }
    return _fallbackCover();
  }

  Widget _fallbackCover() => Container(
    color: const Color(0xFF202124),
    alignment: Alignment.center,
    child: Icon(
      _previewError == null ? Icons.movie_outlined : Icons.video_file_outlined,
      size: 54,
      color: Colors.white38,
    ),
  );

  Widget _centerOverlay() {
    if (widget.uploadFailed) {
      return const CircleAvatar(
        radius: 27,
        backgroundColor: Color(0xB3000000),
        child: Icon(Icons.error_outline, size: 32, color: Colors.white),
      );
    }
    final uploadProgress = widget.uploadProgress;
    final progress =
        (uploadProgress != null && uploadProgress < 1
            ? uploadProgress
            : null) ??
        (_isDownloading ? (_downloadProgress ?? 0) : null);
    if (progress != null) {
      return MediaProgressRing(progress: progress);
    }
    return const CircleAvatar(
      radius: 25,
      backgroundColor: Color(0xAA000000),
      child: Icon(Icons.play_arrow_rounded, size: 38, color: Colors.white),
    );
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: _openPlayer,
      onLongPress: widget.onLongPress,
      borderRadius: BorderRadius.circular(10),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: widget.width,
          height: widget.height,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Display the generic cover immediately, then replace it with
              // the generated first frame without leaving a blank area.
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                layoutBuilder: (currentChild, previousChildren) => Stack(
                  fit: StackFit.expand,
                  children: [
                    ...previousChildren,
                    if (currentChild != null) currentChild,
                  ],
                ),
                child: KeyedSubtree(
                  key: ValueKey<String>(
                    _thumbnailPath ??
                        widget.coverSource ??
                        ((_controller?.value.isInitialized ?? false)
                            ? 'decoded-first-frame'
                            : 'temporary-cover'),
                  ),
                  child: _cover(),
                ),
              ),
              if (_previewError == null || _isTransferring)
                Center(child: _centerOverlay()),
              if (_previewError != null && !_isTransferring)
                const Positioned(
                  left: 8,
                  right: 8,
                  bottom: 8,
                  child: Text(
                    '封面加载失败，点击可重试播放',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white70, fontSize: 11),
                  ),
                ),
              if (_isUploading &&
                  !widget.uploadFailed &&
                  widget.width >= 90 &&
                  widget.uploadSpeedBytesPerSecond != null &&
                  widget.uploadSpeedBytesPerSecond! > 0)
                Positioned(
                  right: 6,
                  bottom: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xA6000000),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '↑ ${formatTransferSpeed(widget.uploadSpeedBytesPerSecond!)}',
                      key: const ValueKey('video_upload_speed'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              if (widget.uploadFailed)
                const Positioned(
                  left: 8,
                  right: 8,
                  bottom: 8,
                  child: Text(
                    '发送失败',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white, fontSize: 11),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class AppVideoPlayerPage extends StatefulWidget {
  const AppVideoPlayerPage({
    super.key,
    required this.source,
    this.isLocal = false,
    this.drive = false,
    this.shared = false,
    this.resumeId,
    this.fileName,
    this.allowSave = true,
    this.cacheBeforePlay = false,
  });
  final String source;
  final bool isLocal, drive, shared;
  final String? resumeId;
  final String? fileName;
  final bool allowSave;
  final bool cacheBeforePlay;

  @override
  State<AppVideoPlayerPage> createState() => _AppVideoPlayerPageState();
}

class _AppVideoPlayerPageState extends State<AppVideoPlayerPage> {
  VideoPlayerController? _controller;
  final CancelToken _cacheDownloadCancelToken = CancelToken();
  VideoSegments? _segments;
  final _owner = AppConfig.sessionAccount?.call() ?? '';
  bool _wide = false;
  double _speed = 1;
  String? get _resumeKey =>
      widget.shared || (!widget.allowSave && !widget.drive) || _owner.isEmpty
      ? null
      : 'play.${sha256.convert(utf8.encode(jsonEncode([_owner, widget.resumeId ?? widget.source])))}';
  void _remember() {
    final v = _controller?.value, k = _resumeKey;
    if (v == null || !v.isInitialized || k == null) return;
    StorageUtil.setInt(
      k,
      (v.duration - v.position).inSeconds < 4 ? 0 : v.position.inMilliseconds,
    );
  }

  double? _drag;
  double _shade = 0;
  Timer? _debounce;
  Uint8List? _still;
  void _scrub(double ms) {
    final player = _controller!;
    final value = ms.clamp(0, player.value.duration.inMilliseconds).toDouble();
    setState(() => _drag = value);
    _debounce?.cancel();
    // Never issue extra network reads for thumbnails during a seek.
    if (player.dataSourceType != DataSourceType.file || _resumeKey == null) {
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 180), () async {
      try {
        final image = await VideoThumbnail.thumbnailData(
          video: Uri.parse(player.dataSource).toFilePath(),
          timeMs: value.round(),
          maxWidth: 192,
          quality: 70,
        );
        if (mounted && _drag == value) setState(() => _still = image);
      } catch (_) {
        // Some formats only support the time preview.
      }
    });
  }

  void _finishSeek({bool cancel = false}) {
    _debounce?.cancel();
    if (!cancel && _drag != null) {
      _controller?.seekTo(Duration(milliseconds: _drag!.round()));
    }
    setState(() {
      _drag = null;
      _still = null;
    });
  }

  void _seek(int seconds) {
    final v = _controller!.value;
    final target = (v.position.inSeconds + seconds).clamp(
      0,
      v.duration.inSeconds,
    );
    _controller!.seekTo(Duration(seconds: target));
  }

  void _rotate() {
    _wide = !_wide;
    SystemChrome.setPreferredOrientations(
      _wide
          ? [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]
          : [],
    );
    setState(() {});
  }

  Future<void> _rate() async {
    final v = await showAppSheet<double>(
      context: context,
      builder: (c) => AppSheet(
        title: const Text('播放速度'),
        content: Wrap(
          spacing: 8,
          children: [
            for (final x in <double>[.5, .75, 1, 1.25, 1.5, 2])
              ChoiceChip(
                label: Text('$x×'),
                selected: x == _speed,
                onSelected: (_) => Navigator.pop(c, x),
              ),
          ],
        ),
      ),
    );
    if (v != null && mounted) {
      await _controller?.setPlaybackSpeed(v);
      if (mounted) setState(() => _speed = v);
    }
  }

  bool _controlsVisible = true;
  bool _downloading = false;
  double? _downloadProgress;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _dismissMini?.call();
    _initializePlayer();
  }

  // Carry the existing decoder and playback lease across the page pop.
  static VoidCallback? _dismissMini;
  void _minimize() {
    final nav = Navigator.of(context, rootNavigator: true);
    final overlay = nav.overlay;
    final player = _controller;
    final page = widget;
    final key = _resumeKey;
    final owner = _owner;
    final privacy = PrivacySettingsService.instance;
    if (player == null ||
        key == null ||
        overlay == null ||
        !Navigator.canPop(context) ||
        privacy.enabled ||
        owner != AppConfig.sessionAccount?.call()) {
      return;
    }
    _dismissMini?.call();
    final lease = _segments;
    _segments = null;
    _controller = null;
    _debounce?.cancel();
    late OverlayEntry entry;
    late Timer watchdog;
    bool closed = false;
    Offset? position;
    bool allowed() =>
        !privacy.enabled && AppConfig.sessionAccount?.call() == owner;
    void close() {
      if (closed) return;
      closed = true;
      _dismissMini = null;
      watchdog.cancel();
      entry.remove();
      entry.dispose();
      final v = player.value;
      StorageUtil.setInt(
        key,
        (v.duration - v.position).inSeconds < 4 ? 0 : v.position.inMilliseconds,
      );
      player.dispose();
      lease?.close();
    }

    void expand() {
      close();
      if (nav.mounted && allowed()) {
        nav.push(MaterialPageRoute(builder: (_) => page));
      }
    }

    entry = OverlayEntry(
      builder: (c) {
        final m = MediaQuery.of(c);
        final right = (m.size.width - 184).clamp(8.0, double.infinity);
        final bottom =
            (m.size.height - m.viewInsets.bottom - m.padding.bottom - 112)
                .clamp(m.padding.top + 8, double.infinity);
        final pos = position ?? Offset(right, bottom - 86);
        final origin = Offset(
          pos.dx.clamp(8, right),
          pos.dy.clamp(m.padding.top + 8, bottom),
        );
        return Positioned(
          left: origin.dx,
          top: origin.dy,
          width: 176,
          height: 104,
          child: GestureDetector(
            onTap: expand,
            onPanUpdate: (d) {
              position = origin + d.delta;
              entry.markNeedsBuild();
            },
            child: Material(
              color: Colors.black,
              elevation: 8,
              clipBehavior: Clip.antiAlias,
              borderRadius: BorderRadius.circular(15),
              child: Stack(
                children: [
                  Center(
                    child: AspectRatio(
                      aspectRatio: player.value.aspectRatio,
                      child: VideoPlayer(player),
                    ),
                  ),
                  Align(
                    alignment: Alignment.topRight,
                    child: IconButton(
                      tooltip: '关闭小窗',
                      icon: const Icon(Icons.close, color: Colors.white),
                      onPressed: close,
                    ),
                  ),
                  Align(
                    alignment: Alignment.bottomLeft,
                    child: ValueListenableBuilder<VideoPlayerValue>(
                      valueListenable: player,
                      builder: (_, v, _) => IconButton(
                        icon: Icon(
                          v.isPlaying ? Icons.pause : Icons.play_arrow,
                          color: Colors.white,
                        ),
                        onPressed: v.isPlaying ? player.pause : player.play,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
    _dismissMini = close;
    watchdog = Timer.periodic(const Duration(milliseconds: 400), (_) {
      if (!allowed() || !nav.mounted || player.value.hasError) close();
    });
    overlay.insert(entry);
    Navigator.pop(context);
  }

  Future<void> _initializePlayer() async {
    try {
      if (widget.isLocal) {
        await _useController(VideoPlayerController.file(File(widget.source)));
        return;
      }

      final cachedPath = widget.drive
          ? null
          : await cachedVideoPath(
              widget.source,
              suggestedFileName: widget.fileName,
            );
      if (!mounted) return;
      if (cachedPath != null) {
        try {
          await _useController(VideoPlayerController.file(File(cachedPath)));
          return;
        } catch (_) {
          if (!mounted || !widget.cacheBeforePlay) rethrow;
          final stale = File(cachedPath);
          if (await stale.exists()) await stale.delete();
          if (!mounted) return;
        }
      }

      if (widget.cacheBeforePlay && widget.allowSave) {
        try {
          await _downloadToCacheAndPlay(streamAbove: 32 * 1024 * 1024);
          return;
        } catch (_) {
          // Keep online playback available if the device cannot cache.
          if (!mounted || _cacheDownloadCancelToken.isCancelled) return;
        }
      }

      final uri = Uri.parse(AppConfig.resourceUrl(widget.source));
      if ((widget.drive || widget.allowSave) &&
          AppConfig.isServer(uri) &&
          !uri.queryParameters.containsKey('privacy') &&
          LargeTransfer.paths.contains(uri.path) &&
          _owner.isNotEmpty) {
        try {
          final seg = await VideoSegments.start(
            source: uri,
            account: _owner,
            active: () => AppConfig.sessionAccount?.call() ?? '',
            headers: AppConfig.mediaHeaders(widget.source),
            persistent: !widget.shared,
          );
          if (!mounted) {
            seg.close();
            return;
          }
          _segments = seg;
          await _useController(VideoPlayerController.networkUrl(seg.uri));
          return;
        } catch (_) {
          _segments?.close();
          _segments = null;
          if (!mounted) return;
          if (widget.shared) rethrow;
        }
      }
      try {
        await _useController(
          VideoPlayerController.networkUrl(
            Uri.parse(AppConfig.requestUrl(widget.source)),
            httpHeaders: AppConfig.mediaHeaders(widget.source),
          ),
        );
      } catch (networkError) {
        if (!mounted) return;
        if (widget.cacheBeforePlay || widget.drive || !widget.allowSave) {
          rethrow;
        }
        await _downloadToCacheAndPlay();
      }
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  Future<void> _useController(VideoPlayerController controller) async {
    final previous = _controller;
    _controller = controller;
    await previous?.dispose();
    try {
      await controller.initialize();
      if (!mounted || _controller != controller) {
        await controller.dispose();
        return;
      }
      final k = _resumeKey;
      final at = k == null ? 0 : StorageUtil.getInt(k) ?? 0;
      if (at > 0 && at < controller.value.duration.inMilliseconds) {
        await controller.seekTo(Duration(milliseconds: at));
      }
      if (!mounted) return;
      await controller.play();
      if (!mounted || _controller != controller) return;
      setState(() {
        _error = null;
        _downloading = false;
        _downloadProgress = null;
      });
    } catch (_) {
      if (_controller == controller) _controller = null;
      await controller.dispose();
      rethrow;
    }
  }

  Future<void> _downloadToCacheAndPlay({int? streamAbove}) async {
    setState(() {
      _downloading = true;
      _downloadProgress = null;
    });
    try {
      final cachePath = await cacheReceivedVideo(
        widget.source,
        suggestedFileName: widget.fileName,
        download: (path) async {
          final response = await HttpUtil().downloadFile(
            widget.source,
            path,
            streamAbove: streamAbove,
            cancelToken: _cacheDownloadCancelToken,
            onReceiveProgress: (received, total) {
              if (!mounted || total <= 0) return;
              final progress = (received / total).clamp(0.0, 1.0);
              if (progress < 1 && progress - (_downloadProgress ?? 0) < 0.01) {
                return;
              }
              setState(() => _downloadProgress = progress);
            },
          );
          return int.tryParse(response.headers.value('content-length') ?? '');
        },
      );
      if (!mounted) return;
      await _useController(VideoPlayerController.file(File(cachePath)));
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _cacheDownloadCancelToken.cancel('视频页面已关闭');
    _remember();
    _segments?.close();
    if (_wide) SystemChrome.setPreferredOrientations([]);
    _controller?.dispose();
    super.dispose();
  }

  String _time(Duration value) {
    final minutes = value.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
    final hours = value.inHours;
    return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
  }

  Future<void> _download() async {
    if (_downloading || !widget.allowSave) return;
    setState(() {
      _downloading = true;
      _downloadProgress = null;
    });
    try {
      await const ChatMediaSaver().saveVideo(
        source: widget.source,
        fileName: widget.fileName ?? videoSuggestedName(widget.source),
        localPath: widget.isLocal
            ? widget.source
            : await cachedVideoPath(
                widget.source,
                suggestedFileName: widget.fileName,
              ),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('视频已保存到系统相册'),
          duration: const Duration(seconds: 2),
        ),
      );
    } on DioException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('下载失败：${error.message ?? '网络异常'}'),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('保存失败，请检查相册权限'),
            duration: Duration(seconds: 2),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  Future<void> _showSaveMenu() async {
    if (!widget.allowSave || _downloading) return;
    final action = await showAppMenu<bool>(
      context: context,
      title: '视频操作',
      items: (context) => [
        ListTile(
          key: const Key('save_video_to_gallery'),
          leading: const Icon(Icons.download_rounded),
          title: const Text('保存到本地'),
          onTap: () => Navigator.pop(context, true),
        ),
      ],
    );
    if (action == true && mounted) await _download();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final initialized = controller?.value.isInitialized ?? false;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _controlsVisible = !_controlsVisible),
          onDoubleTap: initialized ? () {} : null,
          onDoubleTapDown: initialized
              ? (d) => _seek(
                  d.localPosition.dx < MediaQuery.sizeOf(context).width / 2
                      ? -10
                      : 10,
                )
              : null,
          onHorizontalDragUpdate: initialized
              ? (d) {
                  final v = controller!.value;
                  _scrub(
                    (_drag ?? v.position.inMilliseconds.toDouble()) +
                        d.delta.dx *
                            v.duration.inMilliseconds.clamp(10000, 180000) /
                            MediaQuery.sizeOf(context).width,
                  );
                }
              : null,
          onHorizontalDragEnd: initialized ? (_) => _finishSeek() : null,
          onHorizontalDragCancel: initialized
              ? () => _finishSeek(cancel: true)
              : null,
          onVerticalDragUpdate: initialized
              ? (d) {
                  if (d.localPosition.dx <
                      MediaQuery.sizeOf(context).width / 2) {
                    setState(
                      () => _shade = (_shade + d.delta.dy / 280).clamp(0, .78),
                    );
                  } else {
                    controller!.setVolume(
                      (controller.value.volume - d.delta.dy / 220).clamp(0, 1),
                    );
                  }
                }
              : null,
          onLongPressStart: initialized
              ? (_) => controller!.setPlaybackSpeed(2)
              : null,
          onLongPressEnd: initialized
              ? (_) => controller!.setPlaybackSpeed(_speed)
              : null,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (initialized)
                Center(
                  child: AspectRatio(
                    aspectRatio: controller!.value.aspectRatio,
                    child: VideoPlayer(controller),
                  ),
                )
              else if (_error != null)
                Center(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 28),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 20,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.22),
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.error_outline_rounded,
                          color: Colors.white70,
                          size: 34,
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          '视频加载失败',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.white,
                            backgroundColor: Colors.white.withValues(
                              alpha: 0.18,
                            ),
                            shape: const StadiumBorder(),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 9,
                            ),
                          ),
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          onPressed: () {
                            setState(() => _error = null);
                            _initializePlayer();
                          },
                          label: const Text('视频加载失败，点击重试'),
                        ),
                      ],
                    ),
                  ),
                )
              else if (_downloading)
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.62),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.18),
                      ),
                    ),
                    child: Text(
                      _downloadProgress == null
                          ? '正在接收视频…'
                          : '正在接收视频 ${(_downloadProgress! * 100).floor()}%',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                )
              else
                const Center(
                  child: CircularProgressIndicator(color: Colors.white),
                ),
              if (_shade > 0)
                IgnorePointer(
                  child: ColoredBox(
                    color: Colors.black.withValues(alpha: _shade),
                  ),
                ),
              if (_controlsVisible) ...[
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xC2000000), Color(0x00000000)],
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(10, 6, 10, 20),
                      child: Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.14),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.22),
                              ),
                            ),
                            child: IconButton(
                              padding: EdgeInsets.zero,
                              onPressed: () => Navigator.maybePop(context),
                              icon: const Icon(
                                Icons.arrow_back_ios_new_rounded,
                                color: Colors.white,
                                size: 17,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              widget.fileName ?? '',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                shadows: [
                                  Shadow(
                                    color: Color(0x88000000),
                                    blurRadius: 6,
                                  ),
                                ],
                              ),
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                            ),
                          ),
                          if (initialized)
                            Padding(
                              padding: const EdgeInsets.only(right: 4),
                              child: TextButton(
                                onPressed: _rate,
                                style: TextButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  backgroundColor: Colors.white.withValues(
                                    alpha: 0.15,
                                  ),
                                  side: BorderSide(
                                    color: Colors.white.withValues(alpha: 0.22),
                                  ),
                                  shape: const StadiumBorder(),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 11,
                                    vertical: 5,
                                  ),
                                  minimumSize: const Size(0, 32),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                child: Text(
                                  '$_speed×',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          if (initialized &&
                              widget.drive &&
                              !widget.shared &&
                              _resumeKey != null &&
                              !PrivacySettingsService.instance.enabled)
                            IconButton(
                              tooltip: '小窗播放',
                              onPressed: _minimize,
                              icon: const Icon(
                                Icons.picture_in_picture_alt,
                                color: Colors.white,
                              ),
                            ),
                          if (initialized)
                            IconButton(
                              onPressed: _rotate,
                              icon: Icon(
                                _wide
                                    ? Icons.fullscreen_exit
                                    : Icons.fullscreen,
                                color: Colors.white,
                              ),
                            ),
                          if (widget.allowSave)
                            IconButton(
                              onPressed: _downloading ? null : _download,
                              onLongPress: _showSaveMenu,
                              icon: const Icon(
                                Icons.download_rounded,
                                color: Colors.white,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (initialized)
                  Center(
                    child: ValueListenableBuilder<VideoPlayerValue>(
                      valueListenable: controller!,
                      builder: (_, v, _) => Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.45),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.24),
                              ),
                            ),
                            child: IconButton(
                              padding: EdgeInsets.zero,
                              onPressed: () => _seek(-10),
                              icon: const Icon(
                                Icons.replay_10,
                                color: Colors.white,
                                size: 22,
                              ),
                            ),
                          ),
                          const SizedBox(width: 24),
                          Container(
                            width: 66,
                            height: 66,
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.54),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.36),
                                width: 1.4,
                              ),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x66000000),
                                  blurRadius: 18,
                                  offset: Offset(0, 6),
                                ),
                              ],
                            ),
                            child: IconButton(
                              padding: EdgeInsets.zero,
                              iconSize: 40,
                              color: Colors.white,
                              onPressed: () => setState(
                                () => v.isPlaying
                                    ? controller.pause()
                                    : controller.play(),
                              ),
                              icon: Icon(
                                v.isPlaying
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                              ),
                            ),
                          ),
                          const SizedBox(width: 24),
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.45),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.24),
                              ),
                            ),
                            child: IconButton(
                              padding: EdgeInsets.zero,
                              onPressed: () => _seek(10),
                              icon: const Icon(
                                Icons.forward_10,
                                color: Colors.white,
                                size: 22,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (initialized)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: DecoratedBox(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0x00000000), Color(0xCC000000)],
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 24, 14, 14),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.20),
                            ),
                          ),
                          child: ValueListenableBuilder<VideoPlayerValue>(
                            valueListenable: controller!,
                            builder: (context, value, child) => Row(
                              children: [
                                Text(
                                  _time(
                                    _drag == null
                                        ? value.position
                                        : Duration(milliseconds: _drag!.round()),
                                  ),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Expanded(
                                  child: Slider(
                                    activeColor: Colors.white,
                                    inactiveColor: Colors.white24,
                                    secondaryActiveColor: Colors.white54,
                                    max: value.duration.inMilliseconds
                                        .clamp(1, double.infinity)
                                        .toDouble(),
                                    value:
                                        (_drag ??
                                                value.position.inMilliseconds
                                                    .toDouble())
                                            .clamp(
                                              0,
                                              value.duration.inMilliseconds,
                                            )
                                            .toDouble(),
                                    secondaryTrackValue: value.buffered.isEmpty
                                        ? null
                                        : value.buffered.last.end.inMilliseconds
                                              .clamp(
                                                0,
                                                value.duration.inMilliseconds,
                                              )
                                              .toDouble(),
                                    onChanged: _scrub,
                                    onChangeEnd: (_) => _finishSeek(),
                                  ),
                                ),
                                Text(
                                  _time(value.duration),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                IconButton(
                                  onPressed: () => setState(
                                    () => controller.setVolume(
                                      value.volume == 0 ? 1 : 0,
                                    ),
                                  ),
                                  icon: Icon(
                                    value.volume == 0
                                        ? Icons.volume_off
                                        : Icons.volume_up,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
              if (_drag != null)
                Center(
                  child: IgnorePointer(
                    child: Material(
                      color: Colors.black87,
                      borderRadius: BorderRadius.circular(14),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_still != null)
                              Image.memory(_still!, height: 70),
                            Text(
                              _time(Duration(milliseconds: _drag!.round())),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              if (_downloading)
                Positioned(
                  left: 24,
                  right: 24,
                  top: 62,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      minHeight: 4,
                      value: _downloadProgress,
                      color: Colors.white,
                      backgroundColor: Colors.white24,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

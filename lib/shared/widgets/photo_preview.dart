import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/widgets.dart';

import '../../core/cache/app_image_cache.dart';
import '../../core/cache/image_download_service.dart';

/// Resolves the list image only. The viewer and save actions keep the original.
class PhotoPreview extends StatefulWidget {
  const PhotoPreview({
    super.key,
    required this.image,
    this.builder,
    this.maxDecodeSide = 1280,
    this.thumbnailSide,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.errorBuilder,
    this.frameBuilder,
    this.placeholder,
  });

  final ImageProvider image;
  final int maxDecodeSide;
  final int? thumbnailSide;
  final Widget Function(ImageProvider provider)? builder;
  final double? width;
  final double? height;
  final BoxFit fit;
  final ImageErrorWidgetBuilder? errorBuilder;
  final ImageFrameBuilder? frameBuilder;
  final Widget? placeholder;

  @override
  State<PhotoPreview> createState() => _PhotoPreviewState();
}

class _PhotoPreviewState extends State<PhotoPreview> {
  StreamSubscription<String>? _subscription;
  ImageProvider? _display;
  int _generation = 0;
  VoidCallback? _release;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Scroll physics can depend on the inherited View.
    if (_generation == 0) _bind();
  }

  @override
  void didUpdateWidget(PhotoPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.image != widget.image ||
        oldWidget.thumbnailSide != widget.thumbnailSide ||
        oldWidget.maxDecodeSide != widget.maxDecodeSide) {
      _bind();
    }
  }

  // Use the original bytes but keep scrolling grids from decoding every
  // camera photo at full sensor resolution. The viewer is unrestricted.
  ResizeImage _bounded(FileImage source) => ResizeImage(
    source,
    width: widget.maxDecodeSide,
    height: widget.maxDecodeSide,
    policy: ResizeImagePolicy.fit,
  );

  void _bind() {
    _release?.call();
    _release = null;
    _subscription?.cancel();
    _generation++;
    final original = widget.image;
    _display = original;
    if (original is FileImage) {
      _display = _bounded(original);
      return;
    }
    if (original is NetworkImage) {
      // Privacy images never consult the shared disk cache.
      final thumb = AppImageCache.thumbnailUrl(
        original.url,
        side: widget.thumbnailSide,
      );
      if (thumb != original.url) {
        _display = NetworkImage(
          thumb,
          scale: original.scale,
          headers: original.headers,
        );
      }
      return;
    }
    if (original is! CachedNetworkImageProvider ||
        original.cacheManager != AppImageCache.manager) {
      return;
    }
    final thumbUrl = AppImageCache.thumbnailUrl(
      original.url,
      side: widget.thumbnailSide,
    );
    if (thumbUrl == original.url) return;

    // A warm thumbnail can paint on the very first frame. Do not start a
    // thumbnail download before checking disk for an existing original.
    final local = AppImageCache.warmOriginal(original.url);
    final thumb = AppImageCache.provider(thumbUrl);
    _display =
        local ?? (imageCache.statusForKey(thumb).keepAlive ? thumb : null);
    _release = AppImageCache.downloads.retain(
      AppImageCache.cacheKey(thumbUrl),
      visible: _onScreen,
    );
    ImageDiagnostics.active?.previews++;
    if (_display != null) ImageDiagnostics.active?.warm++;
    final key = original.cacheKey;
    _subscription = AppImageCache.writes
        .where((event) => event == key)
        .listen((_) => _lookup(original.url, thumb));
    _lookupWhenReady(original.url, thumb, _generation);
  }

  bool _onScreen() {
    if (!mounted) return false;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return true;
    final view = View.maybeOf(context);
    if (view == null) return true;
    final screen = Offset.zero & (view.physicalSize / view.devicePixelRatio);
    return screen.overlaps(box.localToGlobal(Offset.zero) & box.size);
  }

  void _lookupWhenReady(String url, ImageProvider thumb, int generation) {
    if (!mounted || generation != _generation) return;
    if (_display == null &&
        Scrollable.recommendDeferredLoadingForContext(context)) {
      WidgetsBinding.instance.scheduleFrameCallback((_) {
        _lookupWhenReady(url, thumb, generation);
      });
      return;
    }
    _lookup(url, thumb);
  }

  Future<void> _lookup(String url, ImageProvider thumb) async {
    final generation = ++_generation;
    final file = await AppImageCache.localOriginal(url);
    if (!mounted || generation != _generation) return;
    ImageProvider next = thumb;
    if (file != null) {
      // Leave the thumbnail visible until the first frame decodes.
      ImageDiagnostics.active?.originalsOnDisk++;
      final local = _bounded(FileImage(file));
      if (local == _display) return;
      var valid = true;
      final stats = ImageDiagnostics.active;
      final watch = stats == null ? null : (Stopwatch()..start());
      await precacheImage(local, context, onError: (_, _) => valid = false);
      if (valid && watch != null) stats?.frame(watch);
      if (!mounted || generation != _generation) return;
      if (valid) {
        final imageKey = await local.obtainKey(ImageConfiguration.empty);
        if (!mounted || generation != _generation) return;
        AppImageCache.rememberPreview(url, local, imageKey);
        next = local;
      }
    }
    if (next != _display) setState(() => _display = next);
  }

  @override
  void dispose() {
    _release?.call();
    _release = null;
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _display;
    if (image == null) {
      return widget.placeholder ??
          SizedBox(width: widget.width, height: widget.height);
    }
    return widget.builder?.call(image) ??
        Image(
          image: image,
          width: widget.width,
          height: widget.height,
          fit: widget.fit,
          errorBuilder: widget.errorBuilder,
          frameBuilder: widget.frameBuilder,
        );
  }
}

import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/widgets.dart';

import '../../core/cache/app_image_cache.dart';

/// Resolves the list image only. The viewer and save actions keep the original.
class PhotoPreview extends StatefulWidget {
  const PhotoPreview({
    super.key,
    required this.image,
    this.builder,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.errorBuilder,
    this.frameBuilder,
    this.placeholder,
  });

  final ImageProvider image;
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

  @override
  void initState() {
    super.initState();
    _bind();
  }

  @override
  void didUpdateWidget(PhotoPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.image != widget.image) _bind();
  }

  // Use the original bytes but keep scrolling grids from decoding every
  // camera photo at full sensor resolution. The viewer is unrestricted.
  ResizeImage _bounded(FileImage source) => ResizeImage(
    source,
    width: 1280,
    height: 1280,
    policy: ResizeImagePolicy.fit,
  );

  void _bind() {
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
      final thumb = AppImageCache.thumbnailUrl(original.url);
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
        original.cacheManager != AppImageCache.manager ||
        AppImageCache.thumbnailUrl(original.url) == original.url) {
      return;
    }

    _display = null;
    final key = original.cacheKey;
    _subscription = AppImageCache.writes
        .where((event) => event == key)
        .listen((_) => _lookup(original.url));
    _lookup(original.url);
  }

  Future<void> _lookup(String url) async {
    final generation = ++_generation;
    final file = await AppImageCache.localOriginal(url);
    if (!mounted || generation != _generation) return;
    ImageProvider next = AppImageCache.thumbnailProvider(url);
    if (file != null) {
      // Leave the thumbnail visible until the first frame decodes.
      final local = _bounded(FileImage(file));
      var valid = true;
      await precacheImage(local, context, onError: (_, _) => valid = false);
      if (!mounted || generation != _generation) return;
      if (valid) next = local;
    }
    if (next != _display) setState(() => _display = next);
  }

  @override
  void dispose() {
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

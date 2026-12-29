import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../../core/cache/app_image_cache.dart';
import '../../star_shop/skin.dart';

/// Renders the Space backdrop / cover image with:
/// 1. Full-resolution original cached image + `FilterQuality.high` (eliminates
///    960px thumbnail upscaling blur).
/// 2. Portrait UHD default Jade Mist wallpaper (`1512x2688`) for suite 0 when
///    shown full-screen, matching the sharpness of suites 1..7.
/// 3. Automatic aspect-ratio adaptation when [fullScreenAdaptive] is enabled:
///    - Portrait photos (`height / width >= 1.25`) fill the screen edge-to-edge.
///    - Landscape & square photos (`height / width < 1.25`) render razor-sharp
///      at their natural top-stage proportion and feather seamlessly into a
///      color-matched soft-blurred ambient extension below — zero vertical
///      stretching or harsh cropping!
class SpaceCover extends StatefulWidget {
  const SpaceCover({
    super.key,
    required this.imageUrl,
    this.loading = false,
    this.alignment = const Alignment(0, -0.35),
    this.cacheWidth,
    this.showAmbientLayer = true,
    this.fullScreenAdaptive = false,
    this.imageProviderOverride,
  });

  static const defaultAsset =
      'assets/images/star_shop/splash_default_uhd.webp';

  final String imageUrl;
  final bool loading;
  final Alignment alignment;
  final int? cacheWidth;
  final bool showAmbientLayer;
  final bool fullScreenAdaptive;

  @visibleForTesting
  final ImageProvider<Object>? imageProviderOverride;

  /// Returns `true` when an image with dimensions [width]x[height] is landscape
  /// or square and should use the adaptive top-stage + blurred extension layout
  /// inside a full-screen portrait Space instead of vertical stretching.
  static bool shouldUseLandscapeAdaptive(int width, int height) {
    if (width <= 0 || height <= 0) return false;
    return (height / width) < 1.25;
  }

  @override
  State<SpaceCover> createState() => _SpaceCoverState();
}

class _SpaceCoverState extends State<SpaceCover> {
  ImageStream? _stream;
  ImageStreamListener? _listener;
  ImageProvider<Object>? _boundProvider;
  int? _imageWidth;
  int? _imageHeight;
  bool _hasError = false;

  ImageProvider<Object>? _resolveProvider() {
    if (widget.imageProviderOverride != null) {
      return widget.imageProviderOverride;
    }
    final url = widget.imageUrl.trim();
    if (url.isEmpty) return null;
    final base = AppImageCache.provider(url);
    return widget.cacheWidth != null
        ? ResizeImage.resizeIfNeeded(widget.cacheWidth, null, base)
        : base;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _bindStream();
  }

  @override
  void didUpdateWidget(covariant SpaceCover oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl ||
        oldWidget.cacheWidth != widget.cacheWidth ||
        oldWidget.imageProviderOverride != widget.imageProviderOverride) {
      _bindStream();
    }
  }

  void _unbindStream() {
    if (_stream != null && _listener != null) {
      _stream!.removeListener(_listener!);
    }
    _stream = null;
    _listener = null;
  }

  void _bindStream() {
    final provider = _resolveProvider();
    if (provider == _boundProvider && _stream != null) return;
    _unbindStream();
    _boundProvider = provider;
    _imageWidth = null;
    _imageHeight = null;
    _hasError = false;
    if (provider == null) return;

    final stream = provider.resolve(createLocalImageConfiguration(context));
    final listener = ImageStreamListener(
      (ImageInfo info, bool synchronousCall) {
        final w = info.image.width;
        final h = info.image.height;
        if (!mounted) return;
        if (_imageWidth != w || _imageHeight != h || _hasError) {
          if (synchronousCall) {
            _imageWidth = w;
            _imageHeight = h;
            _hasError = false;
          } else {
            setState(() {
              _imageWidth = w;
              _imageHeight = h;
              _hasError = false;
            });
          }
        }
      },
      onError: (_, _) {
        if (mounted && !_hasError) {
          setState(() => _hasError = true);
        }
      },
    );
    _stream = stream;
    _listener = listener;
    stream.addListener(listener);
  }

  @override
  void dispose() {
    _unbindStream();
    super.dispose();
  }

  Widget _buildDefaultCover(BuildContext context) {
    final skin = ShopSkin.of(context);
    final wall = skin.look.length > 1 && skin.look[1] > 0
        ? skin.look[1]
        : skin.suite;
    if (wall != 0) {
      final provider = ResizeImage.resizeIfNeeded(
        widget.cacheWidth,
        null,
        wallImageProvider(wall),
      );
      return RepaintBoundary(
        child: Stack(
          key: ValueKey('space_cover_suite_$wall'),
          fit: StackFit.expand,
          children: [
            Image(
              image: provider,
              fit: BoxFit.cover,
              filterQuality: FilterQuality.high,
              gaplessPlayback: true,
              alignment: widget.alignment,
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    skin.spec.deep.withValues(alpha: 0.14),
                    Colors.transparent,
                    skin.spec.deep.withValues(alpha: 0.24),
                  ],
                ),
              ),
            ),
            if (widget.showAmbientLayer)
              ShopSuiteAmbientLayer(suite: wall, intensity: 0.72),
          ],
        ),
      );
    }
    return Image.asset(
      SpaceCover.defaultAsset,
      fit: BoxFit.cover,
      filterQuality: FilterQuality.high,
      alignment: widget.alignment,
      gaplessPlayback: true,
    );
  }

  Widget _buildCustomImage(
    BuildContext context,
    ImageProvider<Object> provider,
    Widget fallback,
    Widget placeholder,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final skin = ShopSkin.of(context);
    final imgW = _imageWidth;
    final imgH = _imageHeight;
    final useLandscapeAdaptive =
        widget.fullScreenAdaptive &&
        imgW != null &&
        imgH != null &&
        SpaceCover.shouldUseLandscapeAdaptive(imgW, imgH);

    if (!useLandscapeAdaptive) {
      return Image(
        key: const ValueKey('space_cover_portrait_full'),
        image: provider,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.high,
        alignment: widget.alignment,
        gaplessPlayback: true,
        frameBuilder: (_, child, frame, wasSync) =>
            (wasSync || frame != null) ? child : placeholder,
        errorBuilder: (_, _, _) => fallback,
      );
    }

    // Landscape / square photo inside a full-screen portrait Space:
    // keep the hero photo crisp at its natural aspect ratio at the top, and
    // feather it seamlessly into a softly blurred color-matched ambient backdrop.
    final aspectHOverW = (imgH / imgW).clamp(0.42, 1.25);
    return LayoutBuilder(
      key: const ValueKey('space_cover_landscape_adaptive'),
      builder: (context, constraints) {
        final boxW = constraints.maxWidth.isFinite && constraints.maxWidth > 0
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final boxH = constraints.maxHeight.isFinite && constraints.maxHeight > 0
            ? constraints.maxHeight
            : MediaQuery.sizeOf(context).height;
        final stageHeight = (boxW * aspectHOverW).clamp(
          boxH * 0.36,
          boxH * 0.62,
        );
        final scrimColor = isDark ? skin.spec.darkBg : skin.spec.lightBg;

        return Stack(
          fit: StackFit.expand,
          children: [
            // Soft color-matched ambient extension filling the lower feed area.
            ClipRect(
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 26, sigmaY: 26),
                child: Transform.scale(
                  scale: 1.12,
                  child: Image(
                    image: provider,
                    fit: BoxFit.cover,
                    filterQuality: FilterQuality.low,
                    gaplessPlayback: true,
                    errorBuilder: (_, _, _) => fallback,
                  ),
                ),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.0, 0.42, 1.0],
                  colors: [
                    scrimColor.withValues(alpha: isDark ? 0.20 : 0.14),
                    scrimColor.withValues(alpha: isDark ? 0.42 : 0.34),
                    scrimColor.withValues(alpha: isDark ? 0.68 : 0.56),
                  ],
                ),
              ),
            ),
            // Razor-sharp unstretched top-stage photograph with feathered bottom edge.
            Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: boxW,
                height: stageHeight,
                child: ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (rect) => const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0.0, 0.76, 1.0],
                    colors: [Colors.white, Colors.white, Colors.transparent],
                  ).createShader(rect),
                  child: Image(
                    image: provider,
                    fit: BoxFit.cover,
                    filterQuality: FilterQuality.high,
                    alignment: Alignment.center,
                    gaplessPlayback: true,
                    errorBuilder: (_, _, _) => fallback,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final fallback = _buildDefaultCover(context);
    final placeholder = ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
    );
    final provider = _resolveProvider();
    if (provider == null) return widget.loading ? placeholder : fallback;
    if (_hasError) return fallback;
    return _buildCustomImage(context, provider, fallback, placeholder);
  }
}

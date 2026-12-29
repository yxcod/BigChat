import 'package:flutter/material.dart';

import '../../../core/cache/app_image_cache.dart';
import '../../../shared/widgets/photo_preview.dart';
import '../../star_shop/skin.dart';

class SpaceCover extends StatelessWidget {
  const SpaceCover({
    super.key,
    required this.imageUrl,
    this.loading = false,
    this.alignment = const Alignment(0, -0.35),
    this.cacheWidth,
    this.showAmbientLayer = true,
  });

  static const defaultAsset = 'assets/images/profile/jade_mist.webp';
  final String imageUrl;
  final bool loading;
  final Alignment alignment;
  final int? cacheWidth;
  final bool showAmbientLayer;

  Widget _buildDefaultCover(BuildContext context) {
    final skin = ShopSkin.of(context);
    final wall = skin.look.length > 1 && skin.look[1] > 0
        ? skin.look[1]
        : skin.suite;
    if (wall != 0) {
      final provider = ResizeImage.resizeIfNeeded(
        cacheWidth,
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
              filterQuality: FilterQuality.medium,
              gaplessPlayback: true,
              alignment: alignment,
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
            if (showAmbientLayer)
              ShopSuiteAmbientLayer(suite: wall, intensity: 0.72),
          ],
        ),
      );
    }
    return Image.asset(
      defaultAsset,
      fit: BoxFit.cover,
      alignment: alignment,
      gaplessPlayback: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final fallback = _buildDefaultCover(context);
    // Don't paint the default photograph while ownership or pixels are pending.
    final placeholder = ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
    );
    if (imageUrl.trim().isEmpty) return loading ? placeholder : fallback;
    return PhotoPreview(
      thumbnailSide: 960,
      placeholder: placeholder,
      image: AppImageCache.provider(imageUrl),
      fit: BoxFit.cover,
      frameBuilder: (_, child, frame, _) => frame == null ? placeholder : child,
      errorBuilder: (_, _, _) => fallback,
    );
  }
}

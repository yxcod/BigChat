import 'package:flutter/material.dart';

import '../../../core/cache/app_image_cache.dart';
import '../../../shared/widgets/photo_preview.dart';

class SpaceCover extends StatelessWidget {
  const SpaceCover({super.key, required this.imageUrl, this.loading = false});

  static const defaultAsset = 'assets/images/profile/coast.webp';
  final String imageUrl;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final coast = Image.asset(defaultAsset, fit: BoxFit.cover);
    // Don't paint the default photograph while ownership or pixels are pending.
    final placeholder = ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
    );
    if (imageUrl.trim().isEmpty) return loading ? placeholder : coast;
    return PhotoPreview(
      thumbnailSide: 960,
      placeholder: placeholder,
      image: AppImageCache.provider(imageUrl),
      fit: BoxFit.cover,
      frameBuilder: (_, child, frame, _) => frame == null ? placeholder : child,
      errorBuilder: (_, _, _) => coast,
    );
  }
}

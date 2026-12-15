import 'package:flutter/material.dart';

import '../../../core/cache/app_image_cache.dart';

class SpaceCover extends StatelessWidget {
  const SpaceCover({super.key, required this.imageUrl});

  static const defaultAsset = 'assets/images/profile/coast.webp';
  final String imageUrl;

  @override
  Widget build(BuildContext context) {
    final coast = Image.asset(defaultAsset, fit: BoxFit.cover);
    if (imageUrl.trim().isEmpty) return coast;
    return Image(
      image: AppImageCache.thumbnailProvider(imageUrl),
      fit: BoxFit.cover,
      frameBuilder: (_, child, frame, _) => frame == null ? coast : child,
      errorBuilder: (_, _, _) => coast,
    );
  }
}

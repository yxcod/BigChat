import 'package:flutter/material.dart';

import '../../core/cache/app_image_cache.dart';
import 'photo_preview.dart';

/// New accounts can arrive as a raw marker or an authenticated image URL.
class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    required this.imageUrl,
    required this.radius,
    this.isGroup = false,
  });

  final String imageUrl;
  final double radius;
  final bool isGroup;

  static bool isDefault(String value) {
    final url = value.trim();
    final name = Uri.tryParse(url)?.queryParameters['imageName'] ?? url;
    return const {'', 'init', '👤', 'null'}.contains(name.trim().toLowerCase());
  }

  @override
  Widget build(BuildContext context) {
    final fallback = ColoredBox(
      color: const Color(0xFFDDEEFF),
      child: Center(
        child: Icon(
          isGroup ? Icons.groups_2_outlined : Icons.person_rounded,
          color: const Color(0xFF538FD8),
          size: radius * 1.38,
        ),
      ),
    );
    final url = imageUrl.trim();
    return ClipOval(
      child: SizedBox.square(
        dimension: radius * 2,
        child: isDefault(url)
            ? fallback
            : PhotoPreview(
                image: AppImageCache.provider(url),
                placeholder: fallback,
                thumbnailSide: 128,
                maxDecodeSide: 256,
                fit: BoxFit.cover,
                frameBuilder: (_, child, frame, _) =>
                    frame == null ? fallback : child,
                errorBuilder: (_, _, _) => fallback,
              ),
      ),
    );
  }
}

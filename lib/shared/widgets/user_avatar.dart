import 'package:flutter/material.dart';

import '../../core/cache/app_image_cache.dart';
import '../../utils/gloabl.dart';
import 'photo_preview.dart';

/// New accounts can arrive as a raw marker or an authenticated image URL.
class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    required this.imageUrl,
    required this.radius,
    this.isGroup = false,
    this.fallback,
  });

  final String imageUrl;
  final double radius;
  final bool isGroup;
  final Widget? fallback;

  static bool isDefault(String value) {
    final url = value.trim();
    final name = Uri.tryParse(url)?.queryParameters['imageName'] ?? url;
    return const {'', 'init', '👤', 'null'}.contains(name.trim().toLowerCase());
  }

  /// Resolves a user's avatar URL from an explicit avatar name/URL or from
  /// cached self/group-member/friend profiles, handling both raw filenames and
  /// already-resolved HTTP(S) URLs cleanly.
  static String resolveUserAvatarUrl(
    String userId, {
    String? rawAvatar,
    int? groupId,
  }) {
    final uid = userId.trim();
    if (uid.isEmpty) return '';

    final global = GlobalUtil();
    String candidate = (rawAvatar ?? '').trim();
    Object? version;

    bool hasUsableAvatar(String v) => v.isNotEmpty && !isDefault(v);

    if (!hasUsableAvatar(candidate)) {
      final me = global.userName?.trim() ?? '';
      if (me.isNotEmpty && uid == me) {
        final selfAvatar = (global.userInfoModel.avatar ?? '').trim();
        if (hasUsableAvatar(selfAvatar)) candidate = selfAvatar;
      }
    }

    if (!hasUsableAvatar(candidate) && groupId != null && groupId > 0) {
      for (final member in global.getGroupMembers(groupId)) {
        if (member.userId.trim() == uid) {
          final mAvatar = member.avatar.trim();
          if (hasUsableAvatar(mAvatar)) {
            candidate = mAvatar;
            break;
          }
        }
      }
    }

    if (!hasUsableAvatar(candidate)) {
      final friends = global.userInfoModel.friendListData;
      if (friends != null) {
        for (final friend in friends) {
          if (friend.userName?.trim() == uid) {
            final fAvatar = (friend.avatar ?? '').trim();
            if (hasUsableAvatar(fAvatar)) {
              candidate = fAvatar;
              version = friend.modifyTime;
              break;
            }
          }
        }
      }
    }

    if (!hasUsableAvatar(candidate)) return '';
    if (candidate.startsWith('http://') || candidate.startsWith('https://')) {
      return candidate;
    }
    try {
      return global.getImageURL(uid, candidate, version: version);
    } catch (_) {
      return '';
    }
  }

  /// Resolves a group's avatar URL safely whether stored as filename or URL.
  static String resolveGroupAvatarUrl(String groupId, String rawAvatar) {
    final gid = groupId.trim();
    final candidate = rawAvatar.trim();
    if (gid.isEmpty || candidate.isEmpty || isDefault(candidate)) return '';
    if (candidate.startsWith('http://') || candidate.startsWith('https://')) {
      return candidate;
    }
    try {
      return GlobalUtil().getImageURL(gid, candidate);
    } catch (_) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final effectiveFallback =
        fallback ??
        ColoredBox(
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
            ? effectiveFallback
            : PhotoPreview(
                image: AppImageCache.provider(url),
                placeholder: effectiveFallback,
                thumbnailSide: 128,
                maxDecodeSide: 256,
                fit: BoxFit.cover,
                frameBuilder: (_, child, frame, _) =>
                    frame == null ? effectiveFallback : child,
                errorBuilder: (_, _, _) => effectiveFallback,
              ),
      ),
    );
  }
}

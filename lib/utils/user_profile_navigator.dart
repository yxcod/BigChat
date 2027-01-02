import 'dart:async';

import 'package:flutter/material.dart';

import '../api/getInfoAPI.dart';
import '../features/star_shop/space_theme_fx.dart';
import '../model/friendInfoModel.dart';
import '../pages/friendManage/friendDetailPage.dart';
import 'gloabl.dart';

Future<void> openUserProfile(
  BuildContext context, {
  required String userName,
  String? fallbackNickname,
  String? fallbackAvatarName,
  VoidCallback? onProfileUpdated,
}) async {
  final normalizedUserName = userName.trim();
  if (normalizedUserName.isEmpty) {
    return;
  }

  final globalUtil = GlobalUtil();
  FriendInfoModel? friendInfo;
  for (final friend
      in globalUtil.userInfoModel.friendListData ?? const <FriendInfoModel>[]) {
    if (friend.userName == normalizedUserName) {
      friendInfo = friend;
      break;
    }
  }

  final cached = FriendProfileSnapshotCache.instance.read(normalizedUserName);
  var nickname = friendInfo?.nickName?.trim().isNotEmpty == true
      ? friendInfo!.nickName!.trim()
      : cached != null && cached.nickname.isNotEmpty
      ? cached.nickname
      : (fallbackNickname?.trim().isNotEmpty == true
            ? fallbackNickname!.trim()
            : normalizedUserName);
  var avatarName = friendInfo?.avatar?.trim().isNotEmpty == true
      ? friendInfo!.avatar!.trim()
      : cached != null && cached.avatar.isNotEmpty
      ? cached.avatar
      : (fallbackAvatarName?.trim() ?? '');
  var signature = friendInfo?.signature?.trim().isNotEmpty == true
      ? friendInfo!.signature!.trim()
      : (cached?.signature ?? '');
  var gender = (friendInfo?.gender ?? 0) != 0
      ? friendInfo!.gender
      : (cached?.gender ?? 0);
  var region = friendInfo?.region.trim().isNotEmpty == true
      ? friendInfo!.region.trim()
      : (cached?.region ?? '');

  final hasKnownProfile =
      friendInfo != null ||
      cached != null ||
      (fallbackNickname?.trim().isNotEmpty == true);
  final hasCachedOutfit = PeerOutfitCache.peek(normalizedUserName) != null;

  if (hasKnownProfile) {
    // Already have local/cached profile info: push immediately with zero tap
    // lag while FriendDetailPage silently revalidates basic profile, outfit,
    // space cover, and moments in the background.
    if (hasCachedOutfit) {
      unawaited(PeerOutfitCache.prefetch(normalizedUserName));
    } else {
      await PeerOutfitCache.prefetch(
        normalizedUserName,
        timeout: const Duration(milliseconds: 280),
      );
    }
  } else {
    // First-time lookup of an unknown stranger with no local/fallback data.
    final outfitFuture = PeerOutfitCache.prefetch(
      normalizedUserName,
      timeout: const Duration(milliseconds: 350),
    );
    try {
      final userInfo = await getUserInfoApi(normalizedUserName);
      if ((userInfo.nickName ?? '').trim().isNotEmpty) {
        nickname = userInfo.nickName!.trim();
      }
      if ((userInfo.avatar ?? '').trim().isNotEmpty) {
        avatarName = userInfo.avatar!.trim();
      }
      if ((userInfo.signature ?? '').trim().isNotEmpty) {
        signature = userInfo.signature!.trim();
      }
      gender = userInfo.gender;
      region = userInfo.region.trim();
      FriendProfileSnapshotCache.instance.saveBasic(
        normalizedUserName,
        nickname: nickname,
        avatar: avatarName,
        signature: signature,
        gender: gender,
        region: region,
      );
    } catch (error) {
      debugPrint('加载用户基础资料失败，使用聊天中的缓存信息: $error');
    }
    await outfitFuture;
  }

  var avatarUrl = avatarName;
  if (avatarName.isNotEmpty &&
      !avatarName.startsWith('http://') &&
      !avatarName.startsWith('https://')) {
    try {
      avatarUrl = globalUtil.getImageURL(normalizedUserName, avatarName);
    } catch (error) {
      debugPrint('生成用户头像地址失败: $error');
      avatarUrl = '';
    }
  }

  if (!context.mounted) {
    return;
  }

  await Navigator.pushNamed(
    context,
    '/friendDetailPage',
    arguments: {
      'avatar': avatarUrl,
      'remark': friendInfo?.remarks ?? '',
      'nickname': nickname,
      'userName': normalizedUserName,
      'signature': signature,
      'gender': gender,
      'region': region,
      'isFriend': friendInfo != null,
    },
  );
  if (context.mounted) onProfileUpdated?.call();
}

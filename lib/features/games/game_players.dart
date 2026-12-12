import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show StringCharacters;

import '../../core/cache/app_image_cache.dart';
import '../../utils/gloabl.dart';
import 'game_room.dart';

String? gameAvatarUrl(String user, String avatar) {
  if (avatar.isEmpty) return null;
  if (avatar.startsWith('https://') || avatar.startsWith('http://')) {
    return avatar;
  }
  final global = GlobalUtil();
  if (global.token == null || user.isEmpty) return null;
  return global.getImageURL(user, avatar);
}

// Only a bounded PNG thumbnail goes into the WebView, never the authenticated
// download URL, account ID, or original image.
Future<String> _loadPhoto(String url) async {
  final file = await AppImageCache.manager.getSingleFile(
    url,
    key: AppImageCache.cacheKey(url),
  );
  return gamePhotoData(await file.readAsBytes());
}

@visibleForTesting
Future<String> gamePhotoData(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodecWithSize(
    await ui.ImmutableBuffer.fromUint8List(bytes),
    getTargetSize: (width, height) => ui.TargetImageSize(
      width: width > 160 && width >= height ? 160 : null,
      height: height > 160 && height > width ? 160 : null,
    ),
  );
  try {
    final frame = await codec.getNextFrame();
    try {
      final data = await frame.image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) return '';
      return 'data:image/png;base64,${base64Encode(Uint8List.sublistView(data))}';
    } finally {
      frame.image.dispose();
    }
  } finally {
    codec.dispose();
  }
}

/// Seat indices are absolute (east first), even when the viewer sits elsewhere.
/// Profile changes are independent of moves and may precede WebView readiness.
class MahjongPlayers {
  MahjongPlayers(this.send, {this.load = _loadPhoto});

  final void Function(int, GameData) send;
  final Future<String> Function(String) load;
  final _profiles = <int, GameData>{};
  final _urls = <int, String?>{};

  void update(
    String owner,
    GameRoom? room,
    ({String name, String avatar}) Function(String) profile,
  ) {
    // In solo play the local player is east. The other seats remain bots.
    final seats = room?.players;
    for (var i = 0; i < (seats?.length ?? 1); i++) {
      final user = seats == null ? owner : seats[i]['user'] as String;
      final player = profile(user);
      _set(i, player.name, gameAvatarUrl(user, player.avatar));
    }
  }

  void _set(int seat, String name, String? url) {
    final previous = _profiles[seat];
    final samePhoto = previous != null && _urls[seat] == url;
    if (samePhoto && previous['name'] == name) return;
    _urls[seat] = url;
    final data = <String, dynamic>{
      'name': name,
      'initial': name.characters.take(1).toString(),
      'photo': samePhoto ? previous['photo'] : '',
    };
    _profiles[seat] = data;
    send(seat, data);
    if (!samePhoto && url != null) unawaited(_fetch(seat, url));
  }

  Future<void> _fetch(int seat, String url) async {
    try {
      final photo = await load(url);
      final current = _profiles[seat];
      if (current == null || _urls[seat] != url || photo.isEmpty) return;
      final updated = {...current, 'photo': photo};
      _profiles[seat] = updated;
      send(seat, updated);
    } catch (_) {
      // Keep the initial and allow a retry on the next profile refresh.
      if (_urls[seat] == url) _urls.remove(seat);
    }
  }

  void replay() => _profiles.forEach(send);

  void clear() {
    _profiles.clear();
    _urls.clear();
  }
}

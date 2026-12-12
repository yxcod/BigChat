import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_base/features/games/game_players.dart';
import 'package:flutter_base/features/games/game_room.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'solo sends only east, online uses absolute seats even for a west viewer',
    () {
      final sent = <int, GameData>{};
      final players = MahjongPlayers((i, data) => sent[i] = data);
      final nicknames = {'a': '清风', 'b': '山月', 'me': '🌻小夏', 'd': '秋雨'};
      ({String name, String avatar}) profile(String user) =>
          (name: nicknames[user]!, avatar: '');
      players.update('me', null, profile);
      expect(sent.keys, [0]);
      expect(sent[0], {'name': '🌻小夏', 'initial': '🌻', 'photo': ''});
      players.clear();
      sent.clear();
      players.update(
        'me',
        GameRoom({
          'players': [
            for (final user in nicknames.keys) {'user': user},
          ],
        }),
        profile,
      );
      expect(sent.length, 4);
      sent.clear();
      players.replay();
      expect([
        for (var i = 0; i < 4; i++) sent[i]!['name'],
      ], nicknames.values.toList());
    },
  );

  test(
    'only the latest avatar can replace a fallback, even after a rename or disposal',
    () async {
      final requests = <Completer<String>>[];
      final sent = <GameData>[];
      final players = MahjongPlayers(
        (i, data) => sent.add(data),
        load: (url) {
          final request = Completer<String>();
          requests.add(request);
          return request.future;
        },
      );
      void publish(String name, String image) => players.update(
        'me',
        null,
        (_) => (name: name, avatar: 'https://example.invalid/$image'),
      );
      publish('旧名', 'old');
      publish('新名', 'new');
      publish('新昵称', 'new');
      expect(requests.length, 2);
      requests.last.complete('new-photo');
      requests.first.complete('stale-photo');
      await Future<void>.delayed(Duration.zero);
      expect(sent.last, {'name': '新昵称', 'initial': '新', 'photo': 'new-photo'});
      expect(jsonEncode(sent), isNot(contains('https://')));
      publish('新昵称', 'failed');
      requests.last.completeError(Exception('offline'));
      await Future<void>.delayed(Duration.zero);
      expect(sent.last['photo'], '');
      publish('新昵称', 'failed');
      expect(requests.length, 4);
      players.clear();
      sent.clear();
      requests.last.complete('late-photo');
      await Future<void>.delayed(Duration.zero);
      players.replay();
      expect(sent, isEmpty);
    },
  );

  test(
    'avatar thumbnails are bounded PNGs and preserve aspect ratio',
    () async {
      final bytes = await rootBundle.load('assets/games/mahjong/moon.webp');
      final photo = await gamePhotoData(Uint8List.sublistView(bytes));
      expect(photo, startsWith('data:image/png;base64,'));
      final codec = await ui.instantiateImageCodec(
        base64Decode(photo.split(',').last),
      );
      final frame = await codec.getNextFrame();
      expect(frame.image.height, 160);
      expect(frame.image.width, lessThan(160));
      frame.image.dispose();
      codec.dispose();
    },
  );
}

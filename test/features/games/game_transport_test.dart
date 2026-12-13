import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_base/features/games/game_transport.dart';
import 'package:flutter_base/features/games/game_room.dart';
import 'package:flutter_base/utils/WebSocketManager.dart';
import 'package:flutter_base/core/config/refresh_intervals.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('only background polling is throttled during online play', (
    tester,
  ) async {
    var count = 0;
    final timer = RefreshIntervals.background(
      const Duration(seconds: 1),
      (_) => count++,
    );
    RefreshIntervals.playingOnline = true;
    await tester.pump(const Duration(seconds: 6));
    expect(count, 2);
    RefreshIntervals.playingOnline = false;
    await tester.pump(const Duration(seconds: 2));
    expect(count, 4);
    timer.cancel();
  });
  test(
    'dedicated game socket authenticates once, never passes grants to chat, falls back after stop',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final sockets = <WebSocket>[],
          paths = <String>[],
          chatEvents = <String>[];
      final chat = WebSocketManager()..reset();
      final games = GameTransport.current;
      addTearDown(() async {
        games.stop();
        chat.reset();
        for (final ws in sockets) {
          await ws.close();
        }
        await server.close(force: true);
      });
      server.listen((req) async {
        final ws = await WebSocketTransformer.upgrade(req);
        sockets.add(ws);
        ws.listen((raw) {
          final q = jsonDecode(raw);
          void reply(Map e) => ws.add(jsonEncode(e));
          switch (q['type']) {
            case 'gameGrant':
              reply({'type': 'gameGrant', 'id': q['id'], 'grant': 'sample'});
              break;
            case 'gameBind':
              expect(req.uri.query, isEmpty);
              expect(q['grant'], 'sample');
              expect(q['user'], 'alice');
              reply({'type': 'gameBound'});
              break;
            case 'gameRoom':
              paths.add(req.uri.path);
              reply({
                'type': 'gameReply',
                'requestId': q['requestId'],
                'room': {'roomId': 'test'},
              });
              break;
          }
        });
      });
      chat.addMessageListener((e) => chatEvents.add(e['type']));
      await chat.connect(
        'ws://127.0.0.1:${server.port}/api/chat?userName=alice',
      );
      final ready = games.events.first;
      games.start('alice');
      await ready.timeout(const Duration(seconds: 4));
      await GameRoomClient.request('sync');
      expect(chatEvents, isEmpty);
      games.stop();
      await GameRoomClient.request('sync');
      expect(paths, ['/api/game', '/api/chat']);
    },
  );
}

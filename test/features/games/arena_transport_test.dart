import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_base/features/games/arena_frame_bridge.dart';
import 'package:flutter_base/features/games/game_room.dart';
import 'package:flutter_base/features/games/game_session.dart';
import 'package:flutter_base/utils/WebSocketManager.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'a slow WebView gets only the freshest frame including same-tick finish',
    () async {
      final first = Completer<void>();
      final seen = <GameData>[];
      final bridge = ArenaFrameBridge((frame) {
        seen.add(frame);
        return first.future;
      })..setEnabled(true);
      for (int tick = 1; tick <= 100; ++tick) {
        bridge.update({'tick': tick, 'winnerSeat': -2});
      }
      expect(seen.single['tick'], 1);
      bridge.update({'tick': 10});
      bridge.update({'tick': 100, 'winnerSeat': 1});
      bridge.update({'tick': 101, 'winnerSeat': -2});
      first.complete();
      await Future<void>.delayed(Duration.zero);
      expect(seen, [
        {'tick': 1, 'winnerSeat': -2},
        {'tick': 100, 'winnerSeat': 1},
      ]);
    },
  );

  test(
    'keep the latest compact frame while hidden, stop work on dispose',
    () async {
      final pending = Completer<void>();
      final seen = <GameData>[];
      final bridge = ArenaFrameBridge((frame) {
        seen.add(frame);
        return pending.future;
      });
      bridge.update({'tick': 2});
      expect(seen, isEmpty);
      bridge.setEnabled(true);
      bridge.setEnabled(false);
      final compact = {
        'tick': 15,
        'fightersV1': [
          [1, 265],
          [4, 735],
        ],
        'seat': 1,
      };
      bridge.update(compact);
      bridge.update({'tick': 12});
      pending.complete();
      await Future<void>.delayed(Duration.zero);
      expect(seen.single['tick'], 2);
      bridge.setEnabled(true);
      expect(seen.last, same(compact));
      bridge.update({'tick': 16});
      bridge.dispose();
      bridge.setEnabled(true);
      await Future<void>.delayed(Duration.zero);
      expect(seen, hasLength(2));
    },
  );

  test(
    'native evaluation failure does not stall delivery of the next frame',
    () async {
      final seen = <int>[];
      final bridge = ArenaFrameBridge((frame) async {
        seen.add(frame['tick']);
        if (seen.length == 1) throw StateError('detached');
      })..setEnabled(true);
      bridge.update({'tick': 1});
      bridge.update({'tick': 2});
      await Future<void>.delayed(Duration.zero);
      expect(seen, [1, 2]);
    },
  );

  test(
    'frame stream is exclusive and cancellable; ready and sync negotiate compact packets',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final socket = WebSocketManager()..reset();
      final room = GameRoom({
        'roomId': 'room',
        'game': 'arena',
        'revision': 1,
        'phase': 'waiting',
        'players': <GameData>[],
      });
      final peer = Completer<WebSocket>();
      final requests = <GameData>[];
      final ordinary = <String>[], frames = <int>[];
      final end = Completer<void>();
      final session = GameSession.current;
      addTearDown(() async {
        session.clear();
        socket.reset();
        if (peer.isCompleted) await (await peer.future).close();
        await server.close(force: true);
      });
      server.transform(WebSocketTransformer()).listen((ws) {
        peer.complete(ws);
        ws.listen((wire) {
          final body = jsonDecode(wire) as GameData;
          if (body['type'] != 'gameRoom') return;
          requests.add(body);
          ws.add(
            jsonEncode({
              'type': 'gameReply',
              'room': room.data,
              'requestId': body['requestId'],
            }),
          );
        });
      });
      await socket.connect('ws://127.0.0.1:${server.port}');
      final ws = await peer.future;
      final sub = socket.addArenaFrameListener((e) => frames.add(e['tick']));
      socket.addMessageListener((e) {
        ordinary.add(e['type']);
        if (e['type'] == 'gameUpdate') end.complete();
      });
      session.start(BuiltInGame.catalog['arena']!, joined: room);
      ws.add(jsonEncode({'type': 'arenaFrame', 'tick': 1}));
      ws.add(jsonEncode({'type': 'message'}));
      expect(await session.command('ready'), isTrue);
      expect(requests.map((e) => e['op']), ['sync', 'ready']);
      expect(
        requests.every((e) => e['arenaStream'] == 1 && e['rollback'] == 1),
        isTrue,
      );
      sub.cancel();
      ws.add(jsonEncode({'type': 'arenaFrame', 'tick': 2}));
      ws.add(jsonEncode({'type': 'gameUpdate'}));
      await end.future.timeout(const Duration(seconds: 2));
      expect(frames, [1]);
      expect(ordinary, containsAll(['message', 'gameReply', 'gameUpdate']));
      expect(ordinary, isNot(contains('arenaFrame')));
    },
  );
}

import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'package:flutter_base/features/games/game_stream_bridge.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'game stream binds remotely, guards the local origin and isolates rooms',
    () async {
      final remote = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final local = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final bridge = GameStreamBridge();
      final forwarded = <Map>[];
      local.listen(bridge.serve);
      remote.transform(WebSocketTransformer()).listen((socket) {
        socket.listen((raw) {
          final msg = jsonDecode(raw);
          forwarded.add(msg);
          socket.add(
            jsonEncode({
              'type': msg['type'] == 'gameBind' ? 'gameBound' : 'arenaFrame',
            }),
          );
        });
      });
      final url = bridge.prepare(local.port, {
        'url': 'ws://127.0.0.1:${remote.port}/api/game',
        'roomId': 'r',
        'bind': {'type': 'gameBind', 'grant': 'sample'},
      });
      final origin = {'Origin': 'http://127.0.0.1:${local.port}'};
      addTearDown(() async {
        bridge.clear();
        await remote.close(force: true);
        await local.close(force: true);
      });
      await expectLater(
        WebSocket.connect(url, headers: {'Origin': 'https://example.org'}),
        throwsA(isA<WebSocketException>()),
      );
      final socket = await WebSocket.connect(url, headers: origin);
      final incoming = StreamIterator(socket);
      expect(await incoming.moveNext(), true);
      expect(jsonDecode(incoming.current), {'type': 'gameBound'});
      await expectLater(
        WebSocket.connect(url, headers: origin),
        throwsA(isA<WebSocketException>()),
      );
      socket.add('{"type":"gameSignal","roomId":"other"}');
      socket.add('{"type":"chat","roomId":"r"}');
      socket.add('{"type":"arenaInput","roomId":"r","keys":2}');
      expect(await incoming.moveNext(), true);
      expect(jsonDecode(incoming.current)['type'], 'arenaFrame');
      expect(forwarded.map((m) => m['type']), ['gameBind', 'arenaInput']);
      await socket.close();
      await incoming.cancel();
    },
    timeout: const Timeout(Duration(seconds: 10)),
  );
}

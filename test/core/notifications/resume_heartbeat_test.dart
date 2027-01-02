import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_base/utils/WebSocketManager.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('前台恢复时已有连接立即补发心跳，不重复建立连接', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final manager = WebSocketManager()..reset();
    final sockets = <WebSocket>[];
    final first = Completer<void>();
    final resumed = Completer<void>();
    server.transform(WebSocketTransformer()).listen((socket) {
      sockets.add(socket);
      socket.listen((raw) {
        if (jsonDecode(raw)['type'] != 'ping') return;
        if (!first.isCompleted) {
          first.complete();
        } else if (!resumed.isCompleted) {
          resumed.complete();
        }
      });
    });
    try {
      await manager.connect(
        'ws://127.0.0.1:${server.port}',
        heartbeatInterval: const Duration(hours: 1),
      );
      await first.future.timeout(const Duration(seconds: 3));
      manager.resumeConnection();
      await resumed.future.timeout(const Duration(seconds: 3));
      expect(sockets, hasLength(1));
    } finally {
      manager.reset();
      for (final socket in sockets) {
        await socket.close();
      }
      await server.close(force: true);
    }
  });
}

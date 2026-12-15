import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_base/features/games/game_room.dart';
import 'package:flutter_base/features/games/game_session.dart';
import 'package:flutter_base/features/games/profile_game_watch.dart';
import 'package:flutter_base/features/privacy/application/privacy_settings_service.dart';
import 'package:flutter_base/utils/WebSocketManager.dart';
import 'package:flutter_base/utils/gloabl.dart';
import 'package:flutter_base/utils/storageUtil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final manager = WebSocketManager();
  final session = GameSession.current;
  final privacy = PrivacySettingsService.instance;
  late WebSocket peer;
  late StreamIterator<dynamic> incoming;
  late HttpServer server;

  Future<dynamic> next() async {
    expect(
      await incoming.moveNext().timeout(const Duration(seconds: 2)),
      isTrue,
    );
    return jsonDecode(incoming.current as String);
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await StorageUtil.init();
    GlobalUtil().userName = 'viewer';
    manager.reset();
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final connected = Completer<WebSocket>();
    server.listen(
      (request) async =>
          connected.complete(await WebSocketTransformer.upgrade(request)),
    );
    await manager.connect(
      'ws://127.0.0.1:${server.port}',
      maxReconnectAttempts: 0,
    );
    peer = await connected.future;
    incoming = StreamIterator(peer);
    expect(await next(), {'type': 'ping', 'userName': 'viewer'});
  });

  tearDown(() async {
    session.clear();
    await privacy.setEnabled(false);
    manager.reset();
    await incoming.cancel();
    await peer.close();
    await server.close(force: true);
    GlobalUtil().resetSessionState();
  });

  test(
    'only ready foreground games change the heartbeat, respecting privacy',
    () async {
      final arena = BuiltInGame.catalog['arena']!;
      session.start(arena, privateInvite: true);
      session.setVisible(true);
      session.runtime!.onReady!();
      session.clear();
      session.start(arena);
      session.setVisible(true);
      manager.send({'type': 'marker'});
      session.runtime!.onReady!();
      expect(await next(), {'type': 'marker'});
      const active = {
        'type': 'ping',
        'userName': 'viewer',
        'playingGame': 'arena',
      };
      const idle = {'type': 'ping', 'userName': 'viewer'};
      expect(await next(), active);
      session.setVisible(true);
      session.setForeground(false);
      expect(await next(), idle);
      session.setForeground(true);
      expect(await next(), active);
      session.setVisible(false);
      expect(await next(), idle);
      session.setVisible(true);
      expect(await next(), active);
      await privacy.setEnabled(true);
      expect(await next(), idle);
      session.clear();
    },
  );

  test(
    'watch refreshes the selected user only, clears stale status and cancels',
    () async {
      final states = StreamIterator(watchProfileGame('friend'));
      final first = states.moveNext();
      const request = {'type': 'watchProfileGame', 'target': 'friend'};
      expect(await next(), request);
      void send(String user, String game) => peer.add(
        jsonEncode({'type': 'profileGame', 'userName': user, 'gameId': game}),
      );
      send('other', 'gomoku');
      send('friend', 'mahjong');
      expect(await first, isTrue);
      expect(states.current, 'mahjong');
      peer.add(
        jsonEncode({'type': 'profileGameChanged', 'userName': 'friend'}),
      );
      expect(await next(), request);
      send('friend', 'not-in-catalog');
      expect(await states.moveNext(), isTrue);
      expect(states.current, '');
      await states.cancel();
      expect(await next(), {'type': 'watchProfileGame', 'target': ''});
    },
  );
}

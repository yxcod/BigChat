import 'dart:async';

import '../../utils/WebSocketManager.dart';
import 'game_room.dart';

/// Only the foreground profile subscribes. Changes trigger a fresh authorized
/// read, and a missed response cannot leave an active badge on screen forever.
Stream<String> watchProfileGame(String target) {
  final socket = WebSocketManager();
  late final StreamController<String> updates;
  WebSocketMessageSubscription? messages;
  WebSocketStatusSubscription? status;
  Timer? renew, expiry;

  void request() {
    if (socket.isConnected) {
      socket.send({'type': 'watchProfileGame', 'target': target});
    }
  }

  void show(String id) {
    expiry?.cancel();
    if (id.isNotEmpty) {
      expiry = Timer(const Duration(seconds: 30), () => updates.add(''));
    }
    updates.add(id);
  }

  void connect(WebSocketStatus state) {
    renew?.cancel();
    if (state != WebSocketStatus.connected) {
      show('');
      return;
    }
    request();
    renew = Timer.periodic(const Duration(seconds: 20), (_) => request());
  }

  updates = StreamController<String>(
    onListen: () {
      messages = socket.addMessageListener((event) {
        if (event is! Map || event['userName'] != target) return;
        if (event['type'] == 'profileGameChanged') {
          request();
        } else if (event['type'] == 'profileGame') {
          final id = event['gameId'];
          show(id is String && BuiltInGame.catalog.containsKey(id) ? id : '');
        }
      });
      status = socket.addStatusListener(connect);
      connect(socket.status);
    },
    onCancel: () {
      messages?.cancel();
      status?.cancel();
      renew?.cancel();
      expiry?.cancel();
      if (socket.isConnected) {
        socket.send({'type': 'watchProfileGame', 'target': ''});
      }
    },
  );
  return updates.stream.distinct();
}

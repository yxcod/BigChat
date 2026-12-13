import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_base/features/games/game_udp_channel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'UDP needs authenticated frames, rejects stale data and expires on loss',
    () async {
      final server = await RawDatagramSocket.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      server.writeEventsEnabled = false;
      final random = Random.secure();
      final grant = List.generate(32, (_) => random.nextInt(26) + 65);
      List<int> mac(List<int> key, List<int> message) =>
          Hmac(sha256, key).convert(message).bytes.take(16).toList();
      final key = mac(grant, utf8.encode('game-udp-v1/key/r'));
      final id = mac(grant, utf8.encode('game-udp-v1/id/r'));
      final first = Completer<void>(),
          received = Completer<void>(),
          expired = Completer<void>();
      final frames = <String>[];
      final client = GameUdpChannel(
        host: '127.0.0.1',
        port: server.port,
        room: 'r',
        grant: ascii.decode(grant),
        onFrame: (f) {
          frames.add(f);
          if (!first.isCompleted) first.complete();
        },
        onStatus: (ms) {
          if (ms == null && !expired.isCompleted) expired.complete();
        },
      );
      addTearDown(() {
        client.close();
        server.close();
      });
      final input = {
        'type': 'arenaInput',
        'roomId': 'r',
        'keys': 8,
        'at': 2,
        'seq': 3,
      };
      int counter = 0;
      final nonce = List.filled(8, 42);
      server.listen((event) {
        if (event != RawSocketEvent.read) return;
        final packet = server.receive()!;
        final bytes = packet.data;
        final prefix = bytes.sublist(0, bytes.length - 16);
        expect(bytes.sublist(0, 16), id);
        expect(bytes.sublist(prefix.length), mac(key, prefix));
        if (bytes[20] == 73) {
          expect(ByteData.sublistView(bytes).getUint32(21), 3);
          received.complete();
          return;
        }
        void reply(List<int> body, {bool corrupt = false}) {
          final raw = [...id, 0, 0, 0, ++counter, ...body];
          server.send(
            Uint8List.fromList([...raw, ...mac(corrupt ? grant : key, raw)]),
            packet.address,
            packet.port,
          );
        }

        reply([65, ...bytes.sublist(16, 20), ...nonce]);
        if (counter != 2) return;
        expect(bytes.sublist(21, 29), nonce);
        expect(client.active, false);
        List<int> frame(String room) => [
          70,
          ...utf8.encode(
            jsonEncode({
              'type': 'arenaFrame',
              'roomId': room,
              'state': {'tick': 1},
            }),
          ),
        ];
        reply(frame('r'), corrupt: true);
        reply(frame('x'));
        reply(frame('r'));
        counter--;
        reply(frame('r'));
      });
      expect(client.sendInput(input), false);
      await client.start();
      await first.future;
      expect(client.sendInput({...input, 'roomId': 'other'}), false);
      expect(client.sendInput(input), true);
      await received.future;
      await expired.future;
      expect(frames, hasLength(1));
      expect(client.sendInput(input), false);
    },
    timeout: const Timeout(Duration(seconds: 6)),
  );
}

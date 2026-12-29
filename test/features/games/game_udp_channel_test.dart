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
    'settled UDP gaps count both channels, duplicates and late arrivals once',
    () {
      final window = GameDownlinkWindow();
      for (var n = 1; n <= 20; n++) {
        if (n != 4 && n != 9) window.add(n, n * 20);
      }
      expect(window.percent(400), isNull);
      window.add(4, 420);
      window.add(4, 430);
      expect(window.percent(900), 5);
      window.add(9, 950);
      expect(window.percent(950), 0);
      window.add(21, 12000);
      expect(window.percent(12000), isNull);
    },
  );
  for (final (batch, loopback) in [
    (false, InternetAddress.loopbackIPv4),
    (true, InternetAddress.loopbackIPv4),
    (true, InternetAddress.loopbackIPv6),
  ]) {
    test(
      '${loopback.address} batch=$batch UDP needs authenticated frames, rejects stale data and expires on loss',
      () async {
        final server = await RawDatagramSocket.bind(loopback, 0);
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
          host: loopback.address,
          port: server.port,
          room: 'r',
          redundantInputs: batch,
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
        final sizes = <int>[];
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
            sizes.add(bytes.length);
            final view = ByteData.sublistView(bytes);
            for (var i = 0; i < (bytes.length - 37) ~/ 12; i++) {
              expect(view.getUint32(21 + 12 * i), 3 + i);
            }
            if (!batch || sizes.length == 4) received.complete();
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
        if (batch) {
          expect(client.sendInput({...input, 'seq': 4, 'keys': 16}), true);
          expect(client.sendInput({...input, 'seq': 5, 'keys': 0}), true);
        }
        await received.future;
        expect(sizes, batch ? [49, 61, 73, 73] : [49]);
        await expired.future;
        expect(frames, hasLength(1));
        expect(client.sendInput(input), false);
      },
      timeout: const Timeout(Duration(seconds: 6)),
    );
  }
  test(
    'late authenticated pongs survive newer snapshots without accepting duplicate packets',
    () async {
      final server = await RawDatagramSocket.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      server.writeEventsEnabled = false;
      final grant = List.generate(32, (i) => i + 65);
      List<int> mac(List<int> key, List<int> data) =>
          Hmac(sha256, key).convert(data).bytes.take(16).toList();
      final key = mac(grant, utf8.encode('game-udp-v1/key/r'));
      final id = mac(grant, utf8.encode('game-udp-v1/id/r'));
      final completed = Completer<void>();
      final ticks = <int>[];
      final client = GameUdpChannel(
        host: '127.0.0.1',
        port: server.port,
        room: 'r',
        grant: ascii.decode(grant),
        onFrame: (raw) => ticks.add(jsonDecode(raw)['state']['tick']),
        onStatus: (rtt) {
          if (rtt != null && ticks.isNotEmpty) completed.complete();
        },
      );
      addTearDown(() {
        client.close();
        server.close();
      });
      var probes = 0;
      server.listen((event) {
        if (event != RawSocketEvent.read) return;
        final d = server.receive()!;
        void send(int n, List<int> body) {
          final raw = [...id, 0, 0, 0, n, ...body];
          server.send(
            Uint8List.fromList([...raw, ...mac(key, raw)]),
            d.address,
            d.port,
          );
        }

        final pong = [65, ...d.data.sublist(16, 20), ...List.filled(8, 23)];
        if (++probes == 1) {
          send(1, pong);
        } else if (probes == 2) {
          final frame = [
            70,
            ...utf8.encode(
              '{"type":"arenaFrame","roomId":"r","state":{"tick":12}}',
            ),
          ];
          send(3, frame);
          send(2, pong);
          send(2, pong);
          send(3, frame);
        }
      });
      await client.start();
      await completed.future.timeout(const Duration(seconds: 2));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(ticks, [12]);
      expect(client.active, isTrue);
    },
  );
}

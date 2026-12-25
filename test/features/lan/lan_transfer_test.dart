import 'dart:async';
import 'dart:io';
import 'package:flutter_base/features/lan/lan_transfer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:crypto/crypto.dart';

void main() {
  test('only LAN addresses and safe file names', () {
    for (final ip in [
      '127.0.0.1',
      '172.32.0.1',
      '8.8.8.8',
      '169.254.1.1',
      '::1',
    ]) {
      expect(privateAddress(InternetAddress(ip)), false);
    }
    for (final n in ['..', '../test', 'a\\b', 'a\n']) {
      expect(() => Offer(n, 1, 0).validate(), throwsFormatException);
    }
  });
  for (final reject in [false, true]) {
    test('TLS file transfer reject=$reject', () async {
      final dir = await Directory.systemTemp.createTemp();
      final a = LanTransfer('a', 'b'), b = LanTransfer('b', 'a', seconds: 10);
      addTearDown(() async {
        a.close();
        b.close();
        await dir.delete(recursive: true);
      });
      final src = await File(
        '${dir.path}/a',
      ).writeAsBytes(List.generate(3000000, (i) => i % 251));
      final dst = File('${dir.path}/b');
      final ready = Completer<int>();
      String? rx, tx;
      bool saved = false;
      final r = b
          .receive(
            dst,
            (code, o) async {
              rx = code;
              return !reject;
            },
            (_, _) {},
            (s) => ready.complete(int.parse(s.split(':').last)),
            (o) async {
              saved = true;
            },
            loopbackTest: true,
          )
          .whenComplete(b.close);
      final rcheck = reject
          ? expectLater(r, throwsA(isA<SocketException>()))
          : expectLater(r, completion(isA<Offer>()));
      final port = await ready.future.timeout(const Duration(seconds: 5));
      final s = a.send(
        src,
        '照片.png',
        (InternetAddress.loopbackIPv4, port),
        (code, o) async {
          tx = code;
          return true;
        },
        (_, _) {},
        loopbackTest: true,
      );
      if (reject) {
        await expectLater(s, throwsA(anything));
        expect(await dst.exists(), false);
      } else {
        expect((await s).seconds, 10);
        expect(tx, rx);
        expect(
          await sha256.bind(dst.openRead()).first,
          await sha256.bind(src.openRead()).first,
        );
      }
      await rcheck;
      expect(saved, !reject);
    });
  }
}

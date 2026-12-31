import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_base/features/drive/vault_crypto.dart';
import 'package:cryptography/cryptography.dart';

void main() {
  test('OpenSSL 加密块与手机互通，单字节损坏拒绝解密', () async {
    const fixture =
        'd18601c15d9447ae0b7350b00db5fb88fad248138f668b0a9f6005125418c9ec89';
    final ct = Uint8List.fromList([
      for (int i = 0; i < fixture.length; i += 2)
        int.parse(fixture.substring(i, i + 2), radix: 16),
    ]);
    final key = List.filled(32, 120);
    expect(utf8.decode(await VaultCrypto.decryptRange(key, ct, 5, 0)), 'video');
    ct[14] ^= 1;
    await expectLater(
      VaultCrypto.decryptRange(key, ct, 5, 0),
      throwsA(isA<SecretBoxAuthenticationError>()),
    );
  });
  test('按位置认证多块、随机访问与恢复密钥', () async {
    final key = VaultCrypto.random(), backup = VaultCrypto.random();
    final wrapped = await VaultCrypto.wrap(backup, key, 'recovery:A');
    expect(await VaultCrypto.unwrap(backup, wrapped, 'recovery:A'), key);
    await expectLater(
      VaultCrypto.unwrap(backup, wrapped, 'recovery:B'),
      throwsA(isA<SecretBoxAuthenticationError>()),
    );
    const n = 65536;
    final a = await VaultCrypto.seal(key, List.filled(n, 42), 'QXD1:65539:0');
    final b = await VaultCrypto.seal(key, [1, 2, 3], 'QXD1:65539:1');
    final all = Uint8List.fromList([...a, ...b]);
    expect(all.length, VaultCrypto.physical(n + 3));
    expect((await VaultCrypto.decryptRange(key, all, n + 3, 0)).length, n + 3);
    expect(await VaultCrypto.decryptRange(key, b, n + 3, n), [1, 2, 3]);
    await expectLater(
      VaultCrypto.open(key, b, 'QXD1:65539:0'),
      throwsA(isA<SecretBoxAuthenticationError>()),
    );
  });
}

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'package:crypto/crypto.dart' as crypto;

/// The same wire record as DriveCrypto.h. 12-byte random IV, ciphertext, tag.
class VaultCrypto {
  static const block = 65536;
  static final _aes = AesGcm.with256bits();
  static int physical(int n) => n + ((n + block - 1) ~/ block) * 28;
  static String hex(List<int> data) =>
      data.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  static Uint8List parse(String s) {
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(s)) throw const FormatException();
    return Uint8List.fromList([
      for (int i = 0; i < 64; i += 2)
        int.parse(s.substring(i, i + 2), radix: 16),
    ]);
  }

  static Uint8List random() {
    final rng = Random.secure();
    return Uint8List.fromList(List.generate(32, (_) => rng.nextInt(256)));
  }

  static String proof(List<int> key) => crypto.Hmac(
    crypto.sha256,
    key,
  ).convert(utf8.encode('vault-proof-v1')).toString();
  static Future<Uint8List> seal(
    List<int> key,
    List<int> data,
    String label,
  ) async => (await _aes.encrypt(
    data,
    secretKey: SecretKey(key),
    aad: utf8.encode(label),
  )).concatenation();
  static Future<Uint8List> open(
    List<int> key,
    List<int> data,
    String label,
  ) async => Uint8List.fromList(
    await _aes.decrypt(
      SecretBox.fromConcatenation(data, nonceLength: 12, macLength: 16),
      secretKey: SecretKey(key),
      aad: utf8.encode(label),
    ),
  );
  static Future<String> wrap(
    List<int> key,
    List<int> data,
    String label,
  ) async => base64Encode(await seal(key, data, label));
  static Future<Uint8List> unwrap(List<int> key, String data, String label) =>
      open(key, base64Decode(data), label);
  static Future<Uint8List> derive(String pin, String salt) async {
    final k = await Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: 600000,
      bits: 256,
    ).deriveKeyFromPassword(password: pin, nonce: utf8.encode(salt));
    return Uint8List.fromList(await k.extractBytes());
  }

  static Future<Uint8List> decryptRange(
    List<int> key,
    Uint8List raw,
    int total,
    int offset,
  ) async {
    final result = BytesBuilder(copy: false);
    for (var i = 0; i < raw.length; i += block + 28) {
      final n = min(block, total - offset);
      if (n <= 0 || offset % block != 0) throw const FormatException();
      result.add(
        await open(
          key,
          Uint8List.sublistView(raw, i, i + n + 28),
          'QXD1:$total:${offset ~/ block}',
        ),
      );
      offset += n;
    }
    return result.takeBytes();
  }
}

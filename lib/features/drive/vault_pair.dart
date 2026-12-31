part of 'drive.dart';

// Public QR data only. Both devices authenticate the transcript by comparing
// the same short code. The server relays only the wrapped master key.
class _Pair {
  final String id;
  final secure.KeyPair local;
  final String public;
  _Pair(this.id, this.local, this.public);
  static Future<_Pair> create(String id) async {
    final key = await secure.X25519().newKeyPair();
    return _Pair(
      id,
      key,
      VaultCrypto.hex((await key.extractPublicKey()).bytes),
    );
  }

  Future<(Uint8List, String)> agree(String remote, String owner) async {
    final secret = await secure.X25519().sharedSecretKey(
      keyPair: local,
      remotePublicKey: secure.SimplePublicKey(
        VaultCrypto.parse(remote),
        type: secure.KeyPairType.x25519,
      ),
    );
    if ((await secret.extractBytes()).every((b) => b == 0)) {
      throw const FormatException();
    }
    final pubs = [public, remote]..sort();
    final key = await secure.Hkdf(hmac: secure.Hmac.sha256(), outputLength: 32)
        .deriveKey(
          secretKey: secret,
          nonce: VaultCrypto.parse(id),
          info: utf8.encode('QX1:$owner:${pubs.join()}'),
        );
    final bytes = Uint8List.fromList(await key.extractBytes());
    final code =
        (int.parse(
                  hashKey('compare:${VaultCrypto.hex(bytes)}').substring(0, 12),
                  radix: 16,
                ) %
                1000000)
            .toString()
            .padLeft(6, '0');
    return (bytes, code);
  }
}

Future<void> _offer(_VaultState state) async {
  final pair = await _Pair.create(DriveQueue.requestId());
  Future<Data> step(String name, [Data args = const {}]) =>
      state.request('Pair', {'pair': pair.id, 'step': name, ...args});
  await step('begin');
  if (!state.mounted || !state.current) return;
  final until = Stopwatch()..start();
  final remaining = ValueNotifier<int>(120);
  BuildContext? modal;
  bool ended = false, approved = false;
  final closed =
      showAppDialog<void>(
        context: state.context,
        builder: (c) {
          modal = c;
          return AppDialog(
            title: const Text('安全换机'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('请在新手机登录页输入同一账号和密码，点击「从旧设备安全换机」扫码。请勿转发二维码。'),
                gap,
                QrImageView(
                  data: 'qx-vault-v1:${pair.id}:${pair.public}',
                  size: 198,
                  backgroundColor: Colors.white,
                ),
                ValueListenableBuilder<int>(
                  valueListenable: remaining,
                  builder: (_, n, _) => Text('$n 秒后失效'),
                ),
              ],
            ),
            actions: [
              AppModalAction(
                onPressed: () => Navigator.pop(c),
                child: const Text('取消'),
              ),
            ],
          );
        },
      ).whenComplete(() {
        ended = true;
      });
  void dismiss() {
    final c = modal;
    if (!ended &&
        c != null &&
        c.mounted &&
        ModalRoute.of(c)?.isCurrent == true) {
      Navigator.pop(c);
    }
  }

  try {
    while (!ended && state.current && until.elapsed.inSeconds < 120) {
      await Future<void>.delayed(const Duration(seconds: 1));
      if (ended || !state.current) return;
      remaining.value = max(0, 120 - until.elapsed.inSeconds);
      final pub = (await step('poll'))['public'] as String;
      if (pub.isEmpty) continue;
      if (ended || !state.current) return;
      dismiss();
      await closed;
      final (key, code) = await pair.agree(pub, state.owner);
      if (!state.mounted ||
          !state.current ||
          !await confirm(
            state.context,
            '核对数字  $code',
            '仅当新手机也显示这六位数字时才允许迁移。授权后新手机将能访问全部保险箱文件。',
          )) {
        return;
      }
      if (!state.mounted || !state.current || until.elapsed.inSeconds >= 120) {
        throw const TransferFailure('二维码已失效');
      }
      final packet = await VaultCrypto.wrap(
        key,
        state.root!,
        'pair:${pair.id}',
      );
      await step('approve', {'public': pub, 'packet': packet});
      approved = true;
      if (state.current) state.message = '已授权，请在新设备完成设置后登录。';
      return;
    }
  } finally {
    dismiss();
    if (!approved && state.current) {
      await step('cancel');
    }
  }
}

Future<bool> receiveVault(
  BuildContext context,
  String owner,
  String password,
) async {
  bool scanned = false;
  final raw = await Navigator.push<String>(
    context,
    MaterialPageRoute(
      builder: (c) => JadeGlassPageScaffold(
        title: '扫描旧设备换机码',
        body: MobileScanner(
          onDetect: (result) {
            if (scanned || !c.mounted) return;
            for (final b in result.barcodes) {
              final s = b.rawValue ?? '';
              if (RegExp(
                r'^qx-vault-v1:[0-9a-f]{64}:[0-9a-f]{64}$',
              ).hasMatch(s)) {
                scanned = true;
                Navigator.pop(c, s);
                return;
              }
            }
          },
        ),
      ),
    ),
  );
  if (raw == null || !context.mounted) return false;
  final parts = raw.split(':');
  final pair = await _Pair.create(parts[1]);
  final (key, code) = await pair.agree(parts.last, owner);
  Future<Data> poll([Data args = const {}]) async {
    final response = await HttpUtil().post(
      '/api/user/login',
      data: {
        'userName': owner,
        'password': password,
        'vaultPair': true,
        'pair': pair.id,
        'public': pair.public,
        ...args,
      },
    );
    if (response.data['code'] != 100 || response.data['packet'] is! String) {
      throw const TransferFailure('账号验证失败或二维码已过期');
    }
    return Data.from(response.data);
  }

  if (!context.mounted) return false;
  BuildContext? modal;
  bool cancelled = false;
  final closed =
      showAppDialog<void>(
        context: context,
        builder: (c) {
          modal = c;
          return AppDialog(
            title: Text('核对数字  $code'),
            content: const Text('请核对旧设备显示的六位数字。若数字不同，请立即取消。'),
            actions: [
              AppModalAction(
                onPressed: () => Navigator.pop(c),
                child: const Text('取消'),
              ),
            ],
          );
        },
      ).whenComplete(() {
        cancelled = true;
      });
  void dismiss() {
    final c = modal;
    if (!cancelled &&
        c != null &&
        c.mounted &&
        ModalRoute.of(c)?.isCurrent == true) {
      Navigator.pop(c);
    }
  }

  try {
    final watch = Stopwatch()..start();
    while (context.mounted && !cancelled && watch.elapsed.inSeconds < 120) {
      final packet = (await poll())['packet'] as String;
      if (cancelled || !context.mounted) return false;
      if (packet.isEmpty) {
        await Future<void>.delayed(const Duration(seconds: 2));
        continue;
      }
      final root = await VaultCrypto.unwrap(key, packet, 'pair:${pair.id}');
      if (cancelled || !context.mounted) return false;
      dismiss();
      await closed;
      if (!context.mounted || !await _bindVault(context, owner, root)) {
        return false;
      }
      final device = DriveQueue.requestId();
      await _device.write(key: '${_slot(owner)}.device', value: device);
      await poll({
        'ack': true,
        'masterProof': VaultCrypto.proof(root),
        'device': device,
      });
      return true;
    }
    return false;
  } finally {
    dismiss();
  }
}

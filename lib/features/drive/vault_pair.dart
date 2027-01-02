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
          final p = JadeGlassPalette.of(c);
          return AppDialog(
            title: const Text('安全换机'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '请在新手机登录页输入同一账号和密码，点击「从旧设备安全换机」扫码。请勿转发二维码。',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: p.accentIcon.withValues(alpha: 0.28),
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: p.accentIcon.withValues(alpha: 0.14),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: QrImageView(
                    data: 'qx-vault-v1:${pair.id}:${pair.public}',
                    size: 192,
                    backgroundColor: Colors.white,
                  ),
                ),
                const SizedBox(height: 12),
                ValueListenableBuilder<int>(
                  valueListenable: remaining,
                  builder: (_, n, _) => Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: p.softChipBg,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: p.softChipBorder, width: 0.9),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.timer_outlined,
                          size: 14,
                          color: p.accentIcon,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          '$n 秒后失效',
                          style: TextStyle(
                            color: p.accentIcon,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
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
  final raw = await Navigator.push<String>(
    context,
    MaterialPageRoute(
      builder: (_) => const _VaultPairScannerPage(),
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

class _VaultPairScannerPage extends StatefulWidget {
  const _VaultPairScannerPage();

  @override
  State<_VaultPairScannerPage> createState() => _VaultPairScannerPageState();
}

class _VaultPairScannerPageState extends State<_VaultPairScannerPage>
    with SingleTickerProviderStateMixin {
  final MobileScannerController _scannerController = MobileScannerController();
  late final AnimationController _laser = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );
  bool _scanned = false;
  bool _torchOn = false;

  bool get _allowMotion {
    if (!AppEffectsController.instance.enabled) return false;
    try {
      if (Platform.environment['FLUTTER_TEST'] == 'true') return false;
    } catch (_) {}
    return !MediaQuery.disableAnimationsOf(context);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_allowMotion && !_laser.isAnimating) {
      _laser.repeat(reverse: true);
    } else if (!_allowMotion && _laser.isAnimating) {
      _laser.stop();
    }
  }

  @override
  void dispose() {
    _laser.dispose();
    _scannerController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = JadeGlassPalette.of(context);
    final accent = ShopSkin.of(context).spec.accent(true);
    return Scaffold(
      backgroundColor: const Color(0xFF070B14),
      body: Stack(
        children: [
          Positioned.fill(
            child: MobileScanner(
              controller: _scannerController,
              onDetect: (result) {
                if (_scanned || !mounted) return;
                for (final b in result.barcodes) {
                  final s = b.rawValue ?? '';
                  if (RegExp(
                    r'^qx-vault-v1:[0-9a-f]{64}:[0-9a-f]{64}$',
                  ).hasMatch(s)) {
                    _scanned = true;
                    Navigator.pop(context, s);
                    return;
                  }
                }
              },
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final boxSize = (constraints.maxWidth * 0.64).clamp(
                    210.0,
                    264.0,
                  );
                  final left = (constraints.maxWidth - boxSize) / 2;
                  final top = (constraints.maxHeight - boxSize) * 0.38;
                  final rect = Rect.fromLTWH(left, top, boxSize, boxSize);
                  return Stack(
                    children: [
                      CustomPaint(
                        size: Size(constraints.maxWidth, constraints.maxHeight),
                        painter: _VaultScannerMaskPainter(
                          window: rect,
                          accent: accent,
                        ),
                      ),
                      Positioned.fromRect(
                        rect: rect,
                        child: AnimatedBuilder(
                          animation: _laser,
                          builder: (_, _) {
                            final y = 16 + _laser.value * (boxSize - 36);
                            return Stack(
                              children: [
                                Positioned(
                                  left: 14,
                                  right: 14,
                                  top: y,
                                  child: Container(
                                    height: 3,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(999),
                                      gradient: LinearGradient(
                                        colors: [
                                          accent.withValues(alpha: 0.0),
                                          accent,
                                          Colors.white.withValues(alpha: 0.9),
                                          accent,
                                          accent.withValues(alpha: 0.0),
                                        ],
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: accent.withValues(alpha: 0.65),
                                          blurRadius: 14,
                                          spreadRadius: 2,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                      Positioned(
                        left: 24,
                        right: 24,
                        top: rect.bottom + 22,
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 15,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.48),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.18),
                              ),
                            ),
                            child: const Text(
                              '请将旧设备上的保险箱换机码放入框内',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                child: Row(
                  children: [
                    _scannerCircleButton(
                      icon: Icons.arrow_back_ios_new_rounded,
                      onTap: () => Navigator.pop(context),
                    ),
                    const Expanded(
                      child: Text(
                        '扫描旧设备换机码',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    _scannerCircleButton(
                      icon: _torchOn
                          ? Icons.flash_on_rounded
                          : Icons.flash_off_rounded,
                      color: _torchOn ? p.accentIcon : Colors.white,
                      onTap: () async {
                        await _scannerController.toggleTorch();
                        if (mounted) setState(() => _torchOn = !_torchOn);
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _scannerCircleButton({
    required IconData icon,
    required VoidCallback onTap,
    Color color = Colors.white,
  }) {
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withValues(alpha: 0.24)),
      ),
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Icon(icon, size: 18, color: color),
        ),
      ),
    );
  }
}

class _VaultScannerMaskPainter extends CustomPainter {
  const _VaultScannerMaskPainter({required this.window, required this.accent});

  final Rect window;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final full = Path()..addRect(Offset.zero & size);
    final hole = Path()
      ..addRRect(RRect.fromRectAndRadius(window, const Radius.circular(24)));
    final mask = Path.combine(PathOperation.difference, full, hole);
    canvas.drawPath(
      mask,
      Paint()..color = const Color(0xFF050911).withValues(alpha: 0.56),
    );

    canvas.drawRRect(
      RRect.fromRectAndRadius(window, const Radius.circular(24)),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.16)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );

    const len = 26.0;
    const r = 20.0;
    final cornerPaint = Paint()
      ..color = accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;

    void drawCorner(Offset origin, double sx, double sy) {
      final path = Path()
        ..moveTo(origin.dx, origin.dy + sy * len)
        ..lineTo(origin.dx, origin.dy + sy * r)
        ..quadraticBezierTo(origin.dx, origin.dy, origin.dx + sx * r, origin.dy)
        ..lineTo(origin.dx + sx * len, origin.dy);
      canvas.drawPath(path, cornerPaint);
    }

    drawCorner(window.topLeft, 1, 1);
    drawCorner(window.topRight, -1, 1);
    drawCorner(window.bottomLeft, 1, -1);
    drawCorner(window.bottomRight, -1, -1);
  }

  @override
  bool shouldRepaint(covariant _VaultScannerMaskPainter oldDelegate) =>
      oldDelegate.window != window || oldDelegate.accent != accent;
}

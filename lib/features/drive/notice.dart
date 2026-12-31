part of 'drive.dart';

const _device = FlutterSecureStorage(
  iOptions: IOSOptions(
    accessibility: KeychainAccessibility.unlocked_this_device,
  ),
);
String driveNoticeKey(String owner) =>
    'drive.security.2026v1.${hashKey(_key(owner))}';

Future<bool> _readNotice(BuildContext context, String owner) async {
  final key = driveNoticeKey(owner);
  try {
    if (await _device.read(key: key) == 'ack') return true;
  } catch (_) {
    /* A missing device store must not bypass the notice. */
  }
  if (!context.mounted || owner != _me) return false;
  final accepted = await showAppDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _SecurityNotice(),
  );
  if (accepted != true || !context.mounted || owner != _me) return false;
  try {
    await _device.write(key: key, value: 'ack');
  } catch (_) {
    /* repeat next time */
  }
  return true;
}

class _SecurityNotice extends StatefulWidget {
  const _SecurityNotice();
  @override
  State<_SecurityNotice> createState() => _NoticeState();
}

class _NoticeState extends State<_SecurityNotice> with WidgetsBindingObserver {
  Timer? timer;
  int left = 10;
  bool active = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      active =
          (WidgetsBinding.instance.lifecycleState ??
              AppLifecycleState.resumed) ==
          AppLifecycleState.resumed;
      start();
    });
  }

  void start() {
    timer?.cancel();
    if (!active || left == 0) return;
    timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (ModalRoute.of(context)?.isCurrent != true) return;
      setState(() => left--);
      if (left == 0) t.cancel();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    active = state == AppLifecycleState.resumed;
    start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    child: AppDialog(
      title: const Text('私人云盘使用须知'),
      content: const AppGuide([
        (Icons.cloud_outlined, '普通云盘', '新版服务端加密保存文件，授权访问时解密。历史文件需完成迁移才受保护。'),
        (
          Icons.lock_outline,
          '隐私保险箱',
          '直接上传时在本机加密。快速移入不会清除历史备份或他人已保存的副本。移出后才能分享。',
        ),
        (
          Icons.key_rounded,
          '请单独保存恢复密钥',
          '换机前请用旧设备授权。若可用设备和恢复密钥都丢失，保险箱资料将无法找回，重置登录密码也无效。',
        ),
      ]),
      actions: [
        AppModalAction(
          key: const Key('drive_notice_ack'),
          onPressed: left == 0 ? () => Navigator.pop(context, true) : null,
          child: Text(left == 0 ? '我已了解' : '请阅读（$left秒）'),
        ),
      ],
    ),
  );
}

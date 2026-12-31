part of 'drive.dart';

const _device = FlutterSecureStorage(
  iOptions: IOSOptions(
    accessibility: KeychainAccessibility.unlocked_this_device,
  ),
);
// An acknowledgement of the original short notice does not cover this guide.
String driveNoticeKey(String owner) =>
    'drive.security.2027v2.${hashKey(_key(owner))}';

Future<bool> _readNotice(BuildContext context, String owner) async {
  final key = driveNoticeKey(owner);
  try {
    if (await _device.read(key: key) == 'ack') return true;
  } catch (_) {
    /* A missing device store must not bypass the notice. */
  }
  if (!context.mounted || owner != _me) return false;
  final accepted = await showAppSheet<bool>(
    context: context,
    dismissible: false,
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

const _guide = [
  (
    title: '加密传输',
    tagline: '安心存储，隐私由你掌控',
    seconds: 2,
    intro: '照片、影像和文件，记录着只属于你的生活。全信从传输、存储到访问，为这些珍贵的资料提供多重保护。',
    points: [
      (
        Icons.https_rounded,
        '传输全程加密',
        '上传、下载或在线查看文件时，全信使用 HTTPS 加密连接，保护手机与云端之间传输的数据。',
      ),
      (Icons.verified_user_rounded, '防范窃听与篡改', '加密连接可以降低传输中的内容被他人窃取、监听或篡改的风险。'),
    ],
    note: '进入云端后，文件还有一层独立的存储保护。',
  ),
  (
    title: '云端加密存储',
    tagline: '每份文件，都有独立的密钥',
    seconds: 2,
    intro: '普通云盘使用 AES-256-GCM 加密文件内容。即使有人直接拿到已加密的文件，缺少对应密钥也无法正常查看。',
    points: [
      (Icons.key_rounded, '独立密钥', '每个文件使用独立的文件密钥，以加密形式保存在服务器上。'),
      (Icons.fact_check_rounded, '完整性校验', '读取时会校验加密数据，检测内容是否遭到篡改。'),
      (
        Icons.verified_user_rounded,
        '验证后访问',
        '服务器确认你有权限后，才会解密普通云盘中的文件，供你预览或下载。',
      ),
    ],
    note: '历史文件在完成加密迁移后，才会获得相应的存储保护。',
  ),
  (
    title: '隐私保险箱',
    tagline: '私密资料，先在手机上加密',
    seconds: 3,
    intro: '私人照片、证件和重要文件，建议直接上传到隐私保险箱。文件内容和文件名会先在手机上加密，保险箱主密钥不会以明文上传。',
    points: [
      (
        Icons.enhanced_encryption_rounded,
        '由你掌握解密权限',
        '只要文件始终保留在保险箱内、密钥未泄露，即使是服务器管理人员，也无法仅凭服务器保存的加密数据还原直接上传的文件。',
      ),
      (
        Icons.fingerprint_rounded,
        '独立解锁',
        '单独设置保险箱密码。支持的手机还可以开启指纹或面容解锁。离开保险箱时自动锁定。',
      ),
      (
        Icons.drive_file_move_rounded,
        '批量移入与移出',
        '保险箱内禁止直接分享。需要分享时，请先移出保险箱。导出到手机的副本不再受保险箱保护。',
      ),
      (
        Icons.qr_code_scanner_rounded,
        '安全换机',
        '在旧手机的保险箱设置中选择「安全换机」，用新手机在登录页扫码并核对数字，也可以使用恢复密钥。',
      ),
    ],
    note: '快速移入无法清除过去的备份、缓存或他人已保存的副本。高度敏感的资料请直接上传到保险箱。',
  ),
  (
    title: '恢复密钥与重要提醒',
    tagline: '请为自己留一份安全的备份',
    seconds: 3,
    intro: '恢复密钥是重新打开保险箱的重要凭证。手机遗失、损坏、卸载应用或清除应用数据后，你可能需要它才能再次访问资料。',
    points: [
      (
        Icons.bookmark_added_rounded,
        '单独保管',
        '创建后及时备份，保存在可信的密码管理工具或安全的离线位置。不要只存放在保险箱内。重要资料也请独立备份。',
      ),
      (
        Icons.person_off_rounded,
        '不要向任何人透露',
        '请勿把完整恢复密钥发给任何人，包括自称客服的人。怀疑泄露时，请在保险箱安全管理中重新生成并备份新密钥。',
      ),
      (
        Icons.phonelink_lock_rounded,
        '先换机，再清理',
        '优先使用旧设备授权。确认新手机能够打开保险箱中的文件后，再清除旧设备的数据。',
      ),
    ],
    note: '如果所有可用的授权设备和恢复密钥都丢失，保险箱资料可能永久无法找回。重置登录密码或联系全信客服也无法替你解密。',
  ),
];

Future<void> _showDriveGuide(BuildContext context) => showAppSheet<void>(
  context: context,
  builder: (sheet) => AppSheet(
    title: const Text('云盘安全手册'),
    list: SliverList.separated(
      itemCount: _guide.length,
      itemBuilder: (_, i) => _GuideCard(i),
      separatorBuilder: (_, _) => const SizedBox(height: 18),
    ),
    actions: [
      AppModalAction(
        onPressed: () => Navigator.pop(sheet),
        child: const Text('知道了'),
      ),
    ],
  ),
);

class _SecurityNotice extends StatefulWidget {
  const _SecurityNotice();
  @override
  State<_SecurityNotice> createState() => _NoticeState();
}

class _NoticeState extends State<_SecurityNotice> with WidgetsBindingObserver {
  // Distribute the ten foreground seconds across the four separate cards.
  final remaining = [for (final card in _guide) card.seconds];
  Timer? timer;
  int index = 0;
  bool atEnd = false;
  bool get active =>
      (WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed) ==
          AppLifecycleState.resumed &&
      ModalRoute.of(context)?.isCurrent == true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => start());
  }

  void start() {
    timer?.cancel();
    if (!mounted || remaining[index] == 0) return;
    timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!active) return;
      setState(() => remaining[index]--);
      if (remaining[index] == 0) t.cancel();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      start();
    } else {
      timer?.cancel();
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void turn(int next) {
    timer?.cancel();
    setState(() {
      index = next;
      atEnd = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => start());
  }

  @override
  Widget build(BuildContext context) {
    final page = index;
    final last = page == _guide.length - 1;
    final seconds = remaining[page];
    final ready = atEnd && seconds == 0;
    final palette = JadeGlassPalette.of(context);
    final accent = palette.accentIcon;
    return PopScope(
      canPop: false,
      child: NotificationListener<Notification>(
        onNotification: (event) {
          final metrics = switch (event) {
            ScrollMetricsNotification(depth: 0, metrics: final m) => m,
            ScrollNotification(depth: 0, metrics: final m) => m,
            _ => null,
          };
          // A short card already fits. For a long card, wait for its last line.
          if (!atEnd &&
              metrics != null &&
              metrics.viewportDimension > 0 &&
              metrics.extentAfter <= 0.5) {
            final fits = metrics.maxScrollExtent <= 0.5;
            WidgetsBinding.instance.endOfFrame.then((_) {
              if (mounted && page == index && !atEnd && (fits || active)) {
                setState(() => atEnd = true);
              }
            });
          }
          return false;
        },
        child: AppSheet(
          key: ValueKey('drive_guide_$page'),
          title: Column(
            children: [
              Row(
                children: [
                  if (page > 0)
                    IconButton(
                      tooltip: '上一张',
                      onPressed: () => turn(page - 1),
                      icon: const Icon(
                        Icons.arrow_back_ios_new_rounded,
                        size: 18,
                      ),
                    ),
                  const Expanded(child: Text('云盘安全手册')),
                  Text(
                    '${page + 1} / ${_guide.length}',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: palette.textPrimary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                spacing: 6,
                children: [
                  for (int i = 0; i < _guide.length; i++)
                    Expanded(
                      child: Container(
                        height: 4,
                        decoration: BoxDecoration(
                          color: i <= page
                              ? accent
                              : accent.withValues(alpha: .16),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
          content: _GuideCard(page),
          actions: [
            AppModalAction(
              key: const Key('drive_notice_ack'),
              onPressed: !ready
                  ? null
                  : () {
                      if (!active || page != index || !atEnd) return;
                      if (last) {
                        Navigator.pop(context, true);
                      } else {
                        turn(page + 1);
                      }
                    },
              child: Text(
                !atEnd
                    ? seconds > 0
                          ? '请滑到底（$seconds 秒）'
                          : '请向下滑动读完本页'
                    : seconds > 0
                    ? '请阅读（$seconds 秒）'
                    : last
                    ? '我已阅读并了解'
                    : '已读，下一张',
                textAlign: TextAlign.center,
                style: ready
                    ? null
                    : TextStyle(
                        color: palette.textPrimary.withValues(alpha: .78),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GuideCard extends StatelessWidget {
  const _GuideCard(this.index);
  final int index;

  @override
  Widget build(BuildContext context) {
    final item = _guide[index];
    final p = JadeGlassPalette.of(context);
    final spec = ShopSkin.of(context).spec;
    final warning = index == _guide.length - 1;
    final dark = p.isDark;
    final accent = warning
        ? (dark ? const Color(0xFFFFC663) : const Color(0xFFC47708))
        : spec.accent(dark);
    final surface = Color.alphaBlend(p.glassCardBg, p.pageBg);
    final ink = p.textPrimary;
    final mark = Color.lerp(accent, ink, dark ? .14 : .38)!;
    final softInk = Color.lerp(ink, p.textSecondary, .42)!;
    final pad = MediaQuery.sizeOf(context).width < 360 ? 14.0 : 19.0;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(accent.withValues(alpha: .13), surface),
            surface,
            surface,
          ],
          stops: const [0, .42, 1],
        ),
        border: Border.all(color: accent.withValues(alpha: .23)),
        boxShadow: [
          BoxShadow(
            color: p.glassShadow.withValues(alpha: dark ? .18 : .06),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _GuideEmblem(index, accent, dark),
                size: const Size(double.infinity, 122),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(pad, 0, pad, pad),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    item.title,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 21,
                      height: 1.35,
                      fontWeight: FontWeight.w800,
                      color: ink,
                    ),
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  item.tagline,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: mark,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 16),
                Text(item.intro, style: TextStyle(color: ink)),
                for (final (icon, heading, body) in item.points) ...[
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: dark ? .16 : .10),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: Icon(icon, color: mark, size: 17),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              heading,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: ink,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              body,
                              style: TextStyle(color: softInk, fontSize: 14.5),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: warning ? .15 : .08),
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(
                      color: accent.withValues(alpha: warning ? .38 : .12),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (warning) ...[
                        Row(
                          children: [
                            Icon(
                              Icons.warning_amber_rounded,
                              color: mark,
                              size: 20,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                '请特别注意',
                                style: TextStyle(
                                  color: mark,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                      ],
                      Text(
                        item.note,
                        key: ValueKey('guide_end_$index'),
                        style: TextStyle(
                          color: warning ? ink : mark,
                          fontSize: 14,
                          fontWeight: warning
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

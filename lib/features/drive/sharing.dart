part of 'drive.dart';

const _prefix = '[全信云盘] ';
bool isDriveCard(String? text) =>
    text != null &&
    text.startsWith(_prefix) &&
    RegExp(r'^[a-f0-9]{32}$').hasMatch(text.substring(_prefix.length));

class DriveCard extends StatelessWidget {
  final String content;
  const DriveCard(this.content, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = JadeGlassPalette.of(context);
    final skin = ShopSkin.of(context);
    final accent = skin.spec.accent(p.isDark);
    final accentEnd = p.isDark
        ? skin.spec.accentEndDark
        : skin.spec.accentEndLight;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 268),
      child: JadeGlassCard(
        radius: 18,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () =>
                push(context, _Shared(content.substring(_prefix.length))),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [accent, accentEnd],
                      ),
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.35),
                        width: 0.9,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: accent.withValues(alpha: 0.28),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.cloud_done_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '全信云盘',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '加密分享文件 · 点击查看',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: p.accentIcon,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> shareFiles(
  BuildContext context,
  String owner,
  List<DriveItem> files,
) async {
  if (PrivacySettingsService.instance.enabled) {
    throw const TransferFailure('请先退出隐私模式再分享云盘文件');
  }
  final target = await pickDriveAudience(context);
  if (!context.mounted || target == null) return;
  int days = 7;
  bool copy = false;
  final ok = await showAppSheet<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AppSheet(
        title: Text('分享至${target.name}'),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: JadeGlassPalette.of(ctx).glassCardBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: JadeGlassPalette.of(ctx).glassCardBorder,
                  width: 0.9,
                ),
              ),
              child: Row(
                children: [
                  _driveIconBadge(
                    ctx,
                    files.length == 1
                        ? (symbols[files.first.type] ??
                              Icons.insert_drive_file_outlined)
                        : Icons.library_books_outlined,
                    size: 34,
                    iconSize: 17,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      files.length == 1
                          ? files.first.name
                          : '${files.length} 个文件，将逐条发送',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
            line('分享权限'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final yes in [false, true])
                  _drivePill(
                    ctx,
                    yes ? '允许转存' : '仅在线查看',
                    () => set(() => copy = yes),
                    icon: yes
                        ? Icons.cloud_download_outlined
                        : Icons.visibility_outlined,
                    selected: yes == copy,
                  ),
              ],
            ),
            line('有效期'),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                for (final d in [1, 7, 30, 0])
                  _drivePill(
                    ctx,
                    d == 0 ? '长期' : '$d 天',
                    () => set(() => days = d),
                    selected: days == d,
                  ),
              ],
            ),
            gap,
            Text(
              '${target.group ? '群成员可查看，包含后续入群成员。' : '仅指定好友可查看。'}${copy ? '撤回后，已转存的副本仍然保留。' : '不提供下载或转存入口。'}',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.5,
                color: JadeGlassPalette.of(ctx).textSecondary,
              ),
            ),
          ],
        ),
        actions: [
          AppModalAction(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确认分享'),
          ),
        ],
      ),
    ),
  );
  if (ok != true) return;
  int sent = 0;
  for (final f in files) {
    if (owner != _me || PrivacySettingsService.instance.enabled) {
      throw const TransferFailure('账号或隐私设置已改变，分享停止');
    }
    final data = await callDrive(owner, 'share', {
      'id': f.id,
      'scope': target.group ? 'group' : 'friend',
      'target': target.id,
      'days': days,
      'copy': copy,
    });
    try {
      if (_me != owner || PrivacySettingsService.instance.enabled) {
        throw StateError('session');
      }
      await sendConversationCard('$_prefix${data['token']}', target);
      sent++;
    } catch (_) {
      try {
        await callDrive(owner, 'revoke', {'token': data['token']});
      } catch (_) {
        throw const TransferFailure('分享结果未确认，请到「发出的」核对并撤回');
      }
      throw TransferFailure('已发送 $sent 项，本条发送未确认，已撤销权限');
    }
  }
  if (context.mounted) tip(context, '已分享给${target.name}');
}

class _Shared extends StatefulWidget {
  final String token;
  const _Shared(this.token);
  @override
  State<_Shared> createState() => _SharedState();
}

class _SharedState extends State<_Shared> {
  final owner = _me;
  Data? result;
  String? error;
  bool busy = false, kept = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      Data data;
      try {
        data = await callDrive(owner, 'view', {'token': widget.token});
      } on _DriveLocked {
        if (!mounted || !await _authorizeSave(context, owner)) {
          if (mounted) Navigator.maybePop(context);
          return;
        }
        data = await callDrive(owner, 'view', {'token': widget.token});
      }
      if (mounted) setState(() => result = data);
    } catch (e) {
      if (mounted) setState(() => error = errorText(e));
    }
  }

  Future<void> act(bool save) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      if (save && !await _authorizeSave(context, owner)) return;
      final data = await callDrive(owner, save ? 'save' : 'view', {
        'token': widget.token,
      });
      if (!mounted) return;
      if (save) {
        kept = true;
        tip(context, data['existing'] == true ? '文件已在你的云盘中' : '已转存到云盘根目录');
      } else {
        await viewFile(
          context,
          DriveItem(data['item']),
          token: widget.token,
          expires: data['share']['expires'],
        );
      }
    } catch (e) {
      if (mounted) tip(context, errorText(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext c) {
    final r = result;
    if (r == null) {
      return JadeGlassPageScaffold(
        title: '好友分享',
        body: Center(
          child: error == null
              ? const CircularProgressIndicator()
              : Text(error!),
        ),
      );
    }
    final f = DriveItem(r['item']), g = r['share'];
    return JadeGlassPageScaffold(
      title: '好友分享',
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          line('来自 ${g['owner']}'),
          JadeGlassCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: SizedBox(
                    height: 156,
                    width: double.infinity,
                    child: f.type == '照片' || f.type == '视频'
                        ? _Thumb(f, cover: true, token: widget.token)
                        : Container(
                            alignment: Alignment.center,
                            color: JadeGlassPalette.of(c).tealTileBg,
                            child: Icon(
                              symbols[f.type],
                              size: 68,
                              color: JadeGlassPalette.of(c).accentIcon,
                            ),
                          ),
                  ),
                ),
                gap,
                Text(
                  f.name,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
                gap,
                Text(
                  '${sizeText(f.bytes)} · ${g["expires"] == 0 ? "长期有效" : "有效至 ${date(g["expires"])}"}',
                ),
                gap,
                if (f.type != '其他')
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(double.infinity, 48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      onPressed: busy ? null : () => act(false),
                      icon: const Icon(Icons.visibility_outlined),
                      label: const Text('在线查看'),
                    ),
                  ),
                if (g['copy'] && g['owner'] != owner) ...[
                  const SizedBox(height: 10),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: ShopSkin.of(c).spec.balanceGradient,
                      ),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        shadowColor: Colors.transparent,
                        minimumSize: const Size(double.infinity, 48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      onPressed: busy || kept ? null : () => act(true),
                      icon: const Icon(Icons.cloud_done_outlined),
                      label: Text(kept ? '已转存' : '转存到我的云盘'),
                    ),
                  ),
                ],
                gap,
                Text(g['copy'] ? '转存的副本占用个人容量，分享失效后仍可使用。' : '仅限在线查看，不支持转存或下载。'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> viewFile(
  BuildContext c,
  DriveItem f, {
  String? token,
  int expires = 0,
  List<DriveItem>? photos,
}) async {
  final owner = _me, queue = DriveQueue.forOwner(_me);
  final stored = token == null
      ? queue.offline.where((x) => x.id == f.id).firstOrNull
      : null;
  File? local = stored == null ? null : await queue.file(stored);
  if (local != null &&
      (!await local.exists() || await local.length() != f.bytes)) {
    local = null;
  }
  if (!c.mounted || owner != _me) return;
  final url = f.url(token: token);
  switch (f.type) {
    case '视频':
      await push(
        c,
        AppVideoPlayerPage(
          source: local?.path ?? url,
          drive: true,
          shared: token != null,
          resumeId: f.id,
          isLocal: local != null,
          allowSave: false,
          fileName: f.name,
        ),
      );
    case '照片':
      await push(c, _Photos(photos ?? [f], f, token, queue));
    case '文档':
      await previewDocument(
        c,
        DocumentSource(
          name: f.name,
          account: owner,
          url: url,
          localPath: local?.path,
          size: f.bytes,
          viewOnly: token != null,
          expires: expires,
        ),
      );
    default:
      tip(c, token == null ? '该格式暂不支持预览，可在更多操作中下载' : '该格式暂不支持预览');
  }
}

class _Photos extends StatefulWidget {
  final List<DriveItem> items;
  final DriveItem first;
  final String? token;
  final DriveQueue queue;
  const _Photos(this.items, this.first, this.token, this.queue);
  @override
  State<_Photos> createState() => _PhotosState();
}

class _PhotosState extends State<_Photos> {
  late int i = max(0, widget.items.indexWhere((f) => widget.first.id == f.id));
  late final controller = PageController(initialPage: i);
  final loaded = <String, Future<ImageProvider>>{};
  final transient = <ImageProvider>[];
  Future<ImageProvider> photo(DriveItem f) async {
    if (widget.token == null) {
      final stored = widget.queue.offline
          .where((o) => o.id == f.id)
          .firstOrNull;
      if (stored != null) {
        final path = await widget.queue.file(stored);
        if (await path.exists()) return FileImage(path);
      }
    }
    if (_me != widget.queue.owner || f.bytes > 64 * 1024 * 1024) {
      throw const FormatException();
    }
    final url = f.url(token: widget.token);
    final provider = ResizeImage.resizeIfNeeded(
      2560,
      null,
      NetworkImage(AppConfig.requestUrl(url), headers: AppConfig.mediaHeaders(url)),
    );
    if (widget.token != null) transient.add(provider);
    return provider;
  }

  @override
  void dispose() {
    for (final p in transient) {
      p.evict();
    }
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) {
    final current = widget.items.isNotEmpty
        ? widget.items[i.clamp(0, widget.items.length - 1)]
        : widget.first;
    return Scaffold(
      backgroundColor: const Color(0xFF0A0D12),
      body: Stack(
        children: [
          Positioned.fill(
            child: PageView.builder(
              controller: controller,
              itemCount: widget.items.length,
              onPageChanged: (v) => setState(() => i = v),
              itemBuilder: (_, n) {
                final f = widget.items[n];
                const bad = Center(
                  child: Text(
                    '图片无法预览，请检查格式或大小',
                    style: TextStyle(color: Colors.white70),
                  ),
                );
                return FutureBuilder<ImageProvider>(
                  future: loaded.putIfAbsent(f.id, () => photo(f)),
                  builder: (_, s) => s.hasError
                      ? bad
                      : !s.hasData
                      ? const Center(
                          child: CircularProgressIndicator(color: Colors.white),
                        )
                      : InteractiveViewer(
                          maxScale: 6,
                          child: Center(
                            child: Image(
                              image: s.data!,
                              fit: BoxFit.contain,
                              errorBuilder: (_, _, _) => bad,
                              frameBuilder: (_, child, frame, _) => frame == null
                                  ? const Center(
                                      child: CircularProgressIndicator(
                                        color: Colors.white,
                                      ),
                                    )
                                  : child,
                            ),
                          ),
                        ),
                );
              },
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xB8000000), Color(0x00000000)],
                ),
              ),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                  child: Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.24),
                          ),
                        ),
                        child: IconButton(
                          padding: EdgeInsets.zero,
                          onPressed: () => Navigator.maybePop(c),
                          icon: const Icon(
                            Icons.arrow_back_ios_new_rounded,
                            size: 17,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.22),
                          ),
                        ),
                        child: Text(
                          '${i + 1} / ${widget.items.length}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const Spacer(),
                      const SizedBox(width: 38),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (current.name.trim().isNotEmpty)
            Positioned(
              left: 20,
              right: 20,
              bottom: 0,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.52),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.16),
                        ),
                      ),
                      child: Text(
                        current.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

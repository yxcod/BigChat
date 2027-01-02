part of 'square.dart';

const _unit = 384 * 1024;
const _videoMB = 150;
const _imageMB = 24;

int squarePartCount(int size, {required bool video}) {
  final limit = video ? _videoMB : _imageMB;
  if (size <= 0) throw '附件为空，请重新选择';
  if (size > limit * 1024 * 1024) {
    throw video ? '单个视频不能超过 $_videoMB MB' : '单张图片不能超过 $_imageMB MB';
  }
  return (size + _unit - 1) ~/ _unit;
}

Future<Sq> _upload(
  String path,
  bool video,
  String owner,
  void Function(double) progress,
) async {
  final file = File(path);
  if (!await file.exists()) throw '附件已失效，请重新选择';
  final size = await file.length();
  final parts = squarePartCount(size, video: video);
  final key = _nonce();
  final stream = await file.open();
  try {
    for (var i = 0; i < parts; i++) {
      if (owner != _me) throw '账号已切换';
      final data = await stream.read(_unit);
      await _api('upload', {
        'target': key,
        'part': i,
        'parts': parts,
        'type': video ? 'video' : 'image',
        'data': base64Encode(data),
      });
      progress((i + 1) / parts);
    }
  } finally {
    await stream.close();
  }
  return {'type': video ? 'video' : 'image', 'parts': parts, 'key': key};
}

Future<Uint8List> _bytes(int id, Sq media) async {
  final owner = _me;
  final buffer = BytesBuilder(copy: false);
  for (var i = 0; i < media['parts']; i++) {
    if (_me != owner) throw '账号已切换';
    final r = await _api('media', {
      'id': id,
      'target': media['key'],
      'part': i,
    });
    buffer.add(base64Decode(r['data']));
  }
  return buffer.takeBytes();
}

class _Attachment extends StatefulWidget {
  const _Attachment(this.id, this.data, {super.key, this.large = false});
  final int id;
  final Sq data;
  final bool large;
  @override
  State<_Attachment> createState() => _AttachmentState();
}

class _AttachmentState extends State<_Attachment> {
  late Future<Uint8List> bytes;
  bool get video => widget.data['type'] == 'video';
  @override
  void initState() {
    super.initState();
    if (!video) bytes = _bytes(widget.id, widget.data);
  }

  @override
  Widget build(BuildContext c) {
    final p = _p(c);
    if (!widget.large) {
      return InkWell(
        onTap: () => _open(
          c,
          JadeGlassPageScaffold(
            title: video ? '视频' : '图片',
            body: Center(
              child: _Attachment(widget.id, widget.data, large: true),
            ),
          ),
        ),
        child: video
            ? Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [p.jadeTileBg, p.tealTileBg, p.slateTileBg],
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.play_circle_fill_rounded,
                      size: 46,
                      color: _sqAccentFg(c),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '点击播放视频',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              )
            : content(c),
      );
    }
    if (video) return _Movie(widget.id, widget.data);
    return content(c);
  }

  Widget content(BuildContext c) => FutureBuilder<Uint8List>(
    future: bytes,
    builder: (c, s) {
      if (s.hasError) {
        return TextButton(
          onPressed: () =>
              setState(() => bytes = _bytes(widget.id, widget.data)),
          child: const Text('点击重试'),
        );
      }
      if (!s.hasData) return const Center(child: CircularProgressIndicator());
      final image = Image.memory(
        s.data!,
        cacheWidth: widget.large ? null : 720,
        fit: widget.large ? BoxFit.contain : BoxFit.cover,
        errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined),
      );
      return widget.large
          ? InteractiveViewer(maxScale: 6, child: image)
          : image;
    },
  );
}

class _Movie extends StatefulWidget {
  const _Movie(this.id, this.media);
  final int id;
  final Sq media;
  @override
  State<_Movie> createState() => _MovieState();
}

class _MovieState extends State<_Movie> {
  VideoPlayerController? player;
  File? file;
  double progress = 0;
  bool failed = false;
  @override
  void initState() {
    super.initState();
    start();
  }

  Future<void> start() async {
    final owner = _me;
    File? temp;
    try {
      final dir = await getTemporaryDirectory();
      if (!mounted) return;
      temp = File('${dir.path}/square-${_nonce()}.mp4');
      final sink = await temp.open(mode: FileMode.write);
      try {
        final count = widget.media['parts'] as int;
        for (var i = 0; i < count; i++) {
          if (!mounted || owner != _me) return;
          final chunk = await _api('media', {
            'id': widget.id,
            'target': widget.media['key'],
            'part': i,
          });
          if (!mounted || owner != _me) return;
          await sink.writeFrom(base64Decode(chunk['data']));
          if (mounted) setState(() => progress = (i + 1) / count);
        }
      } finally {
        await sink.close();
      }
      if (!mounted || owner != _me) return;
      final v = VideoPlayerController.file(temp);
      file = temp;
      temp = null;
      player = v;
      await v.initialize();
      if (!mounted) return;
      setState(() {});
      await v.play();
    } catch (_) {
      if (mounted) setState(() => failed = true);
    } finally {
      await _removeTemp(temp);
    }
  }

  static Future<void> _removeTemp(File? f) async {
    if (f == null) return;
    try {
      await f.delete();
    } on FileSystemException {
      // The platform may already have evicted the temporary file.
    }
  }

  @override
  void dispose() {
    player?.dispose().whenComplete(() => _removeTemp(file));
    super.dispose();
  }

  @override
  Widget build(BuildContext c) {
    final v = player;
    if (failed) {
      return _empty(
        c,
        '视频加载失败，请检查网络、剩余空间和格式',
        retry: () async {
          final old = player;
          final oldFile = file;
          setState(() {
            failed = false;
            progress = 0;
            player = null;
            file = null;
          });
          await old?.dispose();
          await _removeTemp(oldFile);
          if (mounted) await start();
        },
      );
    }
    if (v == null || !v.value.isInitialized) {
      return CircularProgressIndicator(
        value: progress > 0 && progress < 1 ? progress : null,
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: AspectRatio(
            aspectRatio: v.value.aspectRatio,
            child: VideoPlayer(v),
          ),
        ),
        VideoProgressIndicator(v, allowScrubbing: true),
        ValueListenableBuilder(
          valueListenable: v,
          builder: (_, value, _) => IconButton(
            onPressed: value.isPlaying ? v.pause : v.play,
            icon: Icon(value.isPlaying ? Icons.pause : Icons.play_arrow),
          ),
        ),
      ],
    );
  }
}

class SquareComposer extends StatefulWidget {
  const SquareComposer({
    super.key,
    this.edit,
    this.run,
    this.source,
    this.hub,
    this.tag,
    this.initial,
    this.paths = const [],
    this.video = false,
  });
  final Sq? edit, source, run;
  final Sq? hub;
  final String? tag, initial;
  final List<String> paths;
  final bool video;
  @override
  State<SquareComposer> createState() => _ComposerState();
}

class _ComposerState extends State<SquareComposer> {
  final owner = _me;
  final body = TextEditingController(),
      tags = TextEditingController(),
      city = TextEditingController(),
      options = TextEditingController(),
      mentions = TextEditingController();
  String get draft =>
      'square.v1.$owner.${widget.hub == null ? '' : 'hub.${widget.hub!['id']}.'}${widget.source?['id'] ?? 'new'}';
  final files = <Sq>[];
  late Sq? run = widget.run ?? widget.edit?['run'];
  Sq? hub;
  String format = '普通';
  List<String> topicList() => {
    ...split(tags.text),
    ...RegExp(r'#([^#@，,。！!？?、：:\s]+)').allMatches(body.text).map((m) => m[1]!),
  }.toList();

  Future<void> pickHub() async {
    try {
      final result = await _api('directory', {'onlyHubs': true});
      if (!mounted) return;
      final options = (result['rows'] as List)
          .cast<Sq>()
          .where(
            (e) =>
                _joined(e) &&
                e['state'] == 0 &&
                (e['staffOnly'] != true || _staff(e)),
          )
          .toList();
      final pickedHub = await showAppSheet<Object?>(
        context: context,
        builder: (s) {
          final sp = _p(s);
          final accent = _sqAccentFg(s);
          return AppSheet(
            title: Row(
              children: [
                _sqGlowSquircle(
                  icon: Icons.hub_rounded,
                  tint: const Color(0xFF8B5CF6),
                  tintEnd: const Color(0xFF6366F1),
                  size: 30,
                  iconSize: 16,
                  radius: 10,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    '发布到星圈',
                    style: TextStyle(
                      color: sp.textPrimary,
                      fontSize: 17.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                JadeGlassCircleButton(
                  icon: Icons.close_rounded,
                  size: 32,
                  iconSize: 17,
                  tooltip: '关闭',
                  onPressed: () => Navigator.pop(s),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => Navigator.pop(s, 'none'),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 11,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        color: hub == null
                            ? accent.withValues(alpha: sp.isDark ? 0.22 : 0.11)
                            : _sqFrostedFill(s),
                        border: Border.all(
                          color: hub == null ? accent : _sqFrostedBorder(s),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.public_rounded,
                            size: 19,
                            color: hub == null ? accent : sp.textSecondary,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '不关联星圈',
                              style: TextStyle(
                                color: sp.textPrimary,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (hub == null)
                            Icon(
                              Icons.check_circle_rounded,
                              size: 19,
                              color: accent,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                for (final h in options) ...[
                  const SizedBox(height: 8),
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(15),
                      onTap: () => Navigator.pop(s, h),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(15),
                          color: hub?['id'] == h['id']
                              ? accent.withValues(
                                  alpha: sp.isDark ? 0.22 : 0.11,
                                )
                              : _sqFrostedFill(s),
                          border: Border.all(
                            color: hub?['id'] == h['id']
                                ? accent
                                : _sqFrostedBorder(s),
                          ),
                        ),
                        child: Row(
                          children: [
                            _HubAvatar(hub: h, size: 36, radius: 11),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${h['name']} · #${h['id']}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: sp.textPrimary,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  if ((h['category'] ?? '') != '')
                                    Text(
                                      '${h['category']} · ${h['members'] ?? 0} 成员',
                                      style: TextStyle(
                                        color: sp.textSecondary,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            if (hub?['id'] == h['id'])
                              Icon(
                                Icons.check_circle_rounded,
                                size: 19,
                                color: accent,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      );
      if (!mounted || pickedHub == null) return;
      setState(() => hub = pickedHub is Sq ? pickedHub : null);
      save();
    } catch (e) {
      if (mounted) _toast(context, e);
    }
  }

  Future<void> pickTopic() async {
    try {
      final result = await _api('directory');
      if (!mounted) return;
      final topicList = (result['topics'] as List? ?? const []).cast<Sq>();
      final picked = await showAppSheet<String>(
        context: context,
        builder: (s) {
          final sp = _p(s);
          final accent = _sqAccentFg(s);
          final grad = _sqActionGradient(s);
          return AppSheet(
            title: Row(
              children: [
                _sqGlowSquircle(
                  icon: Icons.tag_rounded,
                  tint: grad.first,
                  tintEnd: grad.last,
                  size: 30,
                  iconSize: 16,
                  radius: 10,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    '选择话题',
                    style: TextStyle(
                      color: sp.textPrimary,
                      fontSize: 17.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                JadeGlassCircleButton(
                  icon: Icons.close_rounded,
                  size: 32,
                  iconSize: 17,
                  tooltip: '关闭',
                  onPressed: () => Navigator.pop(s),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => Navigator.pop(s, '新建话题'),
                    child: Ink(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 11,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        gradient: LinearGradient(colors: grad),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.add_circle_outline_rounded,
                            size: 17,
                            color: Colors.white,
                          ),
                          SizedBox(width: 6),
                          Text(
                            '新建话题',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (topicList.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final t in topicList)
                        _chip(
                          s,
                          '#${t['tag']}',
                          () => Navigator.pop(s, '#${t['tag']}'),
                          iconColor: accent,
                        ),
                    ],
                  ),
                ],
              ],
            ),
          );
        },
      );
      if (!mounted || picked == null) return;
      final tag = picked == '新建话题'
          ? await _prompt(context, '新建话题', hint: '请输入话题名称')
          : picked.substring(1);
      if (!mounted || tag == null || tag.isEmpty) return;
      setState(() {
        tags.text = {...split(tags.text), tag}.join(' ');
        if (body.text.endsWith('#')) {
          body.text = body.text.substring(0, body.text.length - 1);
        }
      });
      save();
    } catch (e) {
      if (mounted) _toast(context, e);
    }
  }

  Future<void> editMentions() async {
    final v = await _prompt(
      context,
      '提及全信账号',
      hint: '输入账号，多个用空格分隔（最多 8 位）',
      initial: mentions.text,
    );
    if (!mounted || v == null) return;
    setState(() => mentions.text = split(v).join(' '));
    save();
  }

  Future<void> editCity() async {
    final v = await _prompt(
      context,
      '公开城市（选填）',
      hint: '输入城市名称，留空清除',
      initial: city.text,
    );
    if (!mounted || v == null) return;
    setState(() => city.text = v.trim());
    save();
  }

  Future<void> pickRun() async {
    try {
      final result = await _api('lastRun');
      if (!mounted || files.isNotEmpty || busy) return;
      setState(() {
        run = result['run'];
        if (categories.contains('游戏')) category = '游戏';
      });
      save();
    } catch (e) {
      if (mounted) {
        _toast(context, e == '内容已删除或暂不可见' ? '暂无已同步的正式战绩' : e);
      }
    }
  }

  Future<void> openPermissionsSheet() async {
    await showAppSheet<void>(
      context: context,
      builder: (s) => StatefulBuilder(
        builder: (s, update) {
          final sp = _p(s);
          final grad = _sqActionGradient(s);
          Widget rowToggle(
            String title,
            String sub,
            IconData icon,
            Color tint,
            bool value,
            ValueChanged<bool> onChanged,
          ) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                _sqGlowSquircle(
                  icon: icon,
                  tint: tint,
                  size: 32,
                  iconSize: 16,
                  radius: 10,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: sp.textPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      Text(
                        sub,
                        style: TextStyle(
                          color: sp.textSecondary,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
                Transform.scale(
                  scale: 0.88,
                  child: Switch.adaptive(
                    activeThumbColor: grad.first,
                    value: value,
                    onChanged: (v) {
                      setState(() => onChanged(v));
                      update(() {});
                      save();
                    },
                  ),
                ),
              ],
            ),
          );

          return AppSheet(
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    '可见范围与互动权限',
                    style: TextStyle(
                      color: sp.textPrimary,
                      fontSize: 17.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                JadeGlassCircleButton(
                  icon: Icons.close_rounded,
                  size: 32,
                  iconSize: 17,
                  onPressed: () => Navigator.pop(s),
                ),
              ],
            ),
            content: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                color: _sqFrostedFill(s),
                border: Border.all(color: _sqFrostedBorder(s)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  rowToggle(
                    '仅关注者可见',
                    hub?['closed'] == true ? '开启后仅关注你的圈内成员可见' : '开启后仅关注你的用户可在广场看到本帖',
                    Icons.people_alt_rounded,
                    const Color(0xFF8B5CF6),
                    followers,
                    (v) => followers = v,
                  ),
                  Divider(
                    height: 1,
                    indent: 54,
                    endIndent: 12,
                    color: sp.divider,
                  ),
                  rowToggle(
                    '允许评论',
                    '关闭后其他用户将无法在楼内留言',
                    Icons.chat_bubble_rounded,
                    const Color(0xFF0EA5E9),
                    comments,
                    (v) => comments = v,
                  ),
                  if (hub?['closed'] != true) ...[
                    Divider(
                      height: 1,
                      indent: 54,
                      endIndent: 12,
                      color: sp.divider,
                    ),
                    rowToggle(
                      '允许转载',
                      '允许其他用户将你的帖子引用转载到广场',
                      Icons.repeat_rounded,
                      const Color(0xFF10B981),
                      share,
                      (v) => share = v,
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  String category = '';
  List<String> categories = [];
  int limit = 9, hours = 24;
  bool followers = false,
      comments = true,
      share = true,
      multi = false,
      poll = false,
      busy = false,
      done = false;
  double progress = 0;
  String nonce = _nonce();
  Timer? saver;
  bool get editing => widget.edit != null;
  @override
  void initState() {
    super.initState();
    Sq d = widget.edit ?? {};
    if (!editing && widget.initial == null) {
      try {
        d = jsonDecode(StorageUtil.getString(draft) ?? '{}');
      } catch (_) {}
    }
    hub =
        widget.hub ??
        (d['hub'] == null
            ? null
            : {
                'id': d['hub'],
                'name': d['hubName'] ?? '星圈',
                'closed': d['sealed'] == true,
              });
    format = d['format'] ?? '普通';
    body.text = widget.initial ?? d['body'] ?? '';
    tags.text = widget.tag ?? (d['tags'] ?? []).join(' ');
    city.text = d['city'] ?? '';
    mentions.text = (d['mentions'] ?? []).join(' ');
    options.text = (d['options'] ?? []).join('\n');
    poll = options.text.isNotEmpty;
    multi = d['multi'] == true;
    hours = d['hours'] ?? 24;
    followers = d['private'] == true;
    share = d['allowShare'] != false;
    comments = d['allowComment'] != false;
    category = d['category'] ?? (run != null ? '游戏' : hub?['category'] ?? '');
    if (!editing && widget.run == null && widget.initial == null) {
      run = d['draftRun'];
    }
    files.addAll((d['media'] as List? ?? []).cast<Sq>());
    for (final path in widget.paths) {
      files.add({'path': path, 'type': widget.video ? 'video' : 'image'});
    }
    nonce = d['draftNonce'] ?? nonce;
    for (final ctrl in [body, tags, city, options, mentions]) {
      ctrl.addListener(save);
    }
    body.addListener(_onBodyChanged);
    load();
  }

  void _onBodyChanged() {
    if (mounted) setState(() {});
  }

  Future<void> load() async {
    try {
      final s = await _api('init');
      if (!mounted) return;
      setState(() {
        categories = (s['categories'] as List).cast<String>();
        limit = s['images'];
        if (!categories.contains(category)) category = categories.first;
      });
    } catch (e) {
      if (mounted) _toast(context, e);
    }
  }

  List<String> split(String s) =>
      s.split(RegExp(r'[\s,#，@]+')).where((e) => e.isNotEmpty).toSet().toList();
  Sq data() => {
    if (run != null && !editing) 'runAt': run!['at'],
    'body': body.text.trim(),
    'category': category,
    'tags': topicList(),
    'format': format,
    if (hub != null) ...{
      'hub': hub!['id'],
      'hubName': hub!['name'],
      'sealed': hub!['closed'] == true,
    },
    'mentions': split(mentions.text),
    'city': city.text.trim(),
    'private': followers,
    'allowShare': hub?['closed'] != true && share,
    'allowComment': comments,
    'multi': multi,
    'options': poll
        ? options.text
              .split('\n')
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList()
        : [],
    'hours': hours,
    'media': files,
    'source':
        widget.source?['source'] ??
        widget.source?['id'] ??
        widget.edit?['source'] ??
        0,
    if (editing) 'id': widget.edit!['id'],
    'nonce': nonce,
  };
  void save() {
    saver?.cancel();
    saver = Timer(const Duration(milliseconds: 400), persist);
  }

  void persist() {
    if (!editing && !done && widget.initial == null) {
      unawaited(
        StorageUtil.setString(
          draft,
          jsonEncode({...data(), 'draftNonce': nonce, 'draftRun': run}),
        ),
      );
    }
  }

  @override
  void dispose() {
    saver?.cancel();
    persist();
    body.removeListener(_onBodyChanged);
    for (final ctrl in [body, tags, city, options, mentions]) {
      ctrl.dispose();
    }
    super.dispose();
  }

  Future<void> pick(bool video) async {
    try {
      final picker = ImagePicker();
      if (video) {
        final f = await picker.pickVideo(source: ImageSource.gallery);
        if (f != null && mounted) {
          squarePartCount(await f.length(), video: true);
          if (!mounted) return;
          setState(() => files.add({'type': 'video', 'path': f.path}));
        }
      } else {
        final photos = await picker.pickMultiImage(
          imageQuality: 84,
          maxWidth: 2048,
        );
        if (mounted) {
          setState(
            () => files.addAll(
              photos
                  .take(limit - files.length)
                  .map((f) => {'type': 'image', 'path': f.path}),
            ),
          );
        }
      }
      save();
    } on String catch (message) {
      if (mounted) _toast(context, message);
    } catch (_) {
      if (mounted) _toast(context, '无法读取相册，请检查权限');
    }
  }

  Future<void> publish() async {
    if (busy || owner != _me) return;
    final request = data();
    if (category.isEmpty) {
      await load();
      return;
    }
    if (body.text.trim().isEmpty &&
        files.isEmpty &&
        run == null &&
        request['source'] == 0) {
      _toast(context, '请添加正文或附件');
      return;
    }
    if (topicList().any((t) => utf8.encode(t).length > 60)) {
      _toast(context, '话题名称过长，请控制在 20 个汉字以内');
      return;
    }
    if (topicList().length > 5 || split(mentions.text).length > 8) {
      _toast(context, '最多 5 个话题、8 位用户');
      return;
    }
    if (poll && !editing) {
      final opts = request['options'] as List;
      if (opts.length < 2 ||
          opts.length > 10 ||
          opts.toSet().length != opts.length) {
        _toast(context, '请填写 2 至 10 个不同选项');
        return;
      }
    }
    setState(() {
      busy = true;
      progress = 0;
    });
    try {
      final media = <Sq>[];
      for (final f in files) {
        if (!mounted || owner != _me) return;
        media.add(
          f['path'] == null
              ? f
              : await _upload(f['path'], f['type'] == 'video', owner, (v) {
                  if (mounted) {
                    setState(
                      () => progress = (media.length + v) / files.length,
                    );
                  }
                }),
        );
      }
      if (!mounted || owner != _me) return;
      final r = await _api('publish', {...request, 'media': media});
      done = true;
      saver?.cancel();
      if (!editing && widget.initial == null) await StorageUtil.remove(draft);
      if (mounted) {
        _toast(context, r['pending'] == true ? '已提交审核' : hub?['closed'] == true ? '已发布到私密星圈「${hub!['name']}」' : '已发布到星广场');
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) _toast(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _mediaGrid(BuildContext c) {
    final p = _p(c);
    final accent = _sqAccentFg(c);
    final hasVideo = files.any((e) => e['type'] == 'video');
    final canAddMore = run == null && !hasVideo && files.length < limit;
    final totalCells = files.length + (canAddMore ? 1 : 0);

    return LayoutBuilder(
      builder: (ctx, box) {
        final cols = 3;
        const gap = 8.0;
        final cellW = (box.maxWidth - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (var i = 0; i < totalCells; i++)
              SizedBox(
                width: cellW,
                height: cellW,
                child: i < files.length
                    ? Builder(
                        builder: (_) {
                          final f = files[i];
                          return Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(15),
                              color: _sqFrostedFill(ctx),
                              border: Border.all(color: _sqFrostedBorder(ctx)),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                if (f['type'] == 'video')
                                  Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.play_circle_fill_rounded,
                                        color: accent,
                                        size: 32,
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        '视频',
                                        style: TextStyle(
                                          color: p.textSecondary,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  )
                                else if (f['path'] != null)
                                  Image.file(
                                    File(f['path']),
                                    fit: BoxFit.cover,
                                    cacheWidth: 280,
                                    errorBuilder: (_, _, _) =>
                                        const Icon(Icons.error_outline),
                                  )
                                else
                                  _Attachment(widget.edit!['id'], f),
                                Positioned(
                                  right: 5,
                                  top: 5,
                                  child: GestureDetector(
                                    onTap: () {
                                      setState(() => files.remove(f));
                                      save();
                                    },
                                    child: Container(
                                      width: 22,
                                      height: 22,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: Colors.black.withValues(
                                          alpha: 0.62,
                                        ),
                                      ),
                                      child: const Icon(
                                        Icons.close_rounded,
                                        size: 14,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                                if (files.length > 1 && i > 0)
                                  Positioned(
                                    left: 5,
                                    bottom: 5,
                                    child: GestureDetector(
                                      onTap: () {
                                        setState(() {
                                          final moved = files.removeAt(i);
                                          files.insert(i - 1, moved);
                                        });
                                        save();
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 5,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
                                          color: Colors.black.withValues(
                                            alpha: 0.52,
                                          ),
                                        ),
                                        child: const Icon(
                                          Icons.arrow_back_rounded,
                                          size: 12,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      )
                    : Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(15),
                          onTap: () => pick(false),
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(15),
                              color: accent.withValues(
                                alpha: p.isDark ? 0.12 : 0.06,
                              ),
                              border: Border.all(
                                color: accent.withValues(
                                  alpha: p.isDark ? 0.40 : 0.30,
                                ),
                                width: 1.2,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.add_photo_alternate_rounded,
                                  color: accent,
                                  size: 26,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  files.isEmpty
                                      ? '添加图片'
                                      : '添加 ${files.length}/$limit',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: accent,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
              ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext c) {
    final p = _p(c);
    final skin = ShopSkin.of(c);
    final accent = _sqAccentFg(c);
    final grad = _sqActionGradient(c);
    final hasVideo = files.any((e) => e['type'] == 'video');
    final canPickImage = run == null && !hasVideo && files.length < limit;
    final canPickVideo = files.isEmpty && run == null;
    final canPickRun =
        !editing && widget.source == null && files.isEmpty && run == null;
    final canTogglePoll = !editing && widget.source == null;
    final activeTopics = topicList();
    final activeMentions = split(mentions.text);
    final cityText = city.text.trim();

    final scopeLabel = hub?['closed'] == true
        ? (followers ? '私密星圈 · 仅圈内关注者可见' : '私密星圈 · 仅圈内可见')
        : followers
        ? '仅关注者可见'
        : '公开发布 · 所有人可见';

    final permSummary = [
      if (hub?['closed'] == true) (followers ? '圈内关注者' : '仅圈内') else if (followers) '仅关注者' else '公开',
      if (!comments) '禁评' else if (!share && hub?['closed'] != true) '禁转',
    ].join(' · ');

    Widget dockIcon({
      required IconData icon,
      required Color tint,
      required String tooltip,
      required VoidCallback? onTap,
      bool active = false,
    }) {
      final enabled = onTap != null;
      return Tooltip(
        message: tooltip,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 160),
              opacity: enabled ? 1.0 : 0.34,
              child: Container(
                padding: active ? const EdgeInsets.all(2) : EdgeInsets.zero,
                decoration: active
                    ? BoxDecoration(
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(color: tint, width: 1.6),
                      )
                    : null,
                child: _sqGlowSquircle(
                  icon: icon,
                  tint: tint,
                  size: 36,
                  iconSize: 18,
                  radius: 11,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return PopScope(
      canPop: !busy,
      child: _SquarePulseScope(
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
          child: JadeGlassPageScaffold(
          title: editing
              ? '编辑帖子'
              : widget.source == null
              ? '发布帖子'
              : '转载帖子',
          trailing: _SqPublishButton(
            label: editing ? '保存' : '发布',
            loading: busy,
            onPressed: busy ? null : publish,
          ),
          body: AbsorbPointer(
            absorbing: busy,
            child: Column(
              children: [
                if (busy)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                    child: _sqProgressBar(c, progress == 0 ? 0.25 : progress),
                  ),
                Expanded(
                  child: ListView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
                    children: [
                      if (!editing && widget.source == null) ...[
                        Center(
                          child: _sqSegmentedBar<String>(
                            c,
                            items: const [
                              ('普通', '普通'),
                              ('提问', '提问'),
                              ('连载', '连载'),
                            ],
                            icons: const {
                              '普通': Icons.article_rounded,
                              '提问': Icons.help_outline_rounded,
                              '连载': Icons.auto_stories_rounded,
                            },
                            selected: format,
                            onSelect: (f) {
                              setState(() => format = f);
                              save();
                            },
                          ),
                        ),
                        if (format == '连载')
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Center(
                              child: Text(
                                '发布后在楼内回复，订阅者会收到更新提醒',
                                style: TextStyle(
                                  color: accent,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        const SizedBox(height: 10),
                      ],
                      // Scheme A Hero Immersion Canvas Card
                      _SuiteCardShell(
                        suiteId: skin.suite,
                        seed: 179,
                        borderRadius: 24,
                        padding: const EdgeInsets.fromLTRB(15, 13, 15, 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Top Scope + Auto-save Status Row
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                InkWell(
                                  borderRadius: BorderRadius.circular(999),
                                  onTap: openPermissionsSheet,
                                  child: _sqBadge(
                                    c,
                                    scopeLabel,
                                    icon: hub?['closed'] == true
                                        ? Icons.lock_rounded
                                        : followers
                                        ? Icons.people_alt_rounded
                                        : Icons.public_rounded,
                                    color: accent,
                                  ),
                                ),
                                Text(
                                  '${!editing && widget.initial == null ? '草稿自动保存 · ' : ''}${body.text.length}/2000',
                                  style: TextStyle(
                                    color: p.textSecondary,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                            if (widget.source != null)
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                  vertical: 8,
                                ),
                                margin: const EdgeInsets.only(top: 10),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(13),
                                  color: _sqFrostedFill(c),
                                  border: Border.all(
                                    color: _sqFrostedBorder(c),
                                  ),
                                ),
                                child: Text(
                                  '转载自 @${widget.source!['author']['name']}',
                                  style: TextStyle(
                                    color: accent,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            // Visual 3-column media grid (shown on top when images/video attached)
                            if (files.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              _mediaGrid(c),
                            ],
                            const SizedBox(height: 6),
                            // Generous Main Body Editor (always first TextField in tree!)
                            TextField(
                              controller: body,
                              onTapOutside: (_) =>
                                  FocusManager.instance.primaryFocus?.unfocus(),
                              onChanged: (v) {
                                if (v.endsWith('#')) pickTopic();
                              },
                              minLines: files.isEmpty && run == null && !poll
                                  ? 7
                                  : 4,
                              maxLines: null,
                              maxLength: 2000,
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 16.5,
                                height: 1.65,
                              ),
                              decoration: InputDecoration(
                                hintText: '这一刻，想和大家分享什么？\n输入 # 可快速插入热门话题',
                                hintStyle: TextStyle(
                                  color: p.textSecondary.withValues(alpha: 0.78),
                                  height: 1.6,
                                ),
                                counterText: '',
                                border: InputBorder.none,
                              ),
                            ),
                            // Live preview tags & mentions inline
                            if (activeTopics.isNotEmpty ||
                                activeMentions.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    for (final t in activeTopics)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 9,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
                                          color: accent.withValues(
                                            alpha: p.isDark ? 0.20 : 0.11,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              '#$t',
                                              style: TextStyle(
                                                color: accent,
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            if (split(tags.text).contains(t)) ...[
                                              const SizedBox(width: 4),
                                              GestureDetector(
                                                onTap: () {
                                                  setState(() {
                                                    final next = split(tags.text)
                                                      ..remove(t);
                                                    tags.text = next.join(' ');
                                                  });
                                                  save();
                                                },
                                                child: Icon(
                                                  Icons.close_rounded,
                                                  size: 13,
                                                  color: accent,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    for (final u in activeMentions)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 9,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
                                          color: const Color(0xFF0EA5E9)
                                              .withValues(
                                                alpha: p.isDark ? 0.22 : 0.11,
                                              ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              '@$u',
                                              style: const TextStyle(
                                                color: Color(0xFF0EA5E9),
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            const SizedBox(width: 4),
                                            GestureDetector(
                                              onTap: () {
                                                setState(() {
                                                  final next = split(
                                                    mentions.text,
                                                  )..remove(u);
                                                  mentions.text = next.join(' ');
                                                });
                                                save();
                                              },
                                              child: const Icon(
                                                Icons.close_rounded,
                                                size: 13,
                                                color: Color(0xFF0EA5E9),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            // Attached Game Run Card
                            if (run != null)
                              Stack(
                                children: [
                                  _RunCard(run!, preview: true),
                                  if (!editing)
                                    Positioned(
                                      right: 8,
                                      top: 18,
                                      child: GestureDetector(
                                        onTap: () {
                                          setState(() => run = null);
                                          save();
                                        },
                                        child: Container(
                                          width: 26,
                                          height: 26,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: Colors.black.withValues(
                                              alpha: 0.60,
                                            ),
                                          ),
                                          child: const Icon(
                                            Icons.close_rounded,
                                            size: 16,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            // Sculpted Poll Editor (only visible when toggled on!)
                            if (poll && !editing) ...[
                              Builder(
                                builder: (_) {
                                  final parsed = options.text
                                      .split('\n')
                                      .map((e) => e.trim())
                                      .where((e) => e.isNotEmpty)
                                      .take(10)
                                      .toList();
                                  const badgeTints = [
                                    Color(0xFFF59E0B),
                                    Color(0xFF0EA5E9),
                                    Color(0xFF10B981),
                                    Color(0xFF8B5CF6),
                                    Color(0xFFEC4899),
                                  ];
                                  return Container(
                                    margin: const EdgeInsets.only(bottom: 12),
                                    padding: const EdgeInsets.all(13),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(20),
                                      gradient: LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [
                                          const Color(0xFFF59E0B).withValues(
                                            alpha: p.isDark ? 0.14 : 0.08,
                                          ),
                                          _sqFrostedFill(c),
                                        ],
                                      ),
                                      border: Border.all(
                                        color: const Color(0xFFF59E0B)
                                            .withValues(alpha: 0.36),
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            _sqGlowSquircle(
                                              icon: Icons.poll_rounded,
                                              tint: const Color(0xFFF59E0B),
                                              tintEnd: const Color(0xFFEA580C),
                                              size: 30,
                                              iconSize: 16,
                                              radius: 10,
                                            ),
                                            const SizedBox(width: 9),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    '发起投票',
                                                    style: TextStyle(
                                                      color: p.textPrimary,
                                                      fontWeight:
                                                          FontWeight.w900,
                                                      fontSize: 14,
                                                    ),
                                                  ),
                                                  Text(
                                                    '换行输入新选项 · 至少 2 项',
                                                    style: TextStyle(
                                                      color: p.textSecondary,
                                                      fontSize: 11,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                    vertical: 3,
                                                  ),
                                              decoration: BoxDecoration(
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                                color:
                                                    (parsed.length >= 2
                                                            ? const Color(
                                                                0xFF10B981,
                                                              )
                                                            : const Color(
                                                                0xFFF59E0B,
                                                              ))
                                                        .withValues(
                                                          alpha: p.isDark
                                                              ? 0.24
                                                              : 0.14,
                                                        ),
                                              ),
                                              child: Text(
                                                '${parsed.length} / 10 项',
                                                style: TextStyle(
                                                  color: parsed.length >= 2
                                                      ? const Color(0xFF10B981)
                                                      : const Color(0xFFD97706),
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            GestureDetector(
                                              onTap: () {
                                                setState(() => poll = false);
                                                save();
                                              },
                                              child: Container(
                                                width: 26,
                                                height: 26,
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  color: p.textSecondary
                                                      .withValues(alpha: 0.12),
                                                ),
                                                child: Icon(
                                                  Icons.close_rounded,
                                                  size: 15,
                                                  color: p.textSecondary,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 10),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 6,
                                          ),
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(
                                              15,
                                            ),
                                            color: p.isDark
                                                ? Colors.white.withValues(
                                                    alpha: 0.06,
                                                  )
                                                : Colors.white.withValues(
                                                    alpha: 0.80,
                                                  ),
                                            border: Border.all(
                                              color: _sqFrostedBorder(c),
                                            ),
                                          ),
                                          child: TextField(
                                            controller: options,
                                            minLines: 3,
                                            maxLines: 6,
                                            maxLength: 350,
                                            onChanged: (_) => setState(() {}),
                                            onTapOutside: (_) => FocusManager
                                                .instance
                                                .primaryFocus
                                                ?.unfocus(),
                                            style: TextStyle(
                                              color: p.textPrimary,
                                              fontSize: 14,
                                              height: 1.5,
                                            ),
                                            decoration: InputDecoration(
                                              hintText: '每行一个选项，最多 10 项',
                                              hintStyle: TextStyle(
                                                color: p.textSecondary,
                                                fontSize: 13,
                                              ),
                                              counterText: '',
                                              border: InputBorder.none,
                                            ),
                                          ),
                                        ),
                                        if (parsed.isNotEmpty) ...[
                                          const SizedBox(height: 8),
                                          Wrap(
                                            spacing: 6,
                                            runSpacing: 6,
                                            children: [
                                              for (
                                                int i = 0;
                                                i < parsed.length;
                                                i++
                                              )
                                                Container(
                                                  padding:
                                                      const EdgeInsets.fromLTRB(
                                                        5,
                                                        4,
                                                        9,
                                                        4,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          999,
                                                        ),
                                                    color: p.isDark
                                                        ? Colors.white
                                                              .withValues(
                                                                alpha: 0.08,
                                                              )
                                                        : Colors.white
                                                              .withValues(
                                                                alpha: 0.85,
                                                              ),
                                                    border: Border.all(
                                                      color:
                                                          badgeTints[i %
                                                                  badgeTints
                                                                      .length]
                                                              .withValues(
                                                                alpha: 0.35,
                                                              ),
                                                    ),
                                                  ),
                                                  child: Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Container(
                                                        width: 18,
                                                        height: 18,
                                                        alignment:
                                                            Alignment.center,
                                                        decoration: BoxDecoration(
                                                          shape:
                                                              BoxShape.circle,
                                                          color:
                                                              badgeTints[i %
                                                                  badgeTints
                                                                      .length],
                                                        ),
                                                        child: Text(
                                                          String.fromCharCode(
                                                            65 + i,
                                                          ),
                                                          style:
                                                              const TextStyle(
                                                                color: Colors
                                                                    .white,
                                                                fontSize: 10.5,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w900,
                                                              ),
                                                        ),
                                                      ),
                                                      const SizedBox(width: 5),
                                                      ConstrainedBox(
                                                        constraints:
                                                            const BoxConstraints(
                                                              maxWidth: 150,
                                                            ),
                                                        child: Text(
                                                          parsed[i],
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: TextStyle(
                                                            color:
                                                                p.textPrimary,
                                                            fontSize: 12,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ],
                                        SwitchListTile(
                                          contentPadding: EdgeInsets.zero,
                                          dense: true,
                                          activeThumbColor: grad.first,
                                          title: Text(
                                            '允许多选',
                                            style: TextStyle(
                                              color: p.textPrimary,
                                              fontWeight: FontWeight.w700,
                                              fontSize: 13.5,
                                            ),
                                          ),
                                          value: multi,
                                          onChanged: (v) {
                                            setState(() => multi = v);
                                            save();
                                          },
                                        ),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 6,
                                          children: [
                                            for (final h in [1, 24, 72, 168])
                                              _chip(
                                                c,
                                                '$h 小时',
                                                () => setState(() => hours = h),
                                                active: hours == h,
                                                icon: Icons.schedule_rounded,
                                                fontSize: 12.5,
                                              ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ],
                            Divider(height: 18, color: p.divider),
                            // Lightweight Interactive Attribute Capsule Bar
                            Wrap(
                              spacing: 7,
                              runSpacing: 7,
                              children: [
                                _chip(
                                  c,
                                  category.isEmpty ? '选择分类' : '分类：$category',
                                  () async {
                                    if (categories.isEmpty) {
                                      await load();
                                      return;
                                    }
                                    final v = await showAppSheet<String>(
                                      context: c,
                                      builder: (s) {
                                        final sp = _p(s);
                                        final sAccent = _sqAccentFg(s);
                                        return AppSheet(
                                          title: Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  '选择分类',
                                                  style: TextStyle(
                                                    color: sp.textPrimary,
                                                    fontSize: 17.5,
                                                    fontWeight: FontWeight.w900,
                                                  ),
                                                ),
                                              ),
                                              JadeGlassCircleButton(
                                                icon: Icons.close_rounded,
                                                size: 32,
                                                iconSize: 17,
                                                tooltip: '关闭',
                                                onPressed: () =>
                                                    Navigator.pop(s),
                                              ),
                                            ],
                                          ),
                                          content: Wrap(
                                            spacing: 9,
                                            runSpacing: 9,
                                            children: [
                                              for (final cat in categories)
                                                _chip(
                                                  s,
                                                  cat,
                                                  () => Navigator.pop(s, cat),
                                                  active: category == cat,
                                                  icon: switch (cat) {
                                                    '游戏' =>
                                                      Icons
                                                          .sports_esports_rounded,
                                                    '摄影' =>
                                                      Icons.camera_alt_rounded,
                                                    '旅行' =>
                                                      Icons.explore_rounded,
                                                    '美食' =>
                                                      Icons.restaurant_rounded,
                                                    '日常' =>
                                                      Icons.wb_sunny_rounded,
                                                    _ => Icons.tag_rounded,
                                                  },
                                                  iconColor: sAccent,
                                                  fontSize: 13.5,
                                                ),
                                            ],
                                          ),
                                        );
                                      },
                                    );
                                    if (v != null && mounted) {
                                      setState(() => category = v);
                                    }
                                  },
                                  active: category.isNotEmpty,
                                  icon: Icons.category_rounded,
                                  iconColor: accent,
                                  fontSize: 13,
                                ),
                                if (!editing && widget.source == null)
                                  _chip(
                                    c,
                                    hub?['name'] ?? '关联星圈',
                                    pickHub,
                                    active: hub != null,
                                    icon: hub?['closed'] == true
                                        ? Icons.lock_rounded
                                        : Icons.hub_rounded,
                                    iconColor: const Color(0xFF8B5CF6),
                                    fontSize: 13,
                                  ),
                                _chip(
                                  c,
                                  activeTopics.isEmpty
                                      ? '添加话题'
                                      : '话题 (${activeTopics.length})',
                                  pickTopic,
                                  icon: Icons.tag_rounded,
                                  iconColor: const Color(0xFFEC4899),
                                  fontSize: 13,
                                ),
                                _chip(
                                  c,
                                  activeMentions.isEmpty
                                      ? '提及好友'
                                      : '提及 (${activeMentions.length})',
                                  editMentions,
                                  icon: Icons.alternate_email_rounded,
                                  iconColor: const Color(0xFF0EA5E9),
                                  fontSize: 13,
                                ),
                                _chip(
                                  c,
                                  cityText.isEmpty ? '公开城市' : cityText,
                                  editCity,
                                  active: cityText.isNotEmpty,
                                  icon: Icons.location_on_rounded,
                                  iconColor: const Color(0xFF10B981),
                                  fontSize: 13,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                // Scheme A Sticky Floating Bottom Tool Dock
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                  decoration: BoxDecoration(
                    color: p.glassCardBg,
                    border: Border(top: BorderSide(color: p.divider)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: p.isDark ? 0.24 : 0.06,
                        ),
                        blurRadius: 14,
                        offset: const Offset(0, -4),
                      ),
                    ],
                  ),
                  child: SafeArea(
                    top: false,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            dockIcon(
                              icon: Icons.photo_rounded,
                              tint: const Color(0xFF10B981),
                              tooltip: '图片',
                              onTap: canPickImage ? () => pick(false) : null,
                              active: files.isNotEmpty && !hasVideo,
                            ),
                            const SizedBox(width: 9),
                            dockIcon(
                              icon: Icons.videocam_rounded,
                              tint: const Color(0xFF0EA5E9),
                              tooltip: '视频',
                              onTap: canPickVideo ? () => pick(true) : null,
                              active: hasVideo,
                            ),
                            const SizedBox(width: 9),
                            dockIcon(
                              icon: Icons.sports_esports_rounded,
                              tint: const Color(0xFF8B5CF6),
                              tooltip: '战绩',
                              onTap: canPickRun ? pickRun : null,
                              active: run != null,
                            ),
                            const SizedBox(width: 9),
                            dockIcon(
                              icon: Icons.poll_rounded,
                              tint: const Color(0xFFF59E0B),
                              tooltip: '投票',
                              onTap: canTogglePoll
                                  ? () {
                                      setState(() => poll = !poll);
                                      save();
                                    }
                                  : null,
                              active: poll,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Align(
                                alignment: Alignment.centerRight,
                                child: Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(999),
                                    onTap: openPermissionsSheet,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 7.5,
                                      ),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                        color: accent.withValues(
                                          alpha: p.isDark ? 0.20 : 0.11,
                                        ),
                                        border: Border.all(
                                          color: accent.withValues(
                                            alpha: p.isDark ? 0.42 : 0.30,
                                          ),
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            followers || hub?['closed'] == true
                                                ? Icons.lock_rounded
                                                : Icons.tune_rounded,
                                            size: 14,
                                            color: accent,
                                          ),
                                          const SizedBox(width: 4),
                                          Flexible(
                                            child: Text(
                                              permSummary,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: accent,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                          Icon(
                                            Icons.keyboard_arrow_down_rounded,
                                            size: 15,
                                            color: accent,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 7),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                files.length > 1
                                    ? '已选 ${files.length}/$limit 项 · 单图 ≤ $_imageMB MB'
                                    : '单图 ≤ $_imageMB MB · 视频 ≤ $_videoMB MB',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                            if (!editing && widget.initial == null)
                              GestureDetector(
                                onTap: () async {
                                  if (await _prompt(
                                        c,
                                        '放弃并清除草稿？',
                                        danger: true,
                                      ) ==
                                      null) {
                                    return;
                                  }
                                  done = true;
                                  await StorageUtil.remove(draft);
                                  if (c.mounted) Navigator.pop(c);
                                },
                                child: Text(
                                  '清除草稿',
                                  style: TextStyle(
                                    color: p.dangerFg,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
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

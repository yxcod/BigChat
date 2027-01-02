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
                      color: jadePrimaryAccent(c),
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
      final choice = await _menu(context, '发布到星圈', [
        '不关联星圈',
        for (final h in options) '${h['name']} · #${h['id']}',
      ]);
      if (!mounted || choice == null) return;
      setState(
        () => hub = options
            .where((e) => choice.endsWith('· #${e['id']}'))
            .firstOrNull,
      );
      save();
    } catch (e) {
      if (mounted) _toast(context, e);
    }
  }

  Future<void> pickTopic() async {
    try {
      final result = await _api('directory');
      if (!mounted) return;
      final picked = await _menu(context, '选择话题', [
        '新建话题',
        for (final t in result['topics']) '#${t['tag']}',
      ]);
      if (!mounted || picked == null) return;
      final tag = picked == '新建话题'
          ? await _prompt(context, '新建话题', hint: '请输入话题名称')
          : picked.substring(1);
      if (!mounted || tag == null || tag.isEmpty) return;
      tags.text = {...split(tags.text), tag}.join(' ');
      if (body.text.endsWith('#')) {
        body.text = body.text.substring(0, body.text.length - 1);
      }
    } catch (e) {
      if (mounted) _toast(context, e);
    }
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
    load();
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
    'allowShare': share,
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
        _toast(context, r['pending'] == true ? '已提交审核' : '已发布到星广场');
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) _toast(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext c) {
    final p = _p(c);
    final accent = _sqAccentFg(c);
    final grad = _sqActionGradient(c);
    Widget field(
      TextEditingController ctrl,
      String hint,
      IconData icon, {
      int max = 60,
      int lines = 1,
    }) => Padding(
      padding: const EdgeInsets.only(top: 9),
      child: _sqGlassBox(
        c,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
        radius: 14,
        child: TextField(
          controller: ctrl,
          minLines: lines,
          maxLines: lines == 1 ? 1 : null,
          maxLength: max,
          style: TextStyle(color: p.textPrimary, height: 1.5),
          decoration: InputDecoration(
            prefixIcon: Icon(icon, color: accent, size: 19),
            prefixIconConstraints: const BoxConstraints(
              minWidth: 34,
              minHeight: 34,
            ),
            hintText: hint,
            hintStyle: TextStyle(color: p.textSecondary, fontSize: 13.5),
            counterText: '',
            border: InputBorder.none,
          ),
        ),
      ),
    );
    Widget toggle(String title, bool value, ValueChanged<bool> change) =>
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          activeThumbColor: accent,
          title: Text(
            title,
            style: TextStyle(
              color: p.textPrimary,
              fontWeight: FontWeight.w600,
              fontSize: 14,
            ),
          ),
          value: value,
          onChanged: (v) {
            setState(() => change(v));
            save();
          },
        );
    return PopScope(
      canPop: !busy,
      child: JadeGlassPageScaffold(
        title: editing
            ? '编辑帖子'
            : widget.source == null
            ? '发布帖子'
            : '转载帖子',
        trailing: JadePrimaryButton(
          gradientColors: grad,
          height: 34,
          borderRadius: 999,
          expand: false,
          padding: const EdgeInsets.symmetric(horizontal: 15),
          loading: busy,
          onPressed: busy ? null : publish,
          child: Text(
            editing ? '保存' : '发布',
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
          ),
        ),
        body: AbsorbPointer(
          absorbing: busy,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 60),
            children: [
              if (busy)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _sqProgressBar(c, progress == 0 ? 0.25 : progress),
                ),
              JadeGlassCard(
                radius: 22,
                padding: const EdgeInsets.all(15),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _sqBadge(
                          c,
                          hub?['closed'] == true
                              ? '私密星圈 · 仅圈内可见'
                              : followers
                              ? '仅关注者可见'
                              : '公开发布 · 陌生人也可浏览',
                          icon: hub?['closed'] == true
                              ? Icons.lock_rounded
                              : followers
                              ? Icons.people_outline_rounded
                              : Icons.public_rounded,
                          color: accent,
                        ),
                        if (!editing && widget.initial == null)
                          Text(
                            '草稿自动保存',
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 11.5,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: body,
                      onChanged: (v) {
                        if (v.endsWith('#')) pickTopic();
                      },
                      minLines: 5,
                      maxLines: null,
                      maxLength: 2000,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 16.5,
                        height: 1.62,
                      ),
                      decoration: InputDecoration(
                        hintText: '这一刻，想和大家分享什么？',
                        hintStyle: TextStyle(color: p.textSecondary),
                        border: InputBorder.none,
                      ),
                    ),
                    if (widget.source != null)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          color: p.softChipBg,
                        ),
                        child: Text(
                          '转载自 @${widget.source!['author']['name']}',
                          style: TextStyle(
                            color: accent,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    if (files.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: SizedBox(
                          height: 108,
                          child: ReorderableListView(
                            scrollDirection: Axis.horizontal,
                            onReorder: (a, b) {
                              setState(() {
                                if (b > a) b--;
                                files.insert(b, files.removeAt(a));
                              });
                              save();
                            },
                            children: [
                              for (final f in files)
                                Container(
                                  key: ObjectKey(f),
                                  width: 104,
                                  margin: const EdgeInsets.only(right: 8),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(14),
                                    color: p.softChipBg,
                                    border: Border.all(color: p.softChipBorder),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      if (f['type'] == 'video')
                                        Icon(
                                          Icons.movie_outlined,
                                          color: accent,
                                          size: 30,
                                        )
                                      else if (f['path'] != null)
                                        Image.file(
                                          File(f['path']),
                                          fit: BoxFit.cover,
                                          cacheWidth: 220,
                                          errorBuilder: (_, _, _) =>
                                              const Icon(Icons.error_outline),
                                        )
                                      else
                                        _Attachment(widget.edit!['id'], f),
                                      Positioned(
                                        right: 4,
                                        top: 4,
                                        child: GestureDetector(
                                          onTap: () {
                                            setState(() => files.remove(f));
                                            save();
                                          },
                                          child: Container(
                                            width: 24,
                                            height: 24,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: Colors.black.withValues(
                                                alpha: 0.62,
                                              ),
                                            ),
                                            child: const Icon(
                                              Icons.close_rounded,
                                              size: 15,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    if (run != null) ...[
                      _RunCard(run!, preview: true),
                      if (!editing)
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: () {
                              setState(() => run = null);
                              save();
                            },
                            icon: Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: p.dangerFg,
                            ),
                            label: Text(
                              '移除战绩',
                              style: TextStyle(color: p.dangerFg),
                            ),
                          ),
                        ),
                    ],
                    Divider(height: 18, color: p.divider),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (run == null &&
                            files.length < limit &&
                            !files.any((e) => e['type'] == 'video'))
                          _chip(
                            c,
                            '图片',
                            () => pick(false),
                            icon: Icons.photo_rounded,
                            iconColor: const Color(0xFF10B981),
                            fontSize: 14,
                          ),
                        if (!editing &&
                            widget.source == null &&
                            files.isEmpty &&
                            run == null)
                          _chip(
                            c,
                            '战绩',
                            () async {
                              try {
                                final result = await _api('lastRun');
                                if (!mounted || files.isNotEmpty || busy) {
                                  return;
                                }
                                setState(() {
                                  run = result['run'];
                                  if (categories.contains('游戏')) {
                                    category = '游戏';
                                  }
                                });
                                save();
                              } catch (e) {
                                if (mounted) {
                                  _toast(
                                    context,
                                    e == '内容已删除或暂不可见' ? '暂无已同步的正式战绩' : e,
                                  );
                                }
                              }
                            },
                            icon: Icons.sports_esports_rounded,
                            iconColor: const Color(0xFF8B5CF6),
                            fontSize: 14,
                          ),
                        if (files.isEmpty && run == null)
                          _chip(
                            c,
                            '视频',
                            () => pick(true),
                            icon: Icons.videocam_rounded,
                            iconColor: const Color(0xFF0EA5E9),
                            fontSize: 14,
                          ),
                        if (!editing && widget.source == null)
                          _chip(
                            c,
                            '投票',
                            () {
                              setState(() => poll = !poll);
                              save();
                            },
                            active: poll,
                            icon: Icons.poll_rounded,
                            iconColor: const Color(0xFFF59E0B),
                            fontSize: 14,
                          ),
                      ],
                    ),
                    if (run == null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          files.length > 1
                              ? '长按拖动排序 · 单张图片最多 $_imageMB MB'
                              : '单张图片最多 $_imageMB MB · 单个视频最多 $_videoMB MB',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    if (poll && !editing) ...[
                      field(
                        options,
                        '每行一个选项，最多 10 项',
                        Icons.how_to_vote_outlined,
                        lines: 3,
                        max: 350,
                      ),
                      toggle('允许多选', multi, (v) => multi = v),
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
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              JadeGlassCard(
                radius: 22,
                padding: const EdgeInsets.all(15),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.category_rounded, color: accent),
                      title: Text(
                        '内容分类',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      trailing: _sqBadge(
                        c,
                        category.isEmpty ? '重新加载' : category,
                        color: accent,
                      ),
                      onTap: () async {
                        if (categories.isEmpty) {
                          await load();
                          return;
                        }
                        final v = await _menu(c, '选择分类', categories);
                        if (v != null && mounted) setState(() => category = v);
                      },
                    ),
                    if (!editing && widget.source == null) ...[
                      Divider(height: 1, color: p.divider),
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.hub_rounded, color: accent),
                        title: Text(
                          hub?['name'] ?? '选择星圈',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        trailing: Icon(
                          Icons.chevron_right_rounded,
                          color: p.textSecondary,
                        ),
                        onTap: pickHub,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '帖子形态',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 7,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _sqSegmentedBar<String>(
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
                          _chip(c, '选择话题', pickTopic, icon: Icons.tag_rounded),
                        ],
                      ),
                      if (format == '连载')
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            '发布后在楼内回复，订阅者会收到更新提醒。',
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ),
                    ],
                    field(tags, '添加话题，用空格分隔', Icons.tag_rounded),
                    field(
                      mentions,
                      '提及全信账号，用空格分隔',
                      Icons.alternate_email_rounded,
                      max: 200,
                    ),
                    field(
                      city,
                      '公开城市（选填）',
                      Icons.location_on_outlined,
                      max: 16,
                    ),
                    const SizedBox(height: 6),
                    toggle('仅关注者可见', followers, (v) => followers = v),
                    toggle('允许评论', comments, (v) => comments = v),
                    if (hub?['closed'] != true)
                      toggle('允许转载', share, (v) => share = v),
                  ],
                ),
              ),
              if (!editing && widget.initial == null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Center(
                    child: TextButton.icon(
                      onPressed: () async {
                        if (await _prompt(c, '放弃并清除草稿？', danger: true) ==
                            null) {
                          return;
                        }
                        done = true;
                        await StorageUtil.remove(draft);
                        if (c.mounted) Navigator.pop(c);
                      },
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 17,
                        color: p.dangerFg,
                      ),
                      label: Text(
                        '清除草稿',
                        style: TextStyle(color: p.dangerFg),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

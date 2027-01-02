part of 'square.dart';

Future<void> _report(BuildContext c, {int? id, String? user}) async {
  final reason = await _prompt(c, '举报', hint: '说明问题，提交给管理员审核');
  if (c.mounted &&
      reason != null &&
      reason.isNotEmpty &&
      await _do(c, 'report', {'reason': reason, 'id': ?id, 'target': ?user}) &&
      c.mounted) {
    _toast(c, '举报已提交');
  }
}

Future<void> _follow(BuildContext c, Sq a, VoidCallback refresh) async {
  var v = 'normal';
  if (a['follow'] != '') {
    final action = await _menu(c, '关注与提醒', [
      '特别关注 · 系统和站内提醒',
      '仅站内提醒',
      '只看关注频道',
      '取消关注',
    ]);
    if (!c.mounted || action == null) return;
    v = action.startsWith('特别')
        ? 'special'
        : action.startsWith('仅')
        ? 'normal'
        : action.startsWith('只')
        ? 'silent'
        : '';
  }
  if (await _edge(c, 'follow', a['user'], v)) refresh();
}

Widget _followButton(BuildContext c, Sq a, VoidCallback refresh) => TextButton(
  onPressed: () => _follow(c, a, refresh),
  child: Text(switch (a['follow']) {
    'special' => '特别关注',
    'silent' => '免提醒',
    'normal' => '已关注',
    _ => '+ 关注',
  }),
);
Widget _media(Sq d) {
  final files = (d['media'] as List? ?? []).cast<Sq>();
  if (files.isEmpty) return const SizedBox.shrink();
  final n = files.length == 1
      ? 1
      : files.length == 2 || files.length == 4
      ? 2
      : 3;
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: n,
      crossAxisSpacing: 5,
      mainAxisSpacing: 5,
      childAspectRatio: n == 1 ? 1.38 : 1,
      children: [
        for (final f in files)
          ClipRRect(
            borderRadius: BorderRadius.circular(13),
            child: _Attachment(d['id'], f, key: ValueKey(f['key'])),
          ),
      ],
    ),
  );
}

class _Post extends StatefulWidget {
  const _Post(
    this.d,
    this.refresh, {
    super.key,
    this.detail = false,
    this.onBlock,
  });
  final VoidCallback? onBlock;
  final Sq d;
  final VoidCallback refresh;
  final bool detail;
  @override
  State<_Post> createState() => _PostState();
}

class _PostState extends State<_Post> {
  Sq get d => widget.d;
  Sq get a => d['author'];
  final choices = <int>{};
  bool waiting = false;
  Future<void> go(Widget page) async {
    await _open(context, page);
    if (mounted) widget.refresh();
  }

  Future<void> detail() async {
    if (!widget.detail) await go(_Detail(d['id']));
  }

  Future<void> act(String kind, String val) async {
    if (waiting) return;
    waiting = true;
    final ok = await _do(context, 'act', {
      'kind': kind,
      'val': val,
      'id': d['id'],
      if (kind == 'vote') 'choices': choices.toList(),
    });
    waiting = false;
    if (ok && mounted) {
      choices.clear();
      widget.refresh();
    }
  }

  Future<void> more() async {
    final mine = a['user'] == _me;
    final action = await _menu(context, '帖子选项', [
      if (mine) ...[
        '编辑帖子',
        if (d['pinned'] == true) '取消置顶' else '置顶帖子',
        '删除帖子',
      ] else ...[
        '不感兴趣',
        '屏蔽作者',
        '举报帖子',
        '举报作者',
      ],
      if (d['saved'] != '') '取消收藏' else '添加到收藏夹',
      '复制帖子编号',
    ]);
    if (!mounted || action == null) return;
    final c = context;
    if (!c.mounted) return;
    switch (action) {
      case '编辑帖子':
        await go(SquareComposer(edit: d));
      case '删除帖子':
        if (await _prompt(c, '确认删除帖子？转载将无法查看原文。', danger: true) != null &&
            c.mounted &&
            await _do(c, 'delete', {'id': d['id']}) &&
            mounted) {
          if (widget.detail) {
            Navigator.pop(context);
          } else {
            widget.refresh();
          }
        }
      case '取消置顶':
      case '置顶帖子':
        if (await _do(c, 'pin', {'id': d['id'], 'on': d['pinned'] != true})) {
          widget.refresh();
        }
      case '不感兴趣':
        await act('hide', '1');
      case '屏蔽作者':
        if (await _prompt(c, '屏蔽后将取消双方的关注，继续吗？', danger: true) != null &&
            c.mounted &&
            await _edge(c, 'block', a['user']) &&
            c.mounted) {
          if (widget.detail) {
            Navigator.pop(c);
          } else {
            widget.onBlock?.call();
          }
        }
      case '举报帖子':
        await _report(c, id: d['id']);
      case '举报作者':
        await _report(c, user: a['user']);
      case '复制帖子编号':
        await Clipboard.setData(ClipboardData(text: d['id'].toString()));
        if (c.mounted) _toast(c, '已复制编号');
      case '添加到收藏夹':
      case '取消收藏':
        await act('save', d['saved'] == '' ? '默认收藏' : '');
    }
  }

  Widget poll(BuildContext c) {
    final options = d['options'] as List;
    final p = _p(c);
    final end = DateTime.now().millisecondsSinceEpoch >= d['until'];
    final old = (d['voted'] as List? ?? []).cast<int>();
    final selected = choices.isEmpty ? old : choices;
    return Container(
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: p.softChipBg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${d['multi'] == true ? '多选' : '单选'} · ${end ? '已结束' : '${_time(d['until'])} 截止'}',
            style: TextStyle(color: p.textSecondary, fontSize: 12),
          ),
          for (var i = 0; i < options.length; i++)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                selected.contains(i)
                    ? Icons.check_circle_rounded
                    : Icons.circle_outlined,
                color: p.accentIcon,
              ),
              title: Text(options[i]),
              trailing: Text("${d['votes']?['$i'] ?? 0} 票"),
              onTap: end
                  ? null
                  : () => setState(() {
                      if (d['multi'] != true) choices.clear();
                      if (!choices.add(i)) choices.remove(i);
                    }),
            ),
          if (!end)
            FilledButton.tonal(
              onPressed: choices.isEmpty ? null : () => act('vote', ''),
              child: Text(old.isEmpty ? '投票' : '更改投票'),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext c) {
    final p = _p(c);
    final original = d['original'];
    final liked = d['liked'] != '';
    final saved = d['saved'] != '';
    Widget action(
      IconData icon,
      String name,
      VoidCallback? onTap, {
      bool active = false,
    }) => TextButton.icon(
      style: TextButton.styleFrom(
        minimumSize: const Size(38, 42),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        foregroundColor: active ? p.accentIcon : p.textSecondary,
      ),
      onPressed: onTap,
      icon: AnimatedSwitcher(
        duration: MediaQuery.disableAnimationsOf(c)
            ? Duration.zero
            : const Duration(milliseconds: 380),
        transitionBuilder: (child, anim) {
          final core = ScaleTransition(
            scale: anim.drive(CurveTween(curve: Curves.easeOutBack)),
            child: child,
          );
          if (child.key != const ValueKey(Icons.favorite)) return core;
          return AnimatedBuilder(
            animation: anim,
            child: core,
            builder: (context, heart) {
              final t = anim.value;
              if (t >= 1 || anim.status == AnimationStatus.reverse) {
                return heart!;
              }
              return Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: p.accentIcon.withValues(alpha: .42 * (1 - t)),
                          blurRadius: 10,
                          spreadRadius: 6 * t,
                        ),
                      ],
                    ),
                    child: heart,
                  ),
                  for (int j = 0; j < 5; j++)
                    Transform.translate(
                      offset: Offset.fromDirection(
                        j * 2 * pi / 5 - .65,
                        7 + 17 * t,
                      ),
                      child: Icon(
                        Icons.auto_awesome,
                        size: 9,
                        color: p.accentIcon.withValues(alpha: 1 - t * t),
                      ),
                    ),
                ],
              );
            },
          );
        },
        child: Icon(icon, key: ValueKey(icon), size: 19),
      ),
      label: Text(name),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: _style(a, 'palette') == 0
              ? null
              : Border.all(
                  color: ShopSkin.suiteSpec(
                    _style(a, 'palette'),
                  ).highlight.withValues(alpha: .6),
                  width: 2,
                ),
        ),
        position: DecorationPosition.foreground,
        child: JadeGlassCard(
          padding: const EdgeInsets.fromLTRB(15, 14, 15, 5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () => go(
                        SquarePage(
                          title: '作者主页',
                          user: a['user'],
                          channel: 'author',
                        ),
                      ),
                      child: Row(
                        children: [
                          _avatar(c, a),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  a['name'],
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    shadows: _style(a, 'palette') == 0
                                        ? null
                                        : [
                                            Shadow(
                                              color:
                                                  ShopSkin.suiteSpec(
                                                    _style(a, 'palette'),
                                                  ).highlight.withValues(
                                                    alpha: .55,
                                                  ),
                                              blurRadius: 6,
                                            ),
                                          ],
                                    fontWeight: FontWeight.w800,
                                    fontSize: 16,
                                  ),
                                ),
                                _signature(c, a),
                                if (a['verified'] != '')
                                  Text(
                                    '✓ ${a['verified']}',
                                    style: TextStyle(
                                      color: p.accentIcon,
                                      fontSize: 12,
                                    ),
                                  ),
                                Text(
                                  d['category'],
                                  style: TextStyle(
                                    color: p.textSecondary,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (a['user'] != _me) _followButton(c, a, widget.refresh),
                  IconButton(
                    onPressed: more,
                    icon: Icon(Icons.more_horiz, color: p.textSecondary),
                    tooltip: '帖子选项',
                  ),
                ],
              ),
              const SizedBox(height: 10),
              InkWell(
                onTap: widget.detail ? null : detail,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (d['featured'] == true || d['pinned'] == true)
                      Text(
                        d['pinned'] == true ? '置顶' : '推荐精选',
                        style: TextStyle(
                          color: p.accentIcon,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    if (d['body'] != '')
                      Text(
                        d['body'],
                        maxLines: widget.detail ? null : 6,
                        overflow: widget.detail ? null : TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 16,
                          height: 1.6,
                        ),
                      ),
                    if ((d['mentions'] as List? ?? []).isNotEmpty)
                      Text(
                        [for (final u in d['mentions']) '@$u'].join(' '),
                        style: TextStyle(color: p.accentIcon),
                      ),
                  ],
                ),
              ),
              if (d['hub'] != null ||
                  d['format'] == '提问' ||
                  d['format'] == '连载')
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (d['hub'] != null)
                      _chip(
                        c,
                        d['hubName'],
                        () => go(
                          SquarePage(
                            title: d['hubName'],
                            hub: d['hub'],
                            channel: 'latest',
                          ),
                        ),
                        icon: d['sealed'] == true
                            ? Icons.lock
                            : Icons.hub_rounded,
                        active: true,
                      ),
                    if (d['top'] == true) const Text('置顶'),
                    if (d['fine'] == true) const Text('精华'),
                    if ((d['title'] ?? '') != '') Text(d['title']),
                    if (d['format'] == '提问')
                      Text(d['best'] == null ? '待解答' : '已解决'),
                    if (d['format'] == '连载')
                      _chip(
                        c,
                        d['subscribed'] == true ? '已订阅连载' : '订阅连载',
                        () async {
                          if (await _do(c, 'thread', {
                                'id': d['id'],
                                'kind': 'subscribe',
                                'on': d['subscribed'] != true,
                              }) &&
                              mounted) {
                            widget.refresh();
                          }
                        },
                      ),
                    if (d['manager'] == true)
                      _chip(c, '管理帖子', () async {
                        final options = {
                          d['top'] == true ? '取消置顶' : '圈内置顶': 'top',
                          d['fine'] == true ? '取消精华' : '设为精华': 'fine',
                          '移除违规帖': 'remove',
                        };
                        final choice = await _menu(
                          c,
                          '圈内管理',
                          options.keys.toList(),
                        );
                        if (choice == null || !c.mounted) return;
                        final k = options[choice]!;
                        if (k == 'remove' &&
                            await _prompt(c, '确认移除这篇帖子？', danger: true) ==
                                null) {
                          return;
                        }
                        if (c.mounted &&
                            await _do(c, 'thread', {
                              'kind': k,
                              'id': d['id'],
                              'on': d[k] != true,
                            }) &&
                            mounted) {
                          widget.refresh();
                        }
                      }),
                  ],
                ),
              if (widget.detail && d['hub'] != null) ...[
                if (d['flash'] != null &&
                    flash.current &&
                    flash.rooms[d['flash']] != null)
                  FlashTile(flash.rooms[d['flash']]!),
                if (a['user'] == _me ||
                    (d['ticket'] != null &&
                        (!flash.current ||
                            flash.rooms[d['flash']]?['state'] != 'live')))
                  _chip(
                    c,
                    a['user'] == _me
                        ? (d['flash'] == null ? '发起 24 小时闪聊' : '刷新入群邀请 · 10 分钟')
                        : '加入闪聊',
                    () => _flashDiscussion(c, d, widget.refresh),
                    icon: Icons.bolt,
                  ),
              ],
              if ((d['tags'] as List? ?? []).isNotEmpty)
                Wrap(
                  spacing: 10,
                  children: [
                    for (final t in d['tags'])
                      InkWell(
                        onTap: () => go(
                          SquarePage(title: '#$t', tag: t, channel: 'topic'),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          child: Text(
                            '#$t',
                            style: TextStyle(
                              color: p.accentIcon,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              if (d['run'] != null) _RunCard(d['run']),
              _media(d),
              if (d['source'] != null)
                ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  tileColor: p.softChipBg,
                  title: Text(
                    original == null
                        ? '原帖暂不可见'
                        : '@${original['author']['name']}',
                  ),
                  subtitle: original == null
                      ? null
                      : Text(
                          original['run'] != null
                              ? '消灭 BUG · ${original['run']['score']} 分'
                              : original['body'],
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                  onTap: original == null
                      ? null
                      : () => go(_Detail(d['source'])),
                ),
              if (d['options'] != null) poll(c),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Text(
                  [
                    _time(d['stamp']),
                    if (d['city'] != '') d['city'],
                    if (d['private'] == true) '仅关注者',
                    if (d['edited'] == true) '已编辑',
                  ].join(' · '),
                  style: TextStyle(
                    fontSize: 12,
                    color: p.textSecondary,
                    height: 1.5,
                  ),
                ),
              ),
              if (a['user'] != _me)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    icon: Image.asset(
                      'assets/images/points/star_shell.png',
                      width: 20,
                      height: 20,
                    ),
                    label: const Text('打赏'),
                    onPressed: () => _tip(c, d),
                  ),
                ),
              Divider(height: 1, color: p.divider),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                children: [
                  action(
                    Icons.repeat_rounded,
                    d['shares'] == 0 ? '转载' : d['shares'].toString(),
                    d['allowShare'] == true &&
                            (d['source'] == null || original != null)
                        ? () => go(SquareComposer(source: d))
                        : null,
                  ),
                  action(
                    Icons.chat_bubble_outline_rounded,
                    d['comments'] == 0 ? '评论' : d['comments'].toString(),
                    widget.detail
                        ? () => _comment(c, d, widget.refresh)
                        : detail,
                  ),
                  GestureDetector(
                    onLongPress: () async {
                      final v = await _menu(c, '选择回应', [
                        '❤️ 喜欢',
                        '😂 哈哈',
                        '👍 赞同',
                        '😮 惊讶',
                        '😢 难过',
                        '🔥 太强了',
                      ]);
                      if (v != null && mounted) act('like', v);
                    },
                    child: action(
                      liked ? Icons.favorite : Icons.favorite_border,
                      liked
                          ? d['liked']
                          : d['likes'] == 0
                          ? '赞'
                          : d['likes'].toString(),
                      () => act('like', liked ? '' : '赞'),
                      active: liked,
                    ),
                  ),
                  IconButton(
                    onPressed: () => act('save', saved ? '' : '默认收藏'),
                    tooltip: saved ? '取消收藏' : '收藏',
                    icon: Icon(
                      saved ? Icons.bookmark : Icons.bookmark_border,
                      color: saved ? p.accentIcon : p.textSecondary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> _comment(
  BuildContext c,
  Sq post,
  VoidCallback reload, [
  Sq? reply,
]) async {
  if (post['allowComment'] != true) {
    _toast(c, '作者已关闭评论');
    return;
  }
  final owner = _me;
  String value = '', path = '';
  bool busy = false;
  String error = '';
  final nonce = _nonce();
  final ok = await showAppSheet<bool>(
    context: c,
    builder: (s) => StatefulBuilder(
      builder: (s, update) => AppSheet(
        title: Text(reply == null ? '写评论' : '回复 ${reply['author']['name']}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              autofocus: true,
              maxLength: 400,
              maxLines: 4,
              onChanged: (v) => value = v,
              decoration: const InputDecoration(hintText: '友善交流，分享你的看法'),
            ),
            TextButton.icon(
              onPressed: busy
                  ? null
                  : () async {
                      if (path != '') {
                        update(() => path = '');
                        return;
                      }
                      try {
                        final f = await ImagePicker().pickImage(
                          source: ImageSource.gallery,
                          imageQuality: 80,
                          maxWidth: 1600,
                        );
                        if (f != null && s.mounted) update(() => path = f.path);
                      } catch (_) {
                        if (s.mounted) update(() => error = '未能选择图片');
                      }
                    },
              icon: const Icon(Icons.image_outlined),
              label: Text(path.isEmpty ? '附加图片' : '移除已选图片'),
            ),
            if (error != '')
              Text(error, style: TextStyle(color: _p(s).dangerFg)),
          ],
        ),
        actions: [
          AppModalAction(
            secondary: true,
            onPressed: busy ? null : () => Navigator.pop(s),
            child: const Text('取消'),
          ),
          AppModalAction(
            onPressed: busy
                ? null
                : () async {
                    if (path.isEmpty && value.trim().isEmpty) return;
                    update(() => busy = true);
                    try {
                      final files = [
                        if (path != '')
                          await _upload(path, false, owner, (_) {}),
                      ];
                      if (!s.mounted || owner != _me) return;
                      final res = await _api('comment', {
                        'body': value.trim(),
                        'media': files,
                        'id': post['id'],
                        'reply': ?reply?['id'],
                        'nonce': nonce,
                      });
                      if (s.mounted) {
                        if (res['pending'] == true) _toast(s, '已提交审核');
                        Navigator.pop(s, true);
                      }
                    } catch (e) {
                      if (s.mounted) {
                        update(() {
                          error = e.toString();
                          busy = false;
                        });
                      }
                    }
                  },
            child: Text(busy ? '发布中…' : '发布'),
          ),
        ],
      ),
    ),
  );
  if (ok == true && c.mounted) reload();
}

class _Detail extends StatefulWidget {
  const _Detail(this.id);
  final int id;
  @override
  State<_Detail> createState() => _DetailState();
}

class _DetailState extends State<_Detail> {
  Sq? post;
  final comments = <Sq>[];
  bool hot = false, busy = false, asc = false, only = false;
  int? jump;
  String marker = '';
  final _threadScroll = ScrollController();
  final _positions = <int, GlobalKey>{};
  bool _remember(ScrollEndNotification event) {
    if (event.depth != 0 ||
        hot ||
        only ||
        busy ||
        !_threadScroll.hasClients ||
        _threadScroll.offset <= 0) {
      return false;
    }
    int? id;
    double top = double.infinity;
    for (final e in _positions.entries) {
      final box = e.value.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;
      final y = box.localToGlobal(Offset.zero).dy;
      if (y >= MediaQuery.paddingOf(context).top + 40 &&
          y < top &&
          y < MediaQuery.sizeOf(context).height - 60) {
        id = e.key;
        top = y;
      }
    }
    if (id != null) {
      final floor = comments.where((v) => v['id'] == id).firstOrNull?['floor'];
      if (floor != null && marker != '$floor') {
        marker = '$floor';
        unawaited(
          _api('thread', {
            'kind': 'read',
            'id': widget.id,
            'comment': id,
          }).then<void>((_) {}).catchError((_) {}),
        );
      }
    }
    return false;
  }

  @override
  void dispose() {
    _threadScroll.dispose();
    super.dispose();
  }

  Future<void> floors() async {
    final choice = await _menu(context, '楼层浏览', [
      only ? '显示全部' : '只看楼主',
      asc ? '倒序浏览' : '正序浏览',
      '跳转楼层',
      if (marker.isNotEmpty) '继续阅读',
    ]);
    if (choice == null || !mounted) return;
    if (choice == '跳转楼层' || choice == '继续阅读') {
      jump = choice == '继续阅读'
          ? int.tryParse(marker)
          : int.tryParse(await _prompt(context, '跳转楼层', hint: '输入楼层编号') ?? '');
      if (jump == null || jump! < 1) return;
      asc = true;
      only = false;
    } else if (choice.contains('楼主') || choice == '显示全部') {
      only = !only;
    } else {
      asc = !asc;
    }
    hot = false;
    if (_threadScroll.hasClients) _threadScroll.jumpTo(0);
    load();
  }

  String error = '';
  int? before;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load({bool more = false}) async {
    if (busy || !mounted) return;
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final r = await _api('detail', {
        'id': widget.id,
        'asc': asc,
        'only': only,
        'floor': ?jump,
        if (more) 'before': before,
      });
      if (!mounted) return;
      if (!more) _positions.clear();
      marker = r['marker'] ?? '';
      jump = null;
      post = r['item'];
      before = (r['rows'] as List).length < 60 ? null : r['before'];
      if (!more) comments.clear();
      comments.addAll((r['rows'] as List).cast<Sq>());
      if (!more) {
        unawaited(
          _api('act', {
            'id': widget.id,
            'kind': 'view',
            'val': '1',
          }).then<void>((_) {}).catchError((_) {}),
        );
      }
    } catch (e) {
      if (jump != null && post != null) {
        jump = null;
        if (mounted) _toast(context, '未找到该楼层');
        return;
      }
      error = e.toString();
      post = null;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> menu(Sq x) async {
    final author = post!['author']['user'] == _me;
    final cmd = await _menu(context, '评论选项', [
      '举报评论',
      '记录阅读位置',
      if (author && post!['format'] == '提问' && x['author']['user'] != _me)
        '采纳回答',
      if (author) x['pinned'] == true ? '取消置顶' : '置顶',
      if (author || x['author']['user'] == _me) '删除评论',
    ]);
    if (cmd == null || !mounted) return;
    if (cmd == '采纳回答' || cmd == '记录阅读位置') {
      if (await _do(context, 'thread', {
            'kind': cmd == '采纳回答' ? 'best' : 'read',
            'id': widget.id,
            'comment': x['id'],
          }) &&
          mounted) {
        _toast(context, '已保存');
        load();
      }
      return;
    }
    if (cmd == '举报评论') {
      await _report(context, id: x['id']);
      return;
    }
    if (cmd == '删除评论' &&
        await _prompt(context, '删除这条评论？', danger: true) == null) {
      return;
    }
    if (mounted &&
        await _do(context, cmd == '删除评论' ? 'delete' : 'pin', {
          'id': x['id'],
          'on': x['pinned'] != true,
        })) {
      load();
    }
  }

  @override
  Widget build(BuildContext c) {
    final p = _p(c);
    final list = [...comments]
      ..sort(
        (a, b) => a['pinned'] == true && b['pinned'] != true
            ? -1
            : b['pinned'] == true && a['pinned'] != true
            ? 1
            : hot
            ? b['likes'].compareTo(a['likes'])
            : asc
            ? a['id'].compareTo(b['id'])
            : b['id'].compareTo(a['id']),
      );
    return JadeGlassPageScaffold(
      title: '帖子详情',
      body: post == null
          ? error == ''
                ? const Center(child: CircularProgressIndicator())
                : _empty(c, error, retry: load)
          : Column(
              children: [
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: load,
                    child: NotificationListener<ScrollEndNotification>(
                      onNotification: _remember,
                      child: ListView.builder(
                        controller: _threadScroll,
                        padding: const EdgeInsets.all(14),
                        itemCount: list.length + 2,
                        itemBuilder: (c, i) {
                          if (i == 0) return _Post(post!, load, detail: true);
                          if (i == 1) {
                            return Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: Text(
                                    '评论 ${post!['comments']}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: p.textPrimary,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => setState(() => hot = !hot),
                                  child: Text(hot ? '热门优先 ⇅' : '最新优先 ⇅'),
                                ),
                                IconButton(
                                  tooltip: '楼层浏览',
                                  onPressed: floors,
                                  icon: const Icon(Icons.format_list_numbered),
                                ),
                                if (before != null)
                                  TextButton(
                                    onPressed: () => load(more: true),
                                    child: const Text('更多'),
                                  ),
                              ],
                            );
                          }
                          final x = list[i - 2];
                          final a = x['author'];
                          return Padding(
                            key: _positions.putIfAbsent(
                              x['id'],
                              () => GlobalKey(),
                            ),
                            padding: EdgeInsets.only(
                              left: x['reply'] == null ? 0 : 22,
                              bottom: 9,
                            ),
                            child: JadeGlassCard(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      _avatar(c, a, size: 30),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          "${x['floor'] ?? i - 1}楼  ${x['id'] == post!['best'] ? '最佳回答 · ' : ''}${x['title'] ?? ''} ${x['pinned'] == true ? '置顶 · ' : ''}${a['name']}${post!['author']['user'] == a['user'] ? ' · 楼主' : ''}",
                                          style: TextStyle(
                                            color: p.accentIcon,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      IconButton(
                                        onPressed: () => menu(x),
                                        icon: const Icon(Icons.more_horiz),
                                      ),
                                    ],
                                  ),
                                  _signature(c, a),
                                  Container(
                                    margin: const EdgeInsets.symmetric(
                                      vertical: 6,
                                    ),
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(14),
                                      color: _style(a, 'bubble') == 0
                                          ? p.softChipBg
                                          : ShopSkin.suiteSpec(
                                              _style(a, 'bubble'),
                                            ).highlight.withValues(alpha: .14),
                                    ),
                                    child: Text(
                                      "${x['to'] == null ? '' : '回复 @${x['to']}　'}${x['body']}",
                                      style: TextStyle(
                                        color: p.textPrimary,
                                        height: 1.5,
                                      ),
                                    ),
                                  ),
                                  _media(x),
                                  Wrap(
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        _time(x['stamp']),
                                        style: TextStyle(
                                          color: p.textSecondary,
                                          fontSize: 12,
                                        ),
                                      ),
                                      TextButton(
                                        onPressed: () =>
                                            _comment(c, post!, load, x),
                                        child: const Text('回复'),
                                      ),
                                      TextButton(
                                        onPressed: () async {
                                          if (await _do(c, 'act', {
                                            'id': x['id'],
                                            'kind': 'like',
                                            'val': x['liked'] == '' ? '赞' : '',
                                          })) {
                                            load();
                                          }
                                        },
                                        child: Text(
                                          "${x['liked'] == '' ? '♡' : '♥'} ${x['likes']}",
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
                SafeArea(
                  top: false,
                  child: FilledButton.tonalIcon(
                    onPressed: post!['allowComment'] == true
                        ? () => _comment(c, post!, load)
                        : null,
                    icon: const Icon(Icons.edit_outlined),
                    label: Text(
                      post!['allowComment'] == true ? '写下你的评论' : '评论已关闭',
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

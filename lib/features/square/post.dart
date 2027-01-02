part of 'square.dart';

Future<void> _report(BuildContext c, {int? id, String? user}) async {
  final reason = await _prompt(
    c,
    '举报',
    hint: '说明问题，提交给管理员审核',
    quickOptions: const ['广告引流', '不友善言论', '违规内容', '不实信息'],
  );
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
    final p = _p(c);
    final action = await _showSqActionSheet(
      c,
      title: '关注与提醒',
      quick: const [
        _SqSheetAction(
          id: '特别关注 · 系统和站内提醒',
          label: '特别关注',
          icon: Icons.star_rounded,
          tint: Color(0xFFF59E0B),
        ),
        _SqSheetAction(
          id: '仅站内提醒',
          label: '站内提醒',
          icon: Icons.notifications_active_rounded,
          tint: Color(0xFF0EA5E9),
        ),
        _SqSheetAction(
          id: '只看关注频道',
          label: '安静关注',
          icon: Icons.visibility_rounded,
          tint: Color(0xFF14B8A6),
        ),
      ],
      rows: [
        _SqSheetAction(
          id: '取消关注',
          label: '取消关注',
          subtitle: '取消后将不再在关注页看到对方动态',
          icon: Icons.person_remove_rounded,
          tint: p.dangerFg,
          danger: true,
        ),
      ],
    );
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

Widget _followButton(
  BuildContext c,
  Sq a,
  VoidCallback refresh, {
  bool expand = false,
}) {
  final p = _p(c);
  final following = (a['follow'] ?? '') != '';
  final grad = _sqActionGradient(c);
  final label = switch (a['follow']) {
    'special' => '特别关注',
    'silent' => '免提醒',
    'normal' => '已关注',
    _ => '+ 关注',
  };
  return Material(
    color: Colors.transparent,
    child: InkWell(
      borderRadius: BorderRadius.circular(expand ? 14 : 999),
      onTap: () => _follow(c, a, refresh),
      child: Container(
        height: expand ? 42 : null,
        alignment: expand ? Alignment.center : null,
        padding: EdgeInsets.symmetric(
          horizontal: expand ? 16 : 12,
          vertical: expand ? 0 : 6,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(expand ? 14 : 999),
          gradient: following ? null : LinearGradient(colors: grad),
          color: following ? _sqFrostedFill(c) : null,
          border: Border.all(
            color: following
                ? _sqFrostedBorder(c)
                : Colors.white.withValues(alpha: p.isDark ? 0.25 : 0.42),
          ),
          boxShadow: following
              ? null
              : [
                  BoxShadow(
                    color: grad.first.withValues(alpha: p.isDark ? 0.34 : 0.24),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (following) ...[
              Icon(
                a['follow'] == 'special'
                    ? Icons.star_rounded
                    : Icons.check_rounded,
                size: 13.5,
                color: _sqAccentFg(c),
              ),
              const SizedBox(width: 3),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: following ? p.textPrimary : Colors.white,
                  fontSize: expand ? 14.5 : 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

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
      crossAxisSpacing: 6,
      mainAxisSpacing: 6,
      childAspectRatio: n == 1 ? 1.42 : 1,
      children: [
        for (final f in files)
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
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

  Future<void> manageHubPost() async {
    final k = await _showSqActionSheet(
      context,
      title: '圈内管理',
      quick: [
        _SqSheetAction(
          id: 'top',
          label: d['top'] == true ? '取消置顶' : '圈内置顶',
          icon: Icons.push_pin_rounded,
          tint: const Color(0xFF8B5CF6),
        ),
        _SqSheetAction(
          id: 'fine',
          label: d['fine'] == true ? '取消精华' : '设为精华',
          icon: Icons.workspace_premium_rounded,
          tint: const Color(0xFFF59E0B),
        ),
      ],
      rows: const [
        _SqSheetAction(
          id: 'remove',
          label: '移除违规帖',
          subtitle: '从当前星圈移除此帖子',
          icon: Icons.delete_sweep_rounded,
          tint: Color(0xFFE11D48),
          danger: true,
        ),
      ],
    );
    if (k == null || !mounted) return;
    if (k == 'remove' &&
        await _prompt(context, '确认移除这篇帖子？', danger: true) == null) {
      return;
    }
    if (mounted &&
        await _do(context, 'thread', {
          'kind': k,
          'id': d['id'],
          'on': d[k] != true,
        }) &&
        mounted) {
      widget.refresh();
    }
  }

  Future<void> more() async {
    final mine = a['user'] == _me;
    final saved = d['saved'] != '';
    final action = await _showSqActionSheet(
      context,
      title: '帖子选项',
      quick: [
        if (mine) ...[
          const _SqSheetAction(
            id: '编辑帖子',
            label: '编辑帖子',
            icon: Icons.edit_rounded,
            tint: Color(0xFF0EA5E9),
          ),
          _SqSheetAction(
            id: d['pinned'] == true ? '取消置顶' : '置顶帖子',
            label: d['pinned'] == true ? '取消置顶' : '置顶帖子',
            icon: Icons.push_pin_rounded,
            tint: const Color(0xFF8B5CF6),
          ),
        ],
        _SqSheetAction(
          id: saved ? '取消收藏' : '添加到收藏夹',
          label: saved ? '取消收藏' : '添加收藏',
          icon: saved
              ? Icons.bookmark_remove_rounded
              : Icons.bookmark_add_rounded,
          tint: const Color(0xFFF59E0B),
        ),
        const _SqSheetAction(
          id: '复制帖子编号',
          label: '复制编号',
          icon: Icons.tag_rounded,
          tint: Color(0xFF14B8A6),
        ),
        if (!mine)
          const _SqSheetAction(
            id: '不感兴趣',
            label: '不感兴趣',
            icon: Icons.visibility_off_rounded,
            tint: Color(0xFF64748B),
          ),
      ],
      rows: [
        if (mine)
          const _SqSheetAction(
            id: '删除帖子',
            label: '删除帖子',
            subtitle: '删除后不可恢复，转载将无法查看原文',
            icon: Icons.delete_outline_rounded,
            tint: Color(0xFFE11D48),
            danger: true,
          )
        else ...[
          const _SqSheetAction(
            id: '屏蔽作者',
            label: '屏蔽作者',
            subtitle: '不再推荐该作者内容并取消互关',
            icon: Icons.block_rounded,
            tint: Color(0xFFF97316),
          ),
          const _SqSheetAction(
            id: '举报帖子',
            label: '举报帖子',
            subtitle: '内容违规或不适，提交平台审核',
            icon: Icons.report_problem_rounded,
            tint: Color(0xFFE11D48),
            danger: true,
          ),
          const _SqSheetAction(
            id: '举报作者',
            label: '举报作者',
            subtitle: '账号异常或骚扰行为，提交审核',
            icon: Icons.flag_rounded,
            tint: Color(0xFFEC4899),
            danger: true,
          ),
        ],
      ],
    );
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
    final accent = _sqAccentFg(c);
    final grad = _sqActionGradient(c);
    final end = DateTime.now().millisecondsSinceEpoch >= d['until'];
    final old = (d['voted'] as List? ?? []).cast<int>();
    final selected = choices.isEmpty ? old : choices;
    final votesMap = d['votes'] as Map? ?? const {};
    int totalVotes = 0;
    for (var i = 0; i < options.length; i++) {
      totalVotes += (votesMap['$i'] as num?)?.toInt() ?? 0;
    }

    return Container(
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: _sqFrostedFill(c),
        border: Border.all(color: _sqFrostedBorder(c)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.poll_rounded, size: 15, color: accent),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  '${d['multi'] == true ? '多选投票' : '单选投票'} · ${end ? '已结束' : '${_time(d['until'])} 截止'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                '$totalVotes 票',
                style: TextStyle(
                  color: accent,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < options.length; i++)
            Builder(
              builder: (_) {
                final count = (votesMap['$i'] as num?)?.toInt() ?? 0;
                final ratio = totalVotes > 0 ? (count / totalVotes) : 0.0;
                final pct = (ratio * 100).round();
                final picked = selected.contains(i);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 7),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: end
                          ? null
                          : () => setState(() {
                              if (d['multi'] != true) choices.clear();
                              if (!choices.add(i)) choices.remove(i);
                            }),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            color: p.glassCardBg,
                            border: Border.all(
                              color: picked ? accent : _sqFrostedBorder(c),
                              width: picked ? 1.4 : 0.9,
                            ),
                          ),
                          child: Stack(
                            children: [
                              if (totalVotes > 0)
                                Positioned.fill(
                                  child: FractionallySizedBox(
                                    alignment: Alignment.centerLeft,
                                    widthFactor: ratio.clamp(0.0, 1.0),
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: grad.first.withValues(
                                          alpha: picked
                                              ? (p.isDark ? 0.30 : 0.18)
                                              : (p.isDark ? 0.15 : 0.09),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                  vertical: 9,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      picked
                                          ? Icons.check_circle_rounded
                                          : Icons.circle_outlined,
                                      size: 18,
                                      color: picked ? accent : p.textSecondary,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        options[i].toString(),
                                        style: TextStyle(
                                          color: p.textPrimary,
                                          fontWeight: picked
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      totalVotes > 0
                                          ? '$pct% ($count)'
                                          : '$count 票',
                                      style: TextStyle(
                                        color: picked ? accent : p.textSecondary,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          if (!end)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: JadePrimaryButton(
                gradientColors: grad,
                height: 38,
                borderRadius: 12,
                onPressed: choices.isEmpty ? null : () => act('vote', ''),
                child: Text(old.isEmpty ? '投票' : '更改投票'),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext c) {
    final p = _p(c);
    final skin = ShopSkin.of(c);
    final authorSuite = _authorSuiteId(a);
    final burstSuite = authorSuite > 0 ? authorSuite : skin.suite;
    final burstIcon = burstSuite > 0
        ? friendSuiteMotifIcon(ShopSkin.suiteSpec(burstSuite).ambientMotif)
        : Icons.auto_awesome;
    final burstColor = burstSuite > 0
        ? ShopSkin.suiteSpec(burstSuite).accent(p.isDark)
        : _sqAccentFg(c);
    final accent = _sqAccentFg(c);
    final original = d['original'];
    final liked = d['liked'] != '';
    final saved = d['saved'] != '';
    final metaLine = [
      _shortTime(d['stamp']),
      if ((d['category'] ?? '') != '') d['category'],
      if ((d['city'] ?? '') != '') d['city'],
      if (d['private'] == true) '仅关注者',
      if (d['edited'] == true) '已编辑',
    ].join(' · ');

    Widget action(
      IconData icon,
      String name,
      VoidCallback? onTap, {
      required Color tint,
      bool active = false,
      bool isHeart = false,
    }) {
      final fg = active ? tint : p.textSecondary;
      final iconColor = onTap == null
          ? p.textSecondary.withValues(alpha: 0.42)
          : active
          ? tint
          : tint.withValues(alpha: p.isDark ? 0.85 : 0.78);
      return Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              color: active
                  ? tint.withValues(alpha: p.isDark ? 0.22 : 0.12)
                  : Colors.transparent,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedSwitcher(
                  duration: MediaQuery.disableAnimationsOf(c)
                      ? Duration.zero
                      : const Duration(milliseconds: 380),
                  transitionBuilder: (child, anim) {
                    final core = ScaleTransition(
                      scale: anim.drive(CurveTween(curve: Curves.easeOutBack)),
                      child: child,
                    );
                    if (!isHeart ||
                        child.key != const ValueKey(Icons.favorite)) {
                      return core;
                    }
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
                                    color: burstColor.withValues(
                                      alpha: 0.48 * (1 - t),
                                    ),
                                    blurRadius: 12,
                                    spreadRadius: 6 * t,
                                  ),
                                ],
                              ),
                              child: heart,
                            ),
                            for (int j = 0; j < 6; j++)
                              Transform.translate(
                                offset: Offset.fromDirection(
                                  j * 2 * pi / 6 - 0.52,
                                  7 + 19 * t,
                                ),
                                child: Icon(
                                  burstIcon,
                                  size: 10,
                                  color: burstColor.withValues(alpha: 1 - t * t),
                                ),
                              ),
                          ],
                        );
                      },
                    );
                  },
                  child: Icon(
                    icon,
                    key: ValueKey(icon),
                    size: 18.5,
                    color: iconColor,
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  name,
                  style: TextStyle(
                    color: onTap == null
                        ? p.textSecondary.withValues(alpha: 0.45)
                        : fg,
                    fontSize: 13,
                    fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 13),
      child: _SuiteCardShell(
        suiteId: authorSuite,
        seed: d['id'] as int? ?? 0,
        padding: const EdgeInsets.fromLTRB(15, 14, 15, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => go(
                      SquarePage(
                        title: '作者主页',
                        user: a['user'],
                        channel: 'author',
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _avatar(c, a, size: 40),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 5,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  authorSuite > 0
                                      ? FriendSuiteNameText(
                                          name: _squareName(a['name'], a['user']),
                                          suiteId: authorSuite,
                                          isDark: p.isDark,
                                          fontSize: 15.5,
                                        )
                                      : Text(
                                          _squareName(a['name'], a['user']),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: p.textPrimary,
                                            fontWeight: FontWeight.w800,
                                            fontSize: 15.5,
                                          ),
                                        ),
                                  _signature(c, a),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                metaLine,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: p.textSecondary,
                                ),
                              ),
                              if ((a['verified'] ?? '') != '')
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(
                                    '✓ ${a['verified']}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: accent,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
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
                const SizedBox(width: 6),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (a['user'] != _me) _followButton(c, a, widget.refresh),
                    if (d['manager'] == true) ...[
                      const SizedBox(width: 5),
                      Tooltip(
                        message: '圈内管理',
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(999),
                            onTap: manageHubPost,
                            child: Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: accent.withValues(
                                  alpha: p.isDark ? 0.22 : 0.12,
                                ),
                                border: Border.all(
                                  color: accent.withValues(
                                    alpha: p.isDark ? 0.42 : 0.26,
                                  ),
                                ),
                              ),
                              child: Icon(
                                Icons.shield_rounded,
                                size: 15,
                                color: accent,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                    SizedBox(
                      width: 30,
                      height: 30,
                      child: IconButton(
                        padding: EdgeInsets.zero,
                        onPressed: more,
                        icon: Icon(
                          Icons.more_horiz_rounded,
                          size: 20,
                          color: p.textSecondary,
                        ),
                        tooltip: '帖子选项',
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: widget.detail ? null : detail,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (d['featured'] == true ||
                      d['pinned'] == true ||
                      d['top'] == true ||
                      d['fine'] == true ||
                      d['format'] == '提问' ||
                      (d['title'] ?? '') != '')
                    Padding(
                      padding: const EdgeInsets.only(bottom: 7),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 5,
                        children: [
                          if (d['pinned'] == true || d['top'] == true)
                            _sqBadge(
                              c,
                              '置顶',
                              icon: Icons.push_pin_rounded,
                              filled: true,
                            ),
                          if (d['featured'] == true)
                            _sqBadge(
                              c,
                              '推荐精选',
                              icon: Icons.auto_awesome_rounded,
                              color: const Color(0xFFF59E0B),
                            ),
                          if (d['fine'] == true)
                            _sqBadge(
                              c,
                              '精华',
                              icon: Icons.workspace_premium_rounded,
                              color: const Color(0xFFF59E0B),
                            ),
                          if (d['format'] == '提问')
                            _sqBadge(
                              c,
                              d['best'] == null ? '待解答' : '已解决',
                              icon: d['best'] == null
                                  ? Icons.help_outline_rounded
                                  : Icons.check_circle_rounded,
                              color: d['best'] == null
                                  ? const Color(0xFF0EA5E9)
                                  : const Color(0xFF10B981),
                            ),
                          if ((d['title'] ?? '') != '')
                            _sqBadge(
                              c,
                              d['title'].toString(),
                              color: const Color(0xFF8B5CF6),
                            ),
                        ],
                      ),
                    ),
                  if ((d['body'] ?? '') != '')
                    Text(
                      d['body'].toString(),
                      maxLines: widget.detail ? null : 6,
                      overflow: widget.detail ? null : TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 15.5,
                        height: 1.62,
                      ),
                    ),
                  if ((d['mentions'] as List? ?? []).isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        [for (final u in d['mentions']) '@$u'].join(' '),
                        style: TextStyle(
                          color: accent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (widget.detail && d['hub'] != null) ...[
              if (d['flash'] != null &&
                  flash.current &&
                  flash.rooms[d['flash']] != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: FlashTile(flash.rooms[d['flash']]!),
                ),
              if (a['user'] == _me ||
                  (d['ticket'] != null &&
                      (!flash.current ||
                          flash.rooms[d['flash']]?['state'] != 'live')))
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: _chip(
                      c,
                      a['user'] == _me
                          ? (d['flash'] == null
                              ? '发起 24 小时闪聊'
                              : '刷新入群邀请 · 10 分钟')
                          : '加入闪聊',
                      () => _flashDiscussion(c, d, widget.refresh),
                      icon: Icons.bolt_rounded,
                    ),
                  ),
                ),
            ],
            if (d['hub'] != null ||
                d['format'] == '连载' ||
                (d['tags'] as List? ?? []).isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (d['hub'] != null)
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: () => go(
                            SquarePage(
                              title: d['hubName'],
                              hub: d['hub'],
                              channel: 'latest',
                            ),
                          ),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8.5,
                              vertical: 3.5,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              color: accent.withValues(
                                alpha: p.isDark ? 0.18 : 0.10,
                              ),
                              border: Border.all(
                                color: accent.withValues(
                                  alpha: p.isDark ? 0.36 : 0.24,
                                ),
                                width: 0.85,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  d['sealed'] == true
                                      ? Icons.lock_rounded
                                      : Icons.hub_rounded,
                                  size: 12.5,
                                  color: accent,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    d['hubName'].toString(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: accent,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      height: 1.15,
                                    ),
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 13.5,
                                  color: accent.withValues(alpha: 0.82),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    if (d['format'] == '连载')
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: () async {
                            if (await _do(c, 'thread', {
                                  'id': d['id'],
                                  'kind': 'subscribe',
                                  'on': d['subscribed'] != true,
                                }) &&
                                mounted) {
                              widget.refresh();
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8.5,
                              vertical: 3.5,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              color: const Color(0xFF8B5CF6).withValues(
                                alpha: d['subscribed'] == true
                                    ? (p.isDark ? 0.26 : 0.16)
                                    : (p.isDark ? 0.16 : 0.09),
                              ),
                              border: Border.all(
                                color: const Color(0xFF8B5CF6).withValues(
                                  alpha: 0.30,
                                ),
                                width: 0.85,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.auto_stories_rounded,
                                  size: 12,
                                  color: p.isDark
                                      ? const Color(0xFFC4B5FD)
                                      : const Color(0xFF7C3AED),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  d['subscribed'] == true ? '已订阅连载' : '订阅连载',
                                  style: TextStyle(
                                    color: p.isDark
                                        ? const Color(0xFFC4B5FD)
                                        : const Color(0xFF7C3AED),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    height: 1.15,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    for (final t in (d['tags'] as List? ?? const []))
                      InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () => go(
                          SquarePage(title: '#$t', tag: t, channel: 'topic'),
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8.5,
                            vertical: 3.5,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            color: accent.withValues(
                              alpha: p.isDark ? 0.14 : 0.08,
                            ),
                          ),
                          child: Text(
                            '#$t',
                            style: TextStyle(
                              color: accent,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              height: 1.15,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            if (d['run'] != null) _RunCard(d['run']),
            _media(d),
            if (d['source'] != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: original == null
                      ? null
                      : () => go(_Detail(d['source'])),
                  child: Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: _sqFrostedFill(c),
                      border: Border.all(color: _sqFrostedBorder(c)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          original == null
                              ? '原帖暂不可见'
                              : '@${original['author']['name']}',
                          style: TextStyle(
                            color: accent,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                        if (original != null) ...[
                          const SizedBox(height: 3),
                          Text(
                            original['run'] != null
                                ? '消灭 BUG · ${original['run']['score']} 分'
                                : original['body'].toString(),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 13,
                              height: 1.45,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            if (d['options'] != null) poll(c),
            const SizedBox(height: 8),
            Divider(height: 1, color: p.divider),
            Padding(
              padding: const EdgeInsets.only(top: 5, bottom: 2),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 2,
                runSpacing: 4,
                children: [
                  action(
                    Icons.repeat_rounded,
                    d['shares'] == 0 ? '转载' : d['shares'].toString(),
                    d['allowShare'] == true &&
                            (d['source'] == null || original != null)
                        ? () => go(SquareComposer(source: d))
                        : null,
                    tint: const Color(0xFF14B8A6),
                  ),
                  action(
                    Icons.chat_bubble_rounded,
                    d['comments'] == 0 ? '评论' : d['comments'].toString(),
                    widget.detail
                        ? () => _comment(c, d, widget.refresh)
                        : detail,
                    tint: const Color(0xFF0EA5E9),
                  ),
                  GestureDetector(
                    onLongPress: () async {
                      const reactions = <(String, String, String, Color)>[
                        ('❤️ 喜欢', '❤️', '喜欢', Color(0xFFEC4899)),
                        ('😂 哈哈', '😂', '哈哈', Color(0xFFF59E0B)),
                        ('👍 赞同', '👍', '赞同', Color(0xFF0EA5E9)),
                        ('😮 惊讶', '😮', '惊讶', Color(0xFF8B5CF6)),
                        ('😢 难过', '😢', '难过', Color(0xFF6366F1)),
                        ('🔥 太强了', '🔥', '太强了', Color(0xFFF97316)),
                      ];
                      final v = await showAppSheet<String>(
                        context: c,
                        builder: (s) {
                          final sp = _p(s);
                          final current = d['liked']?.toString() ?? '';
                          return AppSheet(
                            title: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '选择回应',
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
                            content: LayoutBuilder(
                              builder: (_, box) {
                                final w = (box.maxWidth - 18) / 3;
                                return Wrap(
                                  spacing: 9,
                                  runSpacing: 9,
                                  children: [
                                    for (final r in reactions)
                                      SizedBox(
                                        width: w,
                                        child: Material(
                                          color: Colors.transparent,
                                          child: InkWell(
                                            borderRadius: BorderRadius.circular(
                                              16,
                                            ),
                                            onTap: () => Navigator.pop(s, r.$1),
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    vertical: 12,
                                                    horizontal: 6,
                                                  ),
                                              decoration: BoxDecoration(
                                                borderRadius:
                                                    BorderRadius.circular(16),
                                                color: current == r.$1
                                                    ? r.$4.withValues(
                                                        alpha: sp.isDark
                                                            ? 0.28
                                                            : 0.16,
                                                      )
                                                    : _sqFrostedFill(s),
                                                border: Border.all(
                                                  color: current == r.$1
                                                      ? r.$4
                                                      : _sqFrostedBorder(s),
                                                  width: current == r.$1
                                                      ? 1.5
                                                      : 1.0,
                                                ),
                                              ),
                                              child: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(
                                                    r.$2,
                                                    style: const TextStyle(
                                                      fontSize: 26,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 5),
                                                  Text(
                                                    r.$3,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      color: current == r.$1
                                                          ? r.$4
                                                          : sp.textPrimary,
                                                      fontSize: 12.5,
                                                      fontWeight:
                                                          FontWeight.w700,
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
                            ),
                          );
                        },
                      );
                      if (v != null && mounted) act('like', v);
                    },
                    child: action(
                      liked ? Icons.favorite : Icons.favorite_border,
                      liked
                          ? d['liked'].toString()
                          : d['likes'] == 0
                          ? '赞'
                          : d['likes'].toString(),
                      () => act('like', liked ? '' : '赞'),
                      tint: const Color(0xFFEC4899),
                      active: liked,
                      isHeart: true,
                    ),
                  ),
                  Tooltip(
                    message: saved ? '取消收藏' : '收藏',
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () => act('save', saved ? '' : '默认收藏'),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.all(6.5),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: saved
                                ? const Color(0xFFF59E0B)
                                    .withValues(alpha: p.isDark ? 0.24 : 0.14)
                                : Colors.transparent,
                          ),
                          child: Icon(
                            saved
                                ? Icons.bookmark_rounded
                                : Icons.bookmark_border_rounded,
                            size: 19,
                            color: saved
                                ? const Color(0xFFF59E0B)
                                : const Color(0xFFF59E0B).withValues(
                                    alpha: p.isDark ? 0.80 : 0.72,
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (a['user'] != _me)
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () => _tip(c, d),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10.5,
                            vertical: 5.5,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            gradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [Color(0xFFF59E0B), Color(0xFFEA580C)],
                            ),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.35),
                              width: 0.9,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFFF59E0B).withValues(
                                  alpha: p.isDark ? 0.36 : 0.26,
                                ),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Image.asset(
                                'assets/images/points/star_shell.png',
                                width: 15.5,
                                height: 15.5,
                              ),
                              const SizedBox(width: 4),
                              const Text(
                                '打赏',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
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
      builder: (s, update) {
        final sp = _p(s);
        final accent = _sqAccentFg(s);
        final grad = _sqActionGradient(s);
        final replyLabel = reply == null
            ? '写评论'
            : '回复 ${_squareName(reply['author']['name'], reply['author']['user'])}';
        final canSend = !busy && (path.isNotEmpty || value.trim().isNotEmpty);

        return AppSheet(
          title: Row(
            children: [
              _sqGlowSquircle(
                icon: reply == null
                    ? Icons.chat_bubble_rounded
                    : Icons.reply_rounded,
                tint: grad.first,
                tintEnd: grad.last,
                size: 30,
                iconSize: 15.5,
                radius: 10,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  replyLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: sp.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              JadeGlassCircleButton(
                icon: Icons.close_rounded,
                size: 32,
                iconSize: 17,
                tooltip: '取消',
                onPressed: busy ? null : () => Navigator.pop(s),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(13, 10, 13, 8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  color: sp.isDark
                      ? Colors.black.withValues(alpha: 0.24)
                      : Colors.white.withValues(alpha: 0.86),
                  border: Border.all(
                    color: accent.withValues(alpha: sp.isDark ? 0.36 : 0.28),
                    width: 1.2,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      autofocus: true,
                      maxLength: 400,
                      minLines: 3,
                      maxLines: 5,
                      onTapOutside: (_) =>
                          FocusManager.instance.primaryFocus?.unfocus(),
                      onChanged: (v) => update(() => value = v),
                      style: TextStyle(
                        color: sp.textPrimary,
                        fontSize: 14.5,
                        height: 1.5,
                      ),
                      decoration: InputDecoration(
                        hintText: '友善交流，分享你的看法…',
                        hintStyle: TextStyle(
                          color: sp.textSecondary.withValues(alpha: 0.85),
                        ),
                        counterText: '',
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        if (path.isNotEmpty)
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Image.file(
                                  File(path),
                                  width: 56,
                                  height: 56,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => Container(
                                    width: 56,
                                    height: 56,
                                    color: _sqFrostedFill(s),
                                    child: Icon(
                                      Icons.image_rounded,
                                      color: accent,
                                    ),
                                  ),
                                ),
                              ),
                              Positioned(
                                top: -6,
                                right: -6,
                                child: GestureDetector(
                                  onTap: busy
                                      ? null
                                      : () => update(() => path = ''),
                                  child: Container(
                                    width: 20,
                                    height: 20,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Colors.black.withValues(
                                        alpha: 0.72,
                                      ),
                                      border: Border.all(
                                        color: Colors.white,
                                        width: 1.2,
                                      ),
                                    ),
                                    child: const Icon(
                                      Icons.close_rounded,
                                      size: 12,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        const Spacer(),
                        Text(
                          '${value.length} / 400',
                          style: TextStyle(
                            color: sp.textSecondary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (error != '')
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    error,
                    style: TextStyle(color: sp.dangerFg, fontSize: 12.5),
                  ),
                ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _chip(
                    s,
                    path.isEmpty ? '附加图片' : '移除已选图片',
                    busy
                        ? () {}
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
                              if (f != null && s.mounted) {
                                update(() => path = f.path);
                              }
                            } catch (_) {
                              if (s.mounted) update(() => error = '未能选择图片');
                            }
                          },
                    active: path.isNotEmpty,
                    icon: Icons.image_rounded,
                    iconColor: const Color(0xFF10B981),
                  ),
                  const Spacer(),
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: !canSend
                          ? null
                          : () async {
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
                                  if (res['pending'] == true) {
                                    _toast(s, '已提交审核');
                                  }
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
                      child: Ink(
                        height: 38,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: canSend
                                ? grad
                                : [
                                    grad.first.withValues(alpha: 0.42),
                                    grad.last.withValues(alpha: 0.42),
                                  ],
                          ),
                          boxShadow: [
                            if (canSend)
                              BoxShadow(
                                color: grad.first.withValues(alpha: 0.30),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (busy)
                              const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            else
                              const Icon(
                                Icons.send_rounded,
                                size: 15,
                                color: Colors.white,
                              ),
                            const SizedBox(width: 6),
                            Text(
                              busy ? '发布中…' : '发布',
                              style: const TextStyle(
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
                ],
              ),
            ],
          ),
        );
      },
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
    final choice = await _showSqActionSheet(
      context,
      title: '楼层浏览',
      quick: [
        _SqSheetAction(
          id: only ? '显示全部' : '只看楼主',
          label: only ? '显示全部' : '只看楼主',
          icon: only ? Icons.forum_rounded : Icons.person_pin_rounded,
          tint: const Color(0xFF0EA5E9),
        ),
        _SqSheetAction(
          id: asc ? '倒序浏览' : '正序浏览',
          label: asc ? '倒序浏览' : '正序浏览',
          icon: Icons.swap_vert_rounded,
          tint: const Color(0xFF8B5CF6),
        ),
        const _SqSheetAction(
          id: '跳转楼层',
          label: '跳转楼层',
          icon: Icons.layers_rounded,
          tint: Color(0xFFF59E0B),
        ),
        if (marker.isNotEmpty)
          const _SqSheetAction(
            id: '继续阅读',
            label: '继续阅读',
            icon: Icons.bookmark_added_rounded,
            tint: Color(0xFF10B981),
          ),
      ],
      rows: const [],
    );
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

  String replyText(Sq x) {
    if (x['reply'] == null && x['to'] == null && x['toName'] == null) {
      return x['body'] ?? '';
    }
    // Older servers return an account in "to". Only use a nickname for display.
    final parent = comments.where((v) => v['id'] == x['reply']).firstOrNull;
    final author = parent?['author'];
    final name = (x['toName'] ?? author?['name'] ?? '').toString().trim();
    final label = _squareName(name, x['to'] ?? author?['user']);
    return "回复 @$label　${x['body']}";
  }

  Future<void> menu(Sq x) async {
    final author = post!['author']['user'] == _me;
    final mine = x['author']['user'] == _me;
    final commentBody = (x['body'] ?? '').toString().trim();
    final pinLabel = x['pinned'] == true ? '取消置顶' : '置顶';
    final p = _p(context);

    final cmd = await _showSqActionSheet(
      context,
      title: '评论选项',
      quick: [
        const _SqSheetAction(
          id: '记录阅读位置',
          label: '记录阅读位置',
          icon: Icons.bookmark_added_rounded,
          tint: Color(0xFF0EA5E9),
        ),
        if (commentBody.isNotEmpty)
          const _SqSheetAction(
            id: '复制评论',
            label: '复制评论',
            icon: Icons.copy_rounded,
            tint: Color(0xFF8B5CF6),
          ),
        if (author && post!['format'] == '提问' && !mine)
          const _SqSheetAction(
            id: '采纳回答',
            label: '采纳回答',
            icon: Icons.verified_rounded,
            tint: Color(0xFF10B981),
          ),
        if (author)
          _SqSheetAction(
            id: pinLabel,
            label: pinLabel,
            icon: Icons.push_pin_rounded,
            tint: const Color(0xFFF59E0B),
          ),
      ],
      rows: [
        if (!mine)
          const _SqSheetAction(
            id: '举报评论',
            label: '举报评论',
            subtitle: '反馈违规或不当内容',
            icon: Icons.flag_rounded,
            tint: Color(0xFFF97316),
          ),
        if (author || mine)
          _SqSheetAction(
            id: '删除评论',
            label: '删除评论',
            subtitle: '删除后该评论将不可恢复',
            icon: Icons.delete_outline_rounded,
            tint: p.dangerFg,
            danger: true,
          ),
      ],
    );
    if (cmd == null || !mounted) return;
    if (cmd == '复制评论') {
      await Clipboard.setData(ClipboardData(text: commentBody));
      if (mounted) _toast(context, '已复制评论内容');
      return;
    }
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
    final accent = _sqAccentFg(c);
    final grad = _sqActionGradient(c);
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
    return _SquarePulseScope(
      child: JadeGlassPageScaffold(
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
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
                          itemCount: list.length + 2,
                          itemBuilder: (c, i) {
                            if (i == 0) {
                              return _Post(post!, load, detail: true);
                            }
                            if (i == 1) {
                              return Padding(
                                padding: const EdgeInsets.only(
                                  top: 2,
                                  bottom: 10,
                                ),
                                child: Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    Text(
                                      '评论 ${post!['comments']}',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        color: p.textPrimary,
                                      ),
                                    ),
                                    Wrap(
                                      spacing: 7,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        _sqSegmentedBar<bool>(
                                          c,
                                          items: const [
                                            (true, '热门'),
                                            (false, '最新'),
                                          ],
                                          icons: const {
                                            true: Icons
                                                .local_fire_department_rounded,
                                            false: Icons.schedule_rounded,
                                          },
                                          selected: hot,
                                          onSelect: (v) {
                                            if (busy) return;
                                            setState(() {
                                              hot = v;
                                              asc = false;
                                              jump = null;
                                            });
                                            load();
                                          },
                                        ),
                                        JadeGlassCircleButton(
                                          icon:
                                              Icons.format_list_numbered_rounded,
                                          tooltip: '楼层浏览',
                                          onPressed: floors,
                                          size: 32,
                                          iconSize: 17,
                                        ),
                                        if (before != null)
                                          _chip(
                                            c,
                                            '更多',
                                            () => load(more: true),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              );
                            }
                            final x = list[i - 2];
                            final a = x['author'];
                            final floor = x['floor'] ?? i - 1;
                            final isBest = x['id'] == post!['best'];
                            final isOp = post!['author']['user'] == a['user'];
                            final bubbleStyle = _style(a, 'bubble');
                            final commentSuite = _authorSuiteId(a);
                            final bubbleTint = bubbleStyle > 0
                                ? ShopSkin.suiteSpec(bubbleStyle)
                                    .accent(p.isDark)
                                : null;
                            return Padding(
                              key: _positions.putIfAbsent(
                                x['id'],
                                () => GlobalKey(),
                              ),
                              padding: EdgeInsets.only(
                                left: x['reply'] == null ? 0 : 20,
                                bottom: 10,
                              ),
                              child: _SuiteCardShell(
                                suiteId: commentSuite,
                                seed: x['id'] as int? ?? i,
                                borderRadius: 18,
                                padding: const EdgeInsets.fromLTRB(
                                  12,
                                  11,
                                  12,
                                  6,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        _avatar(c, a, size: 32),
                                        const SizedBox(width: 9),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Wrap(
                                                spacing: 5,
                                                runSpacing: 4,
                                                crossAxisAlignment:
                                                    WrapCrossAlignment.center,
                                                children: [
                                                  commentSuite > 0
                                                      ? FriendSuiteNameText(
                                                          name: _squareName(a['name'], a['user']),
                                                          suiteId: commentSuite,
                                                          isDark: p.isDark,
                                                          fontSize: 14,
                                                        )
                                                      : Text(
                                                          _squareName(a['name'], a['user']),
                                                          style: TextStyle(
                                                            color:
                                                                p.textPrimary,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            fontSize: 14,
                                                          ),
                                                        ),
                                                  _sqBadge(
                                                    c,
                                                    '#$floor楼',
                                                    color: p.textSecondary,
                                                  ),
                                                  if (isOp)
                                                    _sqBadge(
                                                      c,
                                                      '楼主',
                                                      filled: true,
                                                    ),
                                                  if (isBest)
                                                    _sqBadge(
                                                      c,
                                                      '最佳回答',
                                                      icon: Icons
                                                          .check_circle_rounded,
                                                      color: const Color(
                                                        0xFF10B981,
                                                      ),
                                                    ),
                                                  if (x['pinned'] == true)
                                                    _sqBadge(
                                                      c,
                                                      '置顶',
                                                      color: const Color(
                                                        0xFFF59E0B,
                                                      ),
                                                    ),
                                                  if ((x['title'] ?? '') != '')
                                                    _sqBadge(
                                                      c,
                                                      x['title'].toString(),
                                                      color: const Color(
                                                        0xFF8B5CF6,
                                                      ),
                                                    ),
                                                ],
                                              ),
                                              const SizedBox(height: 3),
                                              _signature(c, a),
                                            ],
                                          ),
                                        ),
                                        SizedBox(
                                          width: 30,
                                          height: 30,
                                          child: IconButton(
                                            tooltip: '评论选项',
                                            padding: EdgeInsets.zero,
                                            onPressed: () => menu(x),
                                            icon: Icon(
                                              Icons.more_horiz_rounded,
                                              size: 19,
                                              color: p.textSecondary,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    Container(
                                      margin: const EdgeInsets.only(
                                        top: 8,
                                        bottom: 4,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 11,
                                        vertical: 9,
                                      ),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(14),
                                        color: bubbleTint == null
                                            ? _sqFrostedFill(c)
                                            : bubbleTint.withValues(
                                                alpha: p.isDark ? 0.16 : 0.10,
                                              ),
                                        border: bubbleTint == null
                                            ? null
                                            : Border.all(
                                                color: bubbleTint.withValues(
                                                  alpha: 0.28,
                                                ),
                                              ),
                                      ),
                                      child: Text(
                                        replyText(x),
                                        style: TextStyle(
                                          color: p.textPrimary,
                                          height: 1.55,
                                        ),
                                      ),
                                    ),
                                    _media(x),
                                    Wrap(
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      spacing: 6,
                                      children: [
                                        Text(
                                          _time(x['stamp']),
                                          style: TextStyle(
                                            color: p.textSecondary,
                                            fontSize: 11.5,
                                          ),
                                        ),
                                        TextButton(
                                          style: TextButton.styleFrom(
                                            minimumSize: const Size(36, 32),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                            ),
                                            tapTargetSize: MaterialTapTargetSize
                                                .shrinkWrap,
                                          ),
                                          onPressed: () =>
                                              _comment(c, post!, load, x),
                                          child: const Text('回复'),
                                        ),
                                        TextButton.icon(
                                          style: TextButton.styleFrom(
                                            minimumSize: const Size(36, 32),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                            ),
                                            foregroundColor: x['liked'] == ''
                                                ? p.textSecondary
                                                : accent,
                                            tapTargetSize: MaterialTapTargetSize
                                                .shrinkWrap,
                                          ),
                                          onPressed: () async {
                                            if (await _do(c, 'act', {
                                              'id': x['id'],
                                              'kind': 'like',
                                              'val': x['liked'] == ''
                                                  ? '赞'
                                                  : '',
                                            })) {
                                              load();
                                            }
                                          },
                                          icon: Icon(
                                            x['liked'] == ''
                                                ? Icons.favorite_border_rounded
                                                : Icons.favorite_rounded,
                                            size: 15,
                                          ),
                                          label: Text('${x['likes']}'),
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
                  Container(
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
                    decoration: BoxDecoration(
                      color: p.glassCardBg,
                      border: Border(top: BorderSide(color: p.divider)),
                    ),
                    child: SafeArea(
                      top: false,
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: post!['allowComment'] == true
                              ? () => _comment(c, post!, load)
                              : null,
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(14, 7, 7, 7),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              color: _sqFrostedFill(c),
                              border: Border.all(color: _sqFrostedBorder(c)),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.edit_outlined,
                                  size: 17,
                                  color: post!['allowComment'] == true
                                      ? accent
                                      : p.textSecondary,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    post!['allowComment'] == true
                                        ? '写下你的评论'
                                        : '评论已关闭',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: p.textSecondary,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                if (post!['allowComment'] == true) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(999),
                                      gradient: LinearGradient(colors: grad),
                                    ),
                                    child: const Text(
                                      '发送',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

part of 'square.dart';

const _heroes = ['小码', '流光', '铁壁', '幽灵', '雷霆', '零号', '赤霄', '霜璃', '帝曜'];
const _levels = ['初见', '新芽', '微光', '新星', '星耀', '星河'];
const _covers = ['晨雾', '极光', '星轨', '远征', '落樱', '熔岩', '碧海', '鎏金'];
const _coverSubtitles = [
  '柔雾浅光',
  '星云极光',
  '深空星轨',
  '远征星图',
  '粉樱流光',
  '炽热熔岩',
  '清透海波',
  '暖金浮雕',
];
const _coverIcons = [
  Icons.wb_twilight_rounded,
  Icons.auto_awesome_rounded,
  Icons.public_rounded,
  Icons.rocket_launch_rounded,
  Icons.local_florist_rounded,
  Icons.local_fire_department_rounded,
  Icons.waves_rounded,
  Icons.workspace_premium_rounded,
];
int _style(Sq a, String key) => a['fx'] == false ? 0 : (a[key] as int? ?? 0);

Widget _signature(BuildContext c, Sq a) {
  final p = _p(c);
  final lv = (a['level'] as int? ?? 1).clamp(1, 6);
  final official = (a['official'] ?? '').toString();
  final suiteId = _authorSuiteId(a);
  return Wrap(
    spacing: 5,
    runSpacing: 4,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      _sqBadge(
        c,
        'Lv.$lv · ${_levels[lv - 1]}',
        color: _sqAccentFg(c),
      ),
      if (suiteId > 0)
        FriendSuiteBadgePill(suiteId: suiteId, isDark: p.isDark),
      if (official.isNotEmpty)
        _sqBadge(
          c,
          '官方 · $official',
          icon: Icons.verified_rounded,
          color: const Color(0xFF0EA5E9),
        ),
    ],
  );
}

/// Shared Scheme B artistic wallpaper canvas with rich per-cover vector art,
/// suite ambient effects, and contrast scrim so white text & pills always pop.
Widget _authorWallpaperBox(
  BuildContext c,
  Sq a, {
  required Widget child,
  BorderRadius? borderRadius,
}) {
  final p = _p(c);
  final cover = (a['cover'] as int? ?? 0).clamp(0, _covers.length - 1);
  final suiteId =
      _authorSuiteId(a) > 0 ? _authorSuiteId(a) : ShopSkin.of(c).suite;
  final spec = ShopSkin.suiteSpec(suiteId);
  final grad = _sqActionGradient(c);
  final pulse = _SquarePulseScope.maybeOf(c);
  final colors = _sqCoverGradient(c, cover);
  final lightCover = cover == 0 && !p.isDark;

  Widget box = DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: colors,
      ),
    ),
    child: Stack(
      children: [
        if (cover == 3)
          Positioned.fill(
            child: Image.asset(
              'assets/games/bug_hunter/cover.webp',
              fit: BoxFit.cover,
              opacity: const AlwaysStoppedAnimation(0.58),
            ),
          ),
        Positioned.fill(
          child: CustomPaint(
            painter: _SqCoverArtPainter(
              cover: cover,
              accent: grad.first,
              accentEnd: grad.last,
              highlight: spec.highlight,
              isDark: true,
            ),
          ),
        ),
        if (a['fx'] != false && suiteId > 0)
          Positioned.fill(
            child: IgnorePointer(
              child: Opacity(
                opacity: 0.48,
                child: ShopSuiteAmbientLayer(suite: suiteId),
              ),
            ),
          ),
        if (a['fx'] != false && suiteId > 0)
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: _SuiteShimmerRibbon(
              suiteId: suiteId,
              isDark: true,
              pulse: pulse,
            ),
          ),
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: lightCover
                      ? [
                          const Color(0x52122638),
                          const Color(0x7814273A),
                          const Color(0xB30F1E2E),
                        ]
                      : [
                          const Color(0x1F09111E),
                          const Color(0x2E09111E),
                          const Color(0x6609111E),
                        ],
                ),
              ),
            ),
          ),
        ),
        child,
      ],
    ),
  );

  if (borderRadius != null) {
    box = ClipRRect(borderRadius: borderRadius, child: box);
  }
  return box;
}

class _EditProfile extends StatefulWidget {
  const _EditProfile(this.author);
  final Sq author;
  @override
  State<_EditProfile> createState() => _EditProfileState();
}

class _EditProfileState extends State<_EditProfile> {
  late Sq a = {...widget.author};
  late final TextEditingController bioCtrl = TextEditingController(
    text: (widget.author['bio'] ?? '').toString(),
  );
  int tab = 0; // 0: 封面与特效, 1: 简介与成长
  bool saving = false;

  @override
  void dispose() {
    bioCtrl.dispose();
    super.dispose();
  }

  void _unfocus() => FocusManager.instance.primaryFocus?.unfocus();

  void _reset() {
    _unfocus();
    setState(() {
      a = {...widget.author};
      bioCtrl.text = (widget.author['bio'] ?? '').toString();
    });
  }

  Widget _pinnedPreview(BuildContext c) {
    final cover = (a['cover'] as int? ?? 0).clamp(0, _covers.length - 1);
    final lv = (a['level'] as int? ?? 1).clamp(1, 6);
    final suiteId = _authorSuiteId(a);
    final suiteLabel = suiteId > 0 ? friendSuiteDisplayName(suiteId) : '';
    final fxOn = a['fx'] != false;
    final bioText = (a['bio'] ?? '').toString().trim();

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.16),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: _authorWallpaperBox(
        c,
        a,
        borderRadius: BorderRadius.circular(22),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      color: Colors.white.withValues(alpha: 0.20),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.30),
                      ),
                    ),
                    child: const Text(
                      '吸顶实时预览',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Flexible(
                    child: Text(
                      '${_covers[cover]} · ${fxOn ? '特效已开' : '特效已关'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.90),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 11),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(2.5),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.55),
                        width: 1.5,
                      ),
                    ),
                    child: _avatar(c, a, size: 54),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          (a['name'] ?? a['user'] ?? '').toString(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17.5,
                            fontWeight: FontWeight.w900,
                            shadows: [
                              Shadow(
                                color: Color(0x44000000),
                                blurRadius: 8,
                                offset: Offset(0, 1),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          suiteLabel.isEmpty
                              ? 'Lv.$lv · ${_levels[lv - 1]}'
                              : 'Lv.$lv · ${_levels[lv - 1]} · $suiteLabel',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.88),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (bioText.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            bioText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.82),
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ],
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

  Widget _coverBigCard(BuildContext c, int i) {
    final p = _p(c);
    final accent = _sqAccentFg(c);
    final grad = _sqActionGradient(c);
    final selected = (a['cover'] as int? ?? 0).clamp(0, _covers.length - 1) == i;
    final colors = _sqCoverGradient(c, i);
    final lightTile = i == 0 && !p.isDark;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          _unfocus();
          setState(() => a['cover'] = i);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 170),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: selected
                ? (p.isDark
                    ? grad.first.withValues(alpha: 0.22)
                    : Colors.white.withValues(alpha: 0.94))
                : _sqFrostedFill(c),
            border: Border.all(
              color: selected ? accent : _sqFrostedBorder(c),
              width: selected ? 1.8 : 1.0,
            ),
            boxShadow: [
              if (selected)
                BoxShadow(
                  color: grad.first.withValues(alpha: p.isDark ? 0.28 : 0.18),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 54,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: colors,
                        ),
                      ),
                    ),
                    CustomPaint(
                      painter: _SqCoverArtPainter(
                        cover: i,
                        accent: grad.first,
                        accentEnd: grad.last,
                        highlight: Colors.white,
                        isDark: true,
                      ),
                    ),
                    if (lightTile)
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0x140E2233), Color(0x520E2233)],
                          ),
                        ),
                      ),
                    Positioned(
                      left: 9,
                      bottom: 6,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _coverIcons[i],
                            size: 13.5,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _covers[i],
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              shadows: [
                                Shadow(color: Color(0x55000000), blurRadius: 4),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (selected)
                      Positioned(
                        top: 6,
                        right: 6,
                        child: Container(
                          width: 19,
                          height: 19,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(colors: grad),
                            border: Border.all(color: Colors.white, width: 1.5),
                          ),
                          child: const Icon(
                            Icons.check_rounded,
                            size: 12,
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
                child: Text(
                  selected ? '${_coverSubtitles[i]} · 当前' : _coverSubtitles[i],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? accent : p.textSecondary,
                    fontSize: 11.5,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tabPill(
    BuildContext c, {
    required int index,
    required IconData icon,
    required String label,
  }) {
    final p = _p(c);
    final grad = _sqActionGradient(c);
    final active = tab == index;
    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            _unfocus();
            setState(() => tab = index);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 170),
            height: 36,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              gradient: active
                  ? LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: grad,
                    )
                  : null,
              boxShadow: [
                if (active)
                  BoxShadow(
                    color: grad.first.withValues(alpha: 0.28),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 15,
                  color: active ? Colors.white : p.textSecondary,
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: active ? Colors.white : p.textSecondary,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext c) {
    final p = _p(c);
    final accent = _sqAccentFg(c);
    final grad = _sqActionGradient(c);
    final xp = (a['xp'] as int? ?? 0);
    final next = const [10, 40, 120, 300, 800].where((x) => x > xp).firstOrNull;
    final progress = next == null ? 1.0 : (xp / next).clamp(0.0, 1.0);
    final kbdOpen = MediaQuery.viewInsetsOf(c).bottom > 80;
    final compactPreview = kbdOpen && MediaQuery.sizeOf(c).height < 700;

    return _SquarePulseScope(
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: _unfocus,
        child: JadeGlassPageScaffold(
          title: '装扮主页',
          body: Column(
            children: [
              // Pinned top live preview + 2-tab segmented switcher
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
                child: Column(
                  children: [
                    if (!compactPreview) ...[
                      _pinnedPreview(c),
                      const SizedBox(height: 10),
                    ],
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        color: _sqFrostedFill(c),
                        border: Border.all(color: _sqFrostedBorder(c)),
                      ),
                      child: Row(
                        children: [
                          _tabPill(
                            c,
                            index: 0,
                            icon: Icons.palette_rounded,
                            label: '封面与特效',
                          ),
                          const SizedBox(width: 6),
                          _tabPill(
                            c,
                            index: 1,
                            icon: Icons.edit_note_rounded,
                            label: '简介与成长',
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Scrollable tab workspace (dismiss keyboard on drag)
              Expanded(
                child: ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 18),
                  children: [
                    if (tab == 0) ...[
                      JadeGlassCard(
                        radius: 22,
                        padding: const EdgeInsets.all(13),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            LayoutBuilder(
                              builder: (_, box) {
                                final cols = box.maxWidth < 260 ? 1 : 2;
                                final w = (box.maxWidth - (cols - 1) * 9) / cols;
                                return Wrap(
                                  spacing: 9,
                                  runSpacing: 9,
                                  children: [
                                    for (var i = 0; i < _covers.length; i++)
                                      SizedBox(
                                        width: w,
                                        child: _coverBigCard(c, i),
                                      ),
                                  ],
                                );
                              },
                            ),
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(16),
                                color: _sqFrostedFill(c),
                                border: Border.all(color: _sqFrostedBorder(c)),
                              ),
                              child: Row(
                                children: [
                                  _sqGlowSquircle(
                                    icon: Icons.auto_awesome_rounded,
                                    tint: grad.first,
                                    tintEnd: grad.last,
                                    size: 32,
                                    iconSize: 16,
                                    radius: 10,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '展示套装特效',
                                          style: TextStyle(
                                            color: p.textPrimary,
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        Text(
                                          '在主页、帖子和评论中展示当前装扮',
                                          style: TextStyle(
                                            color: p.textSecondary,
                                            fontSize: 11.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Switch(
                                    activeThumbColor: grad.first,
                                    value: a['fx'] != false,
                                    onChanged: (v) {
                                      _unfocus();
                                      setState(() => a['fx'] = v);
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else ...[
                      JadeGlassCard(
                        radius: 22,
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.edit_rounded,
                                  size: 16,
                                  color: accent,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    '公开简介',
                                    style: TextStyle(
                                      color: p.textPrimary,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${bioCtrl.text.length}/90',
                                  style: TextStyle(
                                    color: p.textSecondary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 9),
                            _sqGlassBox(
                              c,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              child: TextFormField(
                                controller: bioCtrl,
                                maxLength: 90,
                                minLines: 3,
                                maxLines: 5,
                                onTapOutside: (_) => _unfocus(),
                                style: TextStyle(
                                  color: p.textPrimary,
                                  height: 1.5,
                                  fontSize: 14,
                                ),
                                decoration: InputDecoration(
                                  hintText: '向来访的朋友介绍自己',
                                  hintStyle: TextStyle(color: p.textSecondary),
                                  counterText: '',
                                  border: InputBorder.none,
                                  isDense: true,
                                ),
                                onChanged: (v) =>
                                    setState(() => a['bio'] = v.trim()),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '提示：点击页面空白处或轻滑列表即可收起键盘',
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      JadeGlassCard(
                        radius: 22,
                        padding: const EdgeInsets.all(15),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                _sqGlowSquircle(
                                  icon: Icons.star_rounded,
                                  tint: const Color(0xFFF59E0B),
                                  tintEnd: const Color(0xFFEC4899),
                                  size: 34,
                                  iconSize: 17,
                                  radius: 11,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      _signature(c, a),
                                      const SizedBox(height: 4),
                                      Text(
                                        next == null
                                            ? '$xp 成长值 · 已达到最高等级'
                                            : '$xp / $next 成长值',
                                        style: TextStyle(
                                          color: p.textPrimary,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 11),
                            _sqProgressBar(c, progress),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                _sqBadge(
                                  c,
                                  '公开原创帖 +3/篇',
                                  color: accent,
                                ),
                                _sqBadge(
                                  c,
                                  '他人点赞 +5/人',
                                  color: const Color(0xFFEC4899),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '每篇已公开的原创帖积 3 点，最多计 50 篇。每位给原创帖点赞的其他用户积 5 点，按人去重。根据当前有效内容和点赞重新计算。',
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 12,
                                height: 1.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              // Sticky bottom action bar
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
                  child: Row(
                    children: [
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(15),
                          onTap: saving ? null : _reset,
                          child: Container(
                            height: 44,
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(15),
                              color: _sqFrostedFill(c),
                              border: Border.all(color: _sqFrostedBorder(c)),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              '重置',
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: JadePrimaryButton(
                          gradientColors: grad,
                          height: 44,
                          borderRadius: 15,
                          loading: saving,
                          onPressed: saving
                              ? null
                              : () async {
                                  _unfocus();
                                  setState(() => saving = true);
                                  final ok = await _do(c, 'profile', {
                                    'bio': bioCtrl.text.trim(),
                                    'cover': a['cover'] ?? 0,
                                    'fx': a['fx'] != false,
                                  });
                                  if (!c.mounted) return;
                                  if (ok) {
                                    Navigator.pop(c, true);
                                  } else {
                                    setState(() => saving = false);
                                  }
                                },
                          child: const Text('保存主页'),
                        ),
                      ),
                    ],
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

Future<void> shareHunterRun(BuildContext c, {int? expected}) async {
  try {
    final data = await _api('lastRun');
    if (!c.mounted) return;
    final run = data['run'] as Sq;
    if (expected != null && run['at'] != expected) {
      _toast(c, '记录已更新，请从发帖页选择最近战绩');
      return;
    }
    await _open(c, SquareComposer(run: run, initial: '', tag: '消灭BUG 游戏战绩'));
  } catch (e) {
    if (c.mounted) _toast(c, e == '内容已删除或暂不可见' ? '暂无已同步的正式战绩' : e);
  }
}

class _RunCard extends StatelessWidget {
  const _RunCard(this.run, {this.preview = false});
  final Sq run;
  final bool preview;

  @override
  Widget build(BuildContext c) {
    final p = _p(c);
    final grad = _sqActionGradient(c);
    final accent = grad.first;
    final hero = run['hero'] as int? ?? -1;
    final known = hero >= 0 && hero < _heroes.length;
    final seconds = run['seconds'] as int;
    final elapsed =
        '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
    final won = run['progress'] == 100 && run['mode'] == 0;
    final darkSurface = p.isDark
        ? [const Color(0xFF0F172A), const Color(0xFF13293D)]
        : [const Color(0xFF0F1E2E), const Color(0xFF173647)];

    Widget statBox(String label, String val, {bool highlight = false}) =>
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              color: Colors.white.withValues(alpha: highlight ? 0.14 : 0.08),
              border: Border.all(
                color: highlight
                    ? accent.withValues(alpha: 0.55)
                    : Colors.white.withValues(alpha: 0.10),
              ),
            ),
            child: Column(
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    val,
                    style: TextStyle(
                      color: highlight ? const Color(0xFF6EE7B7) : Colors.white,
                      fontSize: highlight ? 15 : 13.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.68),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        );

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: accent.withValues(alpha: 0.48), width: 1.2),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: darkSurface,
        ),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: p.isDark ? 0.24 : 0.16),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(19),
        child: Stack(
          children: [
            Positioned.fill(
              child: Opacity(
                opacity: 0.18,
                child: Image.asset(
                  'assets/games/bug_hunter/cover.webp',
                  fit: BoxFit.cover,
                ),
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      const Color(0xFF0F172A).withValues(alpha: 0.20),
                      const Color(0xFF0F172A).withValues(alpha: 0.72),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          gradient: LinearGradient(colors: grad),
                        ),
                        child: Text(
                          '消灭 BUG · 第${run['stage']}关',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          color: (won
                                  ? const Color(0xFF10B981)
                                  : const Color(0xFFF59E0B))
                              .withValues(alpha: 0.24),
                        ),
                        child: Text(
                          won ? '完美通关' : '激战记录',
                          style: TextStyle(
                            color: won
                                ? const Color(0xFF6EE7B7)
                                : const Color(0xFFFCD34D),
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      if (known) ...[
                        Container(
                          width: 62,
                          height: 62,
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            color: Colors.white.withValues(alpha: 0.09),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.16),
                            ),
                          ),
                          child: Image.asset(
                            'assets/games/bug_hunter/hero-$hero.png',
                            fit: BoxFit.contain,
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              known ? _heroes[hero] : '战斗记录',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              _time(run['at']),
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Colors.white.withValues(alpha: 0.65),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      statBox('得分', '${run['score']}', highlight: true),
                      const SizedBox(width: 7),
                      statBox('击杀', '${run['kills']}'),
                      const SizedBox(width: 7),
                      statBox(won ? '通关用时' : '用时', elapsed),
                    ],
                  ),
                  if (!preview) ...[
                    const SizedBox(height: 10),
                    JadePrimaryButton(
                      gradientColors: grad,
                      height: 40,
                      borderRadius: 13,
                      onPressed: () {
                        final game = BuiltInGame.catalog['bug_hunter']!;
                        if (GameSession.current.active &&
                            GameSession.current.game?.id != game.id) {
                          _toast(c, '请先结束当前游戏');
                          return;
                        }
                        openGame(c, game);
                      },
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.sports_esports_rounded, size: 18),
                          SizedBox(width: 6),
                          Text('我也来挑战'),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

const _giftIcons = [
  Icons.local_florist_rounded,
  Icons.coffee_rounded,
  Icons.diamond_rounded,
  Icons.rocket_launch_rounded,
  Icons.public_rounded,
  Icons.workspace_premium_rounded,
];

const _giftTints = [
  Color(0xFFEC4899),
  Color(0xFFD97706),
  Color(0xFF0EA5E9),
  Color(0xFF8B5CF6),
  Color(0xFF10B981),
  Color(0xFFF59E0B),
];

Future<void> _tip(BuildContext c, Sq post) async {
  final owner = _me;
  final a = post['author'];
  try {
    final data = await _api('tipInfo', {'id': post['id']});
    if (!c.mounted) return;
    if (data['enabled'] != true) {
      _toast(c, '打赏暂未开放');
      return;
    }
    final gifts = data['gifts'] as List;
    int choice = 0;
    bool busy = false, uncertain = false;
    final nonce = _nonce();
    final success = await showAppSheet<bool>(
      context: c,
      builder: (s) => StatefulBuilder(
        builder: (s, update) {
          final p = _p(s);
          final gift = gifts[choice];
          final enough = data['balance'] >= gift['price'];
          return PopScope(
            canPop: !busy,
            child: AppSheet(
              title: Row(
                children: [
                  _avatar(s, a, size: 34),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '支持 ${a['name']}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 16.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          '心意星贝将全额送达作者',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  JadeGlassCircleButton(
                    icon: Icons.close_rounded,
                    size: 32,
                    iconSize: 17,
                    tooltip: '关闭',
                    onPressed: busy ? null : () => Navigator.pop(s),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          const Color(0xFFF59E0B).withValues(
                            alpha: p.isDark ? 0.22 : 0.14,
                          ),
                          const Color(0xFFFBBF24).withValues(
                            alpha: p.isDark ? 0.08 : 0.05,
                          ),
                        ],
                      ),
                      border: Border.all(
                        color: const Color(0xFFF59E0B).withValues(
                          alpha: p.isDark ? 0.42 : 0.32,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFFF59E0B).withValues(
                              alpha: p.isDark ? 0.26 : 0.18,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Image.asset(
                            'assets/images/points/star_shell.png',
                            width: 18,
                            height: 18,
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 2,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                '余额 ${data['balance']} 星贝',
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                '· 24h 限额 ${data['cap']}',
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  LayoutBuilder(
                    builder: (ctx, box) {
                      final lp = _p(ctx);
                      final columns =
                          box.maxWidth >= 270 &&
                              MediaQuery.textScalerOf(ctx).scale(14) < 18
                          ? 3
                          : 2;
                      return Wrap(
                        spacing: 9,
                        runSpacing: 9,
                        children: [
                          for (int i = 0; i < gifts.length; i++)
                            Builder(
                              builder: (_) {
                                final tint = _giftTints[i % _giftTints.length];
                                final selected = choice == i;
                                return SizedBox(
                                  width: (box.maxWidth + 9) / columns - 9,
                                  child: Semantics(
                                    selected: selected,
                                    button: true,
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(18),
                                      onTap: busy || uncertain
                                          ? null
                                          : () => update(() => choice = i),
                                      child: AnimatedContainer(
                                        duration: const Duration(
                                          milliseconds: 180,
                                        ),
                                        padding: const EdgeInsets.fromLTRB(
                                          6,
                                          10,
                                          6,
                                          9,
                                        ),
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(
                                            18,
                                          ),
                                          gradient: LinearGradient(
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                            colors: selected
                                                ? [
                                                    tint.withValues(
                                                      alpha: lp.isDark
                                                          ? 0.30
                                                          : 0.18,
                                                    ),
                                                    lp.jadeTileBg,
                                                  ]
                                                : [
                                                    _sqFrostedFill(ctx),
                                                    lp.glassCardBg,
                                                  ],
                                          ),
                                          border: Border.all(
                                            color: selected
                                                ? tint
                                                : _sqFrostedBorder(ctx),
                                            width: selected ? 1.8 : 1,
                                          ),
                                          boxShadow: selected
                                              ? [
                                                  BoxShadow(
                                                    color: tint.withValues(
                                                      alpha: 0.28,
                                                    ),
                                                    blurRadius: 12,
                                                    offset: const Offset(0, 4),
                                                  ),
                                                ]
                                              : null,
                                        ),
                                        child: Stack(
                                          clipBehavior: Clip.none,
                                          alignment: Alignment.topCenter,
                                          children: [
                                            Column(
                                              children: [
                                                Container(
                                                  width: 42,
                                                  height: 42,
                                                  decoration: BoxDecoration(
                                                    shape: BoxShape.circle,
                                                    gradient: selected
                                                        ? LinearGradient(
                                                            begin: Alignment
                                                                .topLeft,
                                                            end: Alignment
                                                                .bottomRight,
                                                            colors: [
                                                              tint.withValues(
                                                                alpha: 0.92,
                                                              ),
                                                              tint,
                                                            ],
                                                          )
                                                        : null,
                                                    color: selected
                                                        ? null
                                                        : tint.withValues(
                                                            alpha: lp.isDark
                                                                ? 0.22
                                                                : 0.13,
                                                          ),
                                                    boxShadow: selected
                                                        ? [
                                                            BoxShadow(
                                                              color: tint
                                                                  .withValues(
                                                                    alpha: 0.36,
                                                                  ),
                                                              blurRadius: 9,
                                                              offset:
                                                                  const Offset(
                                                                    0,
                                                                    3,
                                                                  ),
                                                            ),
                                                          ]
                                                        : null,
                                                  ),
                                                  child: Icon(
                                                    _giftIcons[i %
                                                        _giftIcons.length],
                                                    color: selected
                                                        ? Colors.white
                                                        : tint,
                                                    size: 22,
                                                  ),
                                                ),
                                                const SizedBox(height: 7),
                                                Text(
                                                  gifts[i]['name'],
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 13.5,
                                                    color: lp.textPrimary,
                                                  ),
                                                ),
                                                const SizedBox(height: 4),
                                                Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 8,
                                                        vertical: 2,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          999,
                                                        ),
                                                    color: tint.withValues(
                                                      alpha: selected
                                                          ? (lp.isDark
                                                                ? 0.28
                                                                : 0.16)
                                                          : (lp.isDark
                                                                ? 0.14
                                                                : 0.09),
                                                    ),
                                                  ),
                                                  child: Text(
                                                    '${gifts[i]['price']} 星贝',
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      color: tint,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            if (selected)
                                              Positioned(
                                                top: -3,
                                                right: 1,
                                                child: Container(
                                                  width: 18,
                                                  height: 18,
                                                  decoration: BoxDecoration(
                                                    shape: BoxShape.circle,
                                                    color: tint,
                                                    border: Border.all(
                                                      color: lp.isDark
                                                          ? const Color(
                                                              0xFF1E222D,
                                                            )
                                                          : Colors.white,
                                                      width: 1.5,
                                                    ),
                                                  ),
                                                  child: const Icon(
                                                    Icons.check_rounded,
                                                    size: 11,
                                                    color: Colors.white,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Icon(
                        enough
                            ? Icons.verified_user_outlined
                            : Icons.error_outline_rounded,
                        size: 15,
                        color: enough ? p.textSecondary : p.dangerFg,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          uncertain
                              ? '结果待确认，可用原订单重试。关闭前请先核对星贝流水。'
                              : enough
                              ? '星贝将全额转入作者账户，确认后无法撤回。'
                              : '余额不足，请选择其他礼物。',
                          style: TextStyle(
                            color: enough ? p.textSecondary : p.dangerFg,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              actions: [
                AppModalAction(
                  secondary: true,
                  onPressed: busy ? null : () => Navigator.pop(s),
                  child: const Text('取消'),
                ),
                AppModalAction(
                  onPressed: !enough || busy
                      ? null
                      : () async {
                          update(() => busy = true);
                          if (owner != _me) {
                            Navigator.pop(s);
                            return;
                          }
                          try {
                            await _api('tip', {
                              'id': post['id'],
                              'target': a['user'],
                              'nonce': nonce,
                              'gift': choice,
                              'price': gift['price'],
                            });
                            if (s.mounted) Navigator.pop(s, true);
                          } catch (e) {
                            if (!s.mounted) return;
                            update(() {
                              busy = false;
                              uncertain = uncertain || e is! _TipRejected;
                            });
                            _toast(s, e);
                          }
                        },
                  child: Text(
                    busy
                        ? '处理中'
                        : uncertain
                        ? '核对原订单'
                        : '确认送出 ${gift['price']} 星贝',
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (success == true && c.mounted) {
      _toast(c, '${gifts[choice]['name']}已送达 · 可在星贝流水查看');
    }
  } catch (e) {
    if (c.mounted) _toast(c, e);
  }
}

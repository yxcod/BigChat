part of 'square.dart';

final _sqSearchHistoryMemory = <String, List<String>>{};

List<String> _readSearchHistory() {
  final key = 'sq_search_hist_$_me';
  final stored = StorageUtil.getStringList(key);
  if (stored != null) {
    _sqSearchHistoryMemory[key] = List<String>.from(stored);
    return List<String>.from(stored);
  }
  return List<String>.from(_sqSearchHistoryMemory[key] ?? const <String>[]);
}

Future<void> _writeSearchHistory(List<String> items) async {
  final key = 'sq_search_hist_$_me';
  final trimmed = items.take(10).toList();
  _sqSearchHistoryMemory[key] = trimmed;
  try {
    await StorageUtil.setStringList(key, trimmed);
  } catch (_) {}
}

/// Scheme A: Immersive dedicated Star Plaza search & discovery page.
class _SquareSearchPage extends StatefulWidget {
  const _SquareSearchPage({this.initialTopics = const []});
  final List<String> initialTopics;

  @override
  State<_SquareSearchPage> createState() => _SquareSearchPageState();
}

class _SquareSearchPageState extends State<_SquareSearchPage> {
  final ctrl = TextEditingController();
  final focus = FocusNode();
  final scroll = ScrollController();

  String scope = 'all'; // all | posts | hubs | users
  String activeQuery = '';
  bool focused = true;

  // Discovery state
  bool loadingDiscovery = true;
  List<String> history = [];
  List<Sq> hotTopics = [];
  List<Sq> hotHubs = [];

  // Search results state
  bool searching = false;
  bool loadingMore = false;
  String error = '';
  int version = 0;
  int? postCursor;
  final postRows = <Sq>[];
  final hubRows = <Sq>[];
  final userRows = <Sq>[];

  @override
  void initState() {
    super.initState();
    history = _readSearchHistory();
    if (widget.initialTopics.isNotEmpty) {
      hotTopics = [
        for (final t in widget.initialTopics) {'tag': t, 'authors': 0},
      ];
    }
    focus.addListener(() {
      if (mounted && focused != focus.hasFocus) {
        setState(() => focused = focus.hasFocus);
      }
    });
    scroll.addListener(_onScroll);
    _loadDiscovery();
  }

  @override
  void dispose() {
    ctrl.dispose();
    focus.dispose();
    scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (activeQuery.isEmpty ||
        loadingMore ||
        searching ||
        postCursor == null ||
        (scope != 'all' && scope != 'posts')) {
      return;
    }
    if (scroll.position.extentAfter < 280) {
      _loadMorePosts();
    }
  }

  Future<void> _loadDiscovery() async {
    try {
      final dir = await _api('directory');
      if (!mounted) return;
      final topics = (dir['topics'] as List? ?? const []).cast<Sq>();
      final hubs = (dir['rows'] as List? ?? const [])
          .cast<Sq>()
          .where((h) => h['muted'] != true)
          .toList()
        ..sort(
          (a, b) =>
              ((b['activity'] as int? ?? 0) + (b['members'] as int? ?? 0))
                  .compareTo(
                    (a['activity'] as int? ?? 0) + (a['members'] as int? ?? 0),
                  ),
        );
      setState(() {
        if (topics.isNotEmpty) hotTopics = topics.take(6).toList();
        hotHubs = hubs.take(4).toList();
        loadingDiscovery = false;
      });
    } catch (_) {
      if (mounted) setState(() => loadingDiscovery = false);
    }
  }

  Future<void> _recordHistory(String q) async {
    final next = [q, ...history.where((e) => e != q)].take(10).toList();
    setState(() => history = next);
    await _writeSearchHistory(next);
  }

  Future<void> _removeHistory(String q) async {
    final next = history.where((e) => e != q).toList();
    setState(() => history = next);
    await _writeSearchHistory(next);
  }

  Future<void> _clearHistory() async {
    setState(() => history = []);
    await _writeSearchHistory(const []);
  }

  Future<void> _submit([String? raw]) async {
    final q = (raw ?? ctrl.text).trim();
    if (q.isEmpty) {
      focus.requestFocus();
      return;
    }
    if (ctrl.text != q) {
      ctrl.value = TextEditingValue(
        text: q,
        selection: TextSelection.collapsed(offset: q.length),
      );
    }
    focus.unfocus();
    await _recordHistory(q);
    final seq = ++version;
    setState(() {
      activeQuery = q;
      searching = true;
      error = '';
      postRows.clear();
      hubRows.clear();
      userRows.clear();
      postCursor = null;
    });
    try {
      final results = await Future.wait<Sq?>([
        _api('feed', {'channel': 'search', 'q': q}),
        _api('directory', {'q': q, 'onlyHubs': true}).catchError((_) => <String, dynamic>{}),
        _api('people', {'kind': 'search', 'q': q}).catchError((_) => <String, dynamic>{}),
      ]);
      if (!mounted || seq != version) return;
      final feedRes = results[0] ?? {};
      final dirRes = results[1] ?? {};
      final peopleRes = results[2] ?? {};
      setState(() {
        postRows.addAll((feedRes['rows'] as List? ?? const []).cast<Sq>());
        postCursor = feedRes['before'] as int?;
        hubRows.addAll((dirRes['rows'] as List? ?? const []).cast<Sq>());
        userRows.addAll((peopleRes['rows'] as List? ?? const []).cast<Sq>());
        searching = false;
      });
    } catch (e) {
      if (!mounted || seq != version) return;
      setState(() {
        searching = false;
        error = e.toString();
      });
    }
  }

  Future<void> _loadMorePosts() async {
    if (loadingMore || postCursor == null || activeQuery.isEmpty) return;
    final seq = version;
    setState(() => loadingMore = true);
    try {
      final res = await _api('feed', {
        'channel': 'search',
        'q': activeQuery,
        'before': postCursor,
      });
      if (!mounted || seq != version) return;
      setState(() {
        postRows.addAll((res['rows'] as List? ?? const []).cast<Sq>());
        postCursor = res['before'] as int?;
        loadingMore = false;
      });
    } catch (_) {
      if (mounted && seq == version) setState(() => loadingMore = false);
    }
  }

  Future<void> _refreshPost(Sq item) async {
    final id = item['id'] as int;
    try {
      final res = await _api('feed', {
        'channel': 'search',
        'q': activeQuery,
        'ids': [id],
      });
      if (!mounted) return;
      final updated = (res['rows'] as List? ?? const [])
          .cast<Sq>()
          .where((e) => e['id'] == id)
          .firstOrNull;
      setState(() {
        final idx = postRows.indexWhere((r) => r['id'] == id);
        if (idx < 0) return;
        if (updated == null) {
          postRows.removeAt(idx);
        } else {
          postRows[idx] = updated;
        }
      });
    } catch (e) {
      if (mounted) _toast(context, e);
    }
  }

  void _resetToDiscovery() {
    ctrl.clear();
    setState(() {
      activeQuery = '';
      error = '';
      searching = false;
      postRows.clear();
      hubRows.clear();
      userRows.clear();
      postCursor = null;
    });
    focus.requestFocus();
  }

  @override
  Widget build(BuildContext c) {
    final p = _p(c);
    final skin = ShopSkin.of(c);
    final accent = _sqAccentFg(c);
    final grad = _sqActionGradient(c);
    final scopes = <(String, String, IconData, Color)>[
      ('all', '全部', Icons.auto_awesome_rounded, accent),
      ('posts', '帖子', Icons.article_rounded, const Color(0xFF0EA5E9)),
      ('hubs', '星圈', Icons.hub_rounded, const Color(0xFF8B5CF6)),
      ('users', '作者', Icons.person_search_rounded, const Color(0xFFEC4899)),
    ];

    return _SquarePulseScope(
      child: Scaffold(
        backgroundColor: p.pageBg,
        body: Stack(
          children: [
            Positioned.fill(child: JadeAmbientBackdrop(palette: p)),
            if (skin.suite > 0)
              Positioned.fill(
                child: IgnorePointer(
                  child: Opacity(
                    opacity: p.isDark ? 0.36 : 0.28,
                    child: ShopSuiteAmbientLayer(suite: skin.suite),
                  ),
                ),
              ),
            SafeArea(
              bottom: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Sticky top search header
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
                    child: Row(
                      children: [
                        JadeGlassCircleButton(
                          icon: Icons.arrow_back_ios_new_rounded,
                          size: 38,
                          iconSize: 17,
                          tooltip: '返回',
                          onPressed: () => Navigator.pop(c),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            height: 44,
                            padding: const EdgeInsets.fromLTRB(13, 0, 5, 0),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(22),
                              color: p.isDark
                                  ? p.glassCardBg.withValues(alpha: 0.88)
                                  : Colors.white.withValues(alpha: 0.90),
                              border: Border.all(
                                color: focused
                                    ? accent.withValues(alpha: 0.56)
                                    : _sqFrostedBorder(c),
                                width: focused ? 1.4 : 1.0,
                              ),
                              boxShadow: [
                                if (focused)
                                  BoxShadow(
                                    color: grad.first.withValues(
                                      alpha: p.isDark ? 0.24 : 0.14,
                                    ),
                                    blurRadius: 14,
                                    offset: const Offset(0, 4),
                                  ),
                              ],
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.search_rounded,
                                  size: 19,
                                  color: accent,
                                ),
                                const SizedBox(width: 7),
                                Expanded(
                                  child: TextField(
                                    controller: ctrl,
                                    focusNode: focus,
                                    autofocus: true,
                                    maxLength: 100,
                                    textInputAction: TextInputAction.search,
                                    style: TextStyle(
                                      color: p.textPrimary,
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w500,
                                    ),
                                    decoration: InputDecoration(
                                      hintText: '搜索帖子、话题、星圈或作者',
                                      hintStyle: TextStyle(
                                        color: p.textSecondary.withValues(
                                          alpha: 0.85,
                                        ),
                                        fontSize: 14,
                                      ),
                                      counterText: '',
                                      border: InputBorder.none,
                                      isDense: true,
                                      contentPadding: EdgeInsets.zero,
                                    ),
                                    onChanged: (v) {
                                      setState(() {});
                                      if (v.trim().isEmpty &&
                                          activeQuery.isNotEmpty) {
                                        setState(() {
                                          activeQuery = '';
                                          error = '';
                                          postRows.clear();
                                          hubRows.clear();
                                          userRows.clear();
                                        });
                                      }
                                    },
                                    onSubmitted: _submit,
                                  ),
                                ),
                                if (ctrl.text.isNotEmpty)
                                  IconButton(
                                    onPressed: _resetToDiscovery,
                                    tooltip: '清空输入',
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints.tightFor(
                                      width: 28,
                                      height: 28,
                                    ),
                                    icon: Icon(
                                      Icons.cancel_rounded,
                                      size: 17,
                                      color: p.textSecondary.withValues(
                                        alpha: 0.72,
                                      ),
                                    ),
                                  ),
                                const SizedBox(width: 4),
                                Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(16),
                                    onTap: _submit,
                                    child: Ink(
                                      height: 32,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                      ),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(16),
                                        gradient: LinearGradient(
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                          colors: grad,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: grad.first.withValues(
                                              alpha: 0.30,
                                            ),
                                            blurRadius: 8,
                                            offset: const Offset(0, 3),
                                          ),
                                        ],
                                      ),
                                      child: const Center(
                                        child: Text(
                                          '搜索',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Scope filter chips
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: Row(
                      children: [
                        for (final sc in scopes)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: _sqChannelTab(
                              c,
                              label: activeQuery.isNotEmpty && sc.$1 == 'posts'
                                  ? '帖子 ${postRows.length}'
                                  : activeQuery.isNotEmpty && sc.$1 == 'hubs'
                                  ? '星圈 ${hubRows.length}'
                                  : activeQuery.isNotEmpty && sc.$1 == 'users'
                                  ? '作者 ${userRows.length}'
                                  : sc.$2,
                              icon: sc.$3,
                              tint: sc.$4,
                              active: scope == sc.$1,
                              onTap: () => setState(() => scope = sc.$1),
                            ),
                          ),
                      ],
                    ),
                  ),

                  // Body: Discovery or Search Results
                  Expanded(
                    child: activeQuery.isEmpty
                        ? _buildDiscovery(c)
                        : _buildResults(c),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDiscovery(BuildContext c) {
    final p = _p(c);
    final accent = _sqAccentFg(c);
    return ListView(
      padding: EdgeInsets.fromLTRB(
        14,
        2,
        14,
        MediaQuery.paddingOf(c).bottom + 28,
      ),
      children: [
        // 1. Recent search history
        if (history.isNotEmpty) ...[
          JadeGlassCard(
            radius: 20,
            padding: const EdgeInsets.fromLTRB(14, 13, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.history_rounded,
                      size: 16,
                      color: Color(0xFF0EA5E9),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '最近搜索',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: _clearHistory,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        child: Text(
                          '清空',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final item in history)
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          color: _sqFrostedFill(c),
                          border: Border.all(color: _sqFrostedBorder(c)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            InkWell(
                              borderRadius: const BorderRadius.horizontal(
                                left: Radius.circular(999),
                              ),
                              onTap: () => _submit(item),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
                                child: Text(
                                  item,
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                            InkWell(
                              borderRadius: const BorderRadius.horizontal(
                                right: Radius.circular(999),
                              ),
                              onTap: () => _removeHistory(item),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(2, 6, 9, 6),
                                child: Icon(
                                  Icons.close_rounded,
                                  size: 13,
                                  color: p.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        // 2. Hot topics board
        if (hotTopics.isNotEmpty) ...[
          JadeGlassCard(
            radius: 20,
            padding: const EdgeInsets.fromLTRB(14, 13, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.local_fire_department_rounded,
                      size: 17,
                      color: Color(0xFFF97316),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '广场热议话题',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Text(
                      '实时热度',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                for (var i = 0; i < hotTopics.length; i++) ...[
                  if (i > 0) const SizedBox(height: 7),
                  _hotTopicRow(c, i + 1, hotTopics[i]),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        // 3. Hot hubs quick discovery
        if (hotHubs.isNotEmpty) ...[
          JadeGlassCard(
            radius: 20,
            padding: const EdgeInsets.fromLTRB(14, 13, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.hub_rounded,
                      size: 16,
                      color: Color(0xFF8B5CF6),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '探索热门星圈',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => _open(c, const HubDirectory()),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '更多',
                              style: TextStyle(
                                color: accent,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 15,
                              color: accent,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                LayoutBuilder(
                  builder: (_, box) {
                    final cols = box.maxWidth < 300 ? 1 : 2;
                    final tileWidth = (box.maxWidth - (cols - 1) * 9) / cols;
                    return Wrap(
                      spacing: 9,
                      runSpacing: 9,
                      children: [
                        for (final h in hotHubs)
                          SizedBox(
                            width: tileWidth,
                            child: _miniHubTile(c, h),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ] else if (loadingDiscovery) ...[
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Center(child: CircularProgressIndicator()),
          ),
        ] else if (history.isEmpty && hotTopics.isEmpty) ...[
          _empty(c, '输入关键词搜索星广场的帖子、话题、星圈或作者'),
        ],
      ],
    );
  }

  Widget _hotTopicRow(BuildContext c, int rank, Sq topic) {
    final p = _p(c);
    final accent = _sqAccentFg(c);
    final tag = (topic['tag'] ?? '').toString();
    final authors = topic['authors'] as int? ?? 0;
    final rankColors = switch (rank) {
      1 => const [Color(0xFFF97316), Color(0xFFEF4444)],
      2 => const [Color(0xFFF59E0B), Color(0xFFF97316)],
      3 => const [Color(0xFF8B5CF6), Color(0xFF6366F1)],
      _ => null,
    };

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(13),
        onTap: () => _open(
          c,
          SquarePage(title: '#$tag', tag: tag, channel: 'topic'),
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(13),
            color: _sqFrostedFill(c),
            border: Border.all(color: _sqFrostedBorder(c)),
          ),
          child: Row(
            children: [
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(7),
                  gradient: rankColors != null
                      ? LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: rankColors,
                        )
                      : null,
                  color: rankColors == null
                      ? accent.withValues(alpha: p.isDark ? 0.22 : 0.14)
                      : null,
                ),
                alignment: Alignment.center,
                child: Text(
                  '$rank',
                  style: TextStyle(
                    color: rankColors != null ? Colors.white : accent,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  '# $tag',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (rank == 1)
                Container(
                  margin: const EdgeInsets.only(right: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    color: const Color(0xFFEF4444).withValues(alpha: 0.14),
                  ),
                  child: const Text(
                    '热',
                    style: TextStyle(
                      color: Color(0xFFDC2626),
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                )
              else if (rank == 2)
                Container(
                  margin: const EdgeInsets.only(right: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    color: const Color(0xFF0EA5E9).withValues(alpha: 0.15),
                  ),
                  child: const Text(
                    '新',
                    style: TextStyle(
                      color: Color(0xFF0284C7),
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              if (authors > 0)
                Text(
                  '$authors 人参与',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _miniHubTile(BuildContext c, Sq h) {
    final p = _p(c);
    final members = h['members'] as int? ?? 0;
    final category = (h['category'] ?? '').toString();
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: () => _open(
          c,
          SquarePage(
            hub: h['id'] as int,
            title: (h['name'] ?? '').toString(),
            channel: 'hub',
          ),
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(15),
            color: _sqFrostedFill(c),
            border: Border.all(color: _sqFrostedBorder(c)),
          ),
          child: Row(
            children: [
              _HubAvatar(hub: h, size: 36, radius: 11),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      (h['name'] ?? '').toString(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      category.isEmpty ? '$members 成员' : '$category · $members 成员',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildResults(BuildContext c) {
    final p = _p(c);
    final accent = _sqAccentFg(c);
    if (searching) {
      return const Center(child: CircularProgressIndicator());
    }
    if (error.isNotEmpty) {
      return _empty(c, error, retry: () => _submit(activeQuery));
    }

    final showUsers = scope == 'all' || scope == 'users';
    final showHubs = scope == 'all' || scope == 'hubs';
    final showPosts = scope == 'all' || scope == 'posts';

    final hasUsers = showUsers && userRows.isNotEmpty;
    final hasHubs = showHubs && hubRows.isNotEmpty;
    final hasPosts = showPosts && postRows.isNotEmpty;

    if (!hasUsers && !hasHubs && !hasPosts) {
      return ListView(
        padding: const EdgeInsets.all(14),
        children: [
          _empty(
            c,
            '没有找到与「$activeQuery」相关的${switch (scope) { 'posts' => '帖子', 'hubs' => '星圈', 'users' => '作者', _ => '内容' }}',
          ),
        ],
      );
    }

    return ListView(
      controller: scroll,
      padding: EdgeInsets.fromLTRB(
        14,
        2,
        14,
        MediaQuery.paddingOf(c).bottom + 36,
      ),
      children: [
        if (hasUsers) ...[
          if (scope == 'all')
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
              child: Row(
                children: [
                  const Icon(
                    Icons.person_search_rounded,
                    size: 16,
                    color: Color(0xFFEC4899),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '相关作者',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (userRows.length > 3)
                    InkWell(
                      onTap: () => setState(() => scope = 'users'),
                      child: Text(
                        '全部 ${userRows.length} 位 ›',
                        style: TextStyle(
                          color: accent,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          for (final a in (scope == 'all' ? userRows.take(3) : userRows))
            Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: _SuiteCardShell(
                suiteId: _authorSuiteId(a),
                seed: a['user'].hashCode,
                borderRadius: 18,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => _open(
                    c,
                    SquarePage(
                      title: '作者主页',
                      user: a['user'],
                      channel: 'author',
                    ),
                  ),
                  child: Row(
                    children: [
                      _avatar(c, a, size: 42),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (_authorSuiteId(a) > 0)
                              FriendSuiteNameText(
                                name: (a['name'] ?? a['user'] ?? '').toString(),
                                suiteId: _authorSuiteId(a),
                                isDark: p.isDark,
                                fontSize: 15,
                              )
                            else
                              Text(
                                (a['name'] ?? a['user'] ?? '').toString(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            const SizedBox(height: 3),
                            _signature(c, a),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: p.textSecondary,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: 6),
        ],

        if (hasHubs) ...[
          if (scope == 'all')
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
              child: Row(
                children: [
                  const Icon(
                    Icons.hub_rounded,
                    size: 16,
                    color: Color(0xFF8B5CF6),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '相关星圈',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (hubRows.length > 4)
                    InkWell(
                      onTap: () => setState(() => scope = 'hubs'),
                      child: Text(
                        '全部 ${hubRows.length} 个 ›',
                        style: TextStyle(
                          color: accent,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          for (final h in (scope == 'all' ? hubRows.take(4) : hubRows))
            Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: _miniHubTile(c, h),
            ),
          const SizedBox(height: 6),
        ],

        if (hasPosts) ...[
          if (scope == 'all')
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
              child: Row(
                children: [
                  const Icon(
                    Icons.article_rounded,
                    size: 16,
                    color: Color(0xFF0EA5E9),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '相关帖子',
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          for (final d in postRows)
            _Post(
              d,
              () => _refreshPost(d),
              key: ValueKey('search_${d['id']}'),
              onBlock: () {
                final user = d['author']['user'];
                setState(() {
                  postRows.removeWhere((r) => r['author']['user'] == user);
                });
              },
            ),
          if (loadingMore)
            const Padding(
              padding: EdgeInsets.all(18),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (postCursor != null)
            TextButton(
              onPressed: _loadMorePosts,
              child: const Text('加载更多帖子'),
            ),
        ],
      ],
    );
  }
}

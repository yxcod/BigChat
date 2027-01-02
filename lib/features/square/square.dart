import '../flash/flash.dart' show flash, FlashTile;
import '../../app/theme/app_effects_controller.dart';
import '../../core/cache/app_image_cache.dart';
import '../../core/config/app_config.dart';
import '../../shared/widgets/jade_glass_effects.dart';
import '../../shared/widgets/photo_preview.dart';
import '../../shared/widgets/user_avatar.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';
import '../../shared/widgets/app_modal.dart';
import '../../shared/widgets/jade_glass_scaffold.dart';
import '../../utils/gloabl.dart';
import '../../utils/http.dart';
import '../../utils/storageUtil.dart';
import '../star_shop/skin.dart';
import '../star_shop/space_theme_fx.dart';
import '../games/game_room.dart' show BuiltInGame;
import '../games/games_page.dart' show openGame;
import '../games/game_session.dart' show GameSession;
part 'square_fx.dart';
part 'creator.dart';
part 'hubs.dart';
part 'compose.dart';
part 'community.dart';
part 'search.dart';
part 'post.dart';

typedef Sq = Map<String, dynamic>;
String get _me => GlobalUtil().userName ?? '';
final squareUnread = ValueNotifier(0);
String _badgeOwner = '';
@visibleForTesting
Future<Sq> Function(Sq)? squareRequestOverride;
String _nonce() =>
    base64UrlEncode(List.generate(18, (_) => Random.secure().nextInt(256)));
String _squareName(dynamic name, dynamic account) {
  final value = (name ?? '').toString().trim();
  if (value.isEmpty || value == account || RegExp(r'^[+0-9 ()-]{7,}$').hasMatch(value)) {
    return '用户';
  }
  return value;
}

String _time(dynamic n) => DateFormat(
  'yyyy年M月d日 HH:mm',
).format(DateTime.fromMillisecondsSinceEpoch(n as int));
String _shortTime(dynamic n) {
  final dt = DateTime.fromMillisecondsSinceEpoch(n as int);
  final now = DateTime.now();
  return DateFormat(
    dt.year == now.year ? 'M月d日 HH:mm' : 'yyyy/M/d HH:mm',
  ).format(dt);
}

class _TipRejected implements Exception {
  const _TipRejected(this.message);
  final String message;
  @override
  String toString() => message;
}

Future<Sq> _api(String op, [Sq args = const {}]) async {
  final owner = _me;
  if (owner.isEmpty) throw '请先登录';
  final data = {...args, 'op': op};
  final test = squareRequestOverride;
  late Sq result;
  try {
    result = test != null
        ? await test(data)
        : Sq.from((await HttpUtil().post('/api/square', data: data)).data);
  } catch (_) {
    throw '暂时无法连接星广场，请稍后重试';
  }
  if (owner != _me) throw '账号已切换';
  if (result['code'] != 100) {
    if (op == 'hub' && result['code'] == 409) throw '圈名已存在或申请已提交';
    if (op == 'hub' && result['code'] == 429) {
      if (args['kind'] == 'create') {
        if (result['reason'] == 'hubLimit') {
          throw '已达到星圈持有上限（${result['limit']} 个），请先转让已有星圈或联系管理员';
        }
        if (result['reason'] == 'hubCooldown' && result['retryAt'] is int) {
          final next = DateTime.fromMillisecondsSinceEpoch(result['retryAt']);
          throw '每 24 小时可创建一个星圈，${DateFormat('M月d日 HH:mm:ss').format(next)} 后可再创建';
        }
        throw '创建受限，请检查已有星圈数量及过去 24 小时的创建记录';
      }
      if (args['kind'] == 'invite') throw '邀请过于频繁，请稍后再试';
      throw '申请过于频繁，请稍后再试';
    }
    if (op == 'tip') {
      if ([400, 403, 404].contains(result['code'])) {
        throw const _TipRejected('当前帖子不可打赏，未扣款');
      }
      if (result['code'] == 422) throw const _TipRejected('余额不足，未扣款');
      if (result['code'] == 409) {
        throw const _TipRejected('打赏价格或订单已变化，请核对流水后重新打开');
      }
      if (result['code'] == 429) throw const _TipRejected('打赏过于频繁或超过 24 小时限额');
    }
    throw switch (result['code']) {
      400 => '请检查填写的内容与附件',
      403 => '当前没有操作权限',
      404 => '内容已删除或暂不可见',
      409 => '内容重复、投票已结束或附件不完整',
      422 => '请修改内容后重新发布',
      429 => '操作过于频繁或已达上限，请稍后再试',
      _ => '星广场暂不可用，请稍后重试',
    };
  }
  if (result['unread'] is int) {
    _badgeOwner = owner;
    squareUnread.value = result['unread'];
  }
  return result;
}

Future<void> refreshSquareBadge() async {
  if (_badgeOwner != _me) squareUnread.value = 0;
  try {
    await _api('badge');
  } catch (_) {}
}

JadeGlassPalette _p(BuildContext c) => JadeGlassPalette.of(c);
void _toast(BuildContext c, Object msg) {
  if (c.mounted) {
    ScaffoldMessenger.of(c)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(msg is String ? msg : '请求失败，请稍后重试')),
      );
  }
}

Future<T?> _open<T>(BuildContext c, Widget page) =>
    Navigator.of(c).push<T>(MaterialPageRoute(builder: (_) => page));
Future<String?> _menu(BuildContext c, String title, List<String> labels) =>
    showAppSheet<String>(
      context: c,
      builder: (s) => AppSheet(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final l in labels)
              ListTile(
                title: Text(l, style: TextStyle(color: _p(s).textPrimary)),
                trailing: Icon(Icons.chevron_right, color: _p(s).textSecondary),
                onTap: () => Navigator.pop(s, l),
              ),
          ],
        ),
        actions: [
          AppModalAction(
            secondary: true,
            onPressed: () => Navigator.pop(s),
            child: const Text('取消'),
          ),
        ],
      ),
    );
Future<String?> _prompt(
  BuildContext c,
  String title, {
  String? hint,
  String initial = '',
  bool danger = false,
}) async {
  String value = initial;
  return showAppDialog<String>(
    context: c,
    builder: (s) => AppDialog(
      title: Text(title),
      content: hint == null
          ? null
          : TextFormField(
              initialValue: initial,
              autofocus: true,
              minLines: 1,
              maxLines: 3,
              maxLength: 100,
              onChanged: (v) => value = v,
              decoration: InputDecoration(hintText: hint),
            ),
      actions: [
        AppModalAction(
          secondary: true,
          onPressed: () => Navigator.pop(s),
          child: const Text('取消'),
        ),
        AppModalAction(
          destructive: danger,
          onPressed: () => Navigator.pop(s, value.trim()),
          child: const Text('确认'),
        ),
      ],
    ),
  );
}

Future<bool> _do(BuildContext c, String op, Sq args) async {
  try {
    await _api(op, args);
    return c.mounted;
  } catch (e) {
    if (c.mounted) _toast(c, e);
    return false;
  }
}

Future<bool> _edge(
  BuildContext c,
  String kind,
  String target, [
  String val = '1',
]) => _do(c, 'edge', {'kind': kind, 'target': target, 'val': val});
Widget _empty(BuildContext c, String label, {VoidCallback? retry}) {
  final p = _p(c);
  final accent = jadePrimaryAccent(c);
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 42, horizontal: 16),
    child: Column(
      children: [
        Container(
          width: 54,
          height: 54,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: accent.withValues(alpha: p.isDark ? 0.18 : 0.11),
            border: Border.all(color: accent.withValues(alpha: 0.25)),
          ),
          child: Icon(Icons.auto_awesome_rounded, color: accent, size: 28),
        ),
        const SizedBox(height: 12),
        Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(color: p.textSecondary, height: 1.6),
        ),
        if (retry != null) ...[
          const SizedBox(height: 8),
          _chip(c, '重新加载', retry, active: true, icon: Icons.refresh_rounded),
        ],
      ],
    ),
  );
}

class SquarePage extends StatefulWidget {
  const SquarePage({
    super.key,
    this.hub,
    this.channel = 'recommend',
    this.title,
    this.user,
    this.tag,
    this.q,
  });
  final int? hub;
  final String channel;
  final String? title, user, tag, q;
  @override
  State<SquarePage> createState() => _SquareState();
}

class _SquareState extends State<SquarePage> {
  late String channel = widget.channel;
  final scroll = ScrollController();
  final rows = <Sq>[];
  final offsets = <String, double>{};
  Sq init = {}, extra = {}, person = {};
  int? cursor;
  int version = 0;
  bool loading = false, asked = false;
  String error = '';
  bool get main => widget.title == null;
  @override
  void initState() {
    super.initState();
    scroll.addListener(_more);
    _load();
  }

  void _more() {
    if (scroll.position.extentAfter < 300 &&
        cursor != null &&
        !loading &&
        error.isEmpty) {
      _load(more: true);
    }
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    if (!mounted || more && loading) return;
    final seq = ++version;
    setState(() {
      loading = true;
      error = '';
    });
    try {
      if (!more && widget.hub != null) {
        await _api('hub', {'kind': 'visit', 'id': widget.hub});
      }
      final start = more ? init : await _api('init');
      if (!mounted || seq != version) return;
      if (!more && widget.user != null) {
        final x = await _api('people', {'target': widget.user});
        if (!mounted || seq != version) return;
        person = x['author'];
      }
      final data = await _api('feed', {
        'channel': channel,
        'hub': ?widget.hub,
        'user': ?widget.user,
        'q': ?widget.q,
        'tag': ?widget.tag,
        if (more) 'before': cursor,
      });
      if (!mounted || seq != version) return;
      setState(() {
        init = start;
        if (!more) {
          rows.clear();
          extra = data;
        }
        rows.addAll((data['rows'] as List).cast<Sq>());
        cursor = data['before'];
        loading = false;
      });
      if (main &&
          TickerMode.valuesOf(context).enabled &&
          !asked &&
          init['prefs']['ready'] != true &&
          ModalRoute.of(context)?.isCurrent == true) {
        asked = true;
        await _open(context, _Preferences(data: init, first: true));
        if (mounted) _load();
      }
    } catch (e) {
      if (mounted && seq == version) {
        setState(() {
          if (widget.hub != null) {
            rows.clear();
            extra = {};
            cursor = null;
          }
          loading = false;
          error = e.toString();
        });
      }
    }
  }

  // Refresh the affected cards without losing later pages or moving the reader.
  final _changes = <int, int>{};
  Future<void> _refreshCard(Sq item) async {
    final id = item['id'] as int;
    final author = item['author']['user'];
    final ticket = (_changes[id] ?? 0) + 1;
    _changes[id] = ticket;
    final started = version;
    try {
      final result = await _api('feed', {
        'channel': channel,
        'hub': ?widget.hub,
        'user': ?widget.user,
        'tag': ?widget.tag,
        'q': ?widget.q,
        'ids': [id],
      });
      if (!mounted || started != version || _changes[id] != ticket) return;
      final updated = (result['rows'] as List)
          .cast<Sq>()
          .where((e) => e['id'] == id)
          .firstOrNull;
      setState(() {
        final index = rows.indexWhere((r) => r['id'] == id);
        if (index < 0) return;
        if (updated == null) {
          rows.removeAt(index);
        } else {
          rows[index] = updated;
          for (final row in rows) {
            if (row['author']['user'] == author) {
              row['author'] = updated['author'];
            }
          }
        }
      });
    } catch (e) {
      if (mounted) _toast(context, e);
    }
  }

  Future<void> visit(Widget page) async {
    await _open(context, page);
    if (mounted) _load();
  }

  Future<void> compose() async {
    final result = await _open<bool>(
      context,
      SquareComposer(tag: widget.tag, hub: extra['hub']),
    );
    if (result == true && mounted) {
      scroll.jumpTo(0);
      _load();
    }
  }

  Future<void> options() async {
    final choice = await _showMySquareSheet(context);
    if (!mounted || choice == null) return;
    switch (choice) {
      case '我的主页':
        await visit(SquarePage(title: '我的主页', user: _me, channel: 'author'));
      case '收藏夹':
      case '浏览历史':
        await visit(
          SquarePage(
            title: choice,
            channel: choice == '收藏夹' ? 'saved' : 'history',
          ),
        );
      case '草稿箱':
        await compose();
      default:
        if (init['prefs'] == null) {
          await _load();
          if (!mounted || init['prefs'] == null) return;
        }
        await visit(_Preferences(data: init, notifications: choice == '通知设置'));
    }
  }

  Future<void> search() async {
    final seedTopics = (extra['topics'] as List? ?? const [])
        .map((e) => e.toString())
        .where((e) => e.isNotEmpty)
        .toList();
    await Navigator.of(context).push<void>(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 220),
        reverseTransitionDuration: const Duration(milliseconds: 180),
        pageBuilder: (_, _, _) =>
            _SquareSearchPage(initialTopics: seedTopics),
        transitionsBuilder: (_, anim, _, child) {
          final curved = CurvedAnimation(
            parent: anim,
            curve: Curves.easeOutCubic,
          );
          return FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: Tween(
                begin: const Offset(0, 0.04),
                end: Offset.zero,
              ).animate(curved),
              child: child,
            ),
          );
        },
      ),
    );
    if (mounted) _load();
  }

  Future<void> switchTab(String key) async {
    if (key == channel) {
      if (scroll.hasClients) scroll.jumpTo(0);
      return;
    }
    if (scroll.hasClients) offsets[channel] = scroll.offset;
    setState(() {
      channel = key;
      rows.clear();
      cursor = null;
      extra = {};
    });
    await _load();
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && scroll.hasClients) {
        scroll.jumpTo(min(offsets[key] ?? 0, scroll.position.maxScrollExtent));
      }
    });
  }

  Widget _heading(BuildContext c) {
    final p = _p(c);
    final skin = ShopSkin.of(c);
    final accent = _sqAccentFg(c);
    final grad = _sqActionGradient(c);
    final channels = <(String, String, IconData, Color)>[
      ('following', '关注', Icons.favorite_rounded, const Color(0xFFEC4899)),
      ('recommend', '推荐', Icons.auto_awesome_rounded, accent),
      (
        'hot',
        '热门',
        Icons.local_fire_department_rounded,
        const Color(0xFFF97316),
      ),
      ('hubs', '星圈', Icons.hub_rounded, const Color(0xFF8B5CF6)),
      ('city', '同城', Icons.location_on_rounded, const Color(0xFF0EA5E9)),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 5, bottom: 10),
          child: Row(
            children: [
              _sqGlowSquircle(
                icon: skin.suite > 0
                    ? friendSuiteMotifIcon(skin.spec.ambientMotif)
                    : Icons.auto_awesome_rounded,
                tint: grad.first,
                tintEnd: grad.last,
                size: 30,
                iconSize: 16.5,
                radius: 10,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: skin.suite > 0
                    ? FriendSuiteNameText(
                        name: '星广场',
                        suiteId: skin.suite,
                        isDark: p.isDark,
                        fontSize: 26,
                      )
                    : Text(
                        '星广场',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.4,
                        ),
                      ),
              ),
              const SizedBox(width: 6),
              _sqHeaderAction(
                c,
                icon: Icons.search_rounded,
                tooltip: '搜索',
                iconTint: const Color(0xFF0EA5E9),
                onPressed: search,
              ),
              const SizedBox(width: 8),
              ValueListenableBuilder(
                valueListenable: squareUnread,
                builder: (_, n, _) => _sqHeaderAction(
                  c,
                  icon: Icons.notifications_rounded,
                  tooltip: '消息中心',
                  iconTint: const Color(0xFFF97316),
                  badgeCount: n,
                  onPressed: () => visit(const SquareInbox()),
                ),
              ),
              const SizedBox(width: 8),
              _sqHeaderAction(
                c,
                icon: Icons.person_rounded,
                tooltip: '我的广场',
                iconTint: accent,
                accentRing: true,
                onPressed: init.isEmpty ? null : options,
              ),
            ],
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            children: [
              for (final ch in channels)
                Padding(
                  padding: const EdgeInsets.only(right: 9),
                  child: _sqChannelTab(
                    c,
                    label: ch.$2,
                    icon: ch.$3,
                    tint: ch.$4,
                    active: channel == ch.$1,
                    onTap: () => ch.$1 == 'hubs'
                        ? visit(const HubDirectory())
                        : switchTab(ch.$1),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget intro(BuildContext c) {
    final p = _p(c);
    final accent = _sqAccentFg(c);
    final tags = (extra['topics'] as List? ?? []).cast<String>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (extra['hub'] != null) hubHeader(c, extra['hub']),
        if (widget.tag != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final e in const {'topic': '最新', 'hot': '热门'}.entries)
                  _chip(
                    c,
                    e.value,
                    () => switchTab(e.key),
                    active: channel == e.key,
                  ),
              ],
            ),
          ),
        if (channel == 'city')
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: JadeGlassCard(
              radius: 18,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: init['prefs'] == null
                    ? null
                    : () => visit(_Preferences(data: init)),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: accent.withValues(alpha: p.isDark ? 0.22 : 0.12),
                      ),
                      child: Icon(
                        Icons.location_on_rounded,
                        size: 18,
                        color: accent,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            (init['prefs']?['city'] ?? '') == ''
                                ? '选择浏览城市'
                                : init['prefs']['city'],
                            style: TextStyle(
                              color: p.textPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            '只展示作者主动公开城市的帖子',
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.tune_rounded, size: 19, color: accent),
                  ],
                ),
              ),
            ),
          ),
        if (main && tags.isNotEmpty && channel != 'following')
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: JadeGlassCard(
              radius: 18,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () async {
                          final tag = await _menu(c, '热搜榜', [
                            for (var i = 0; i < tags.length; i++)
                              '${i + 1}  ${tags[i]}',
                          ]);
                          if (tag != null && mounted) {
                            _topic(tags[int.parse(tag.split(' ').first) - 1]);
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            gradient: const LinearGradient(
                              colors: [Color(0xFFF97316), Color(0xFFEF4444)],
                            ),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.local_fire_department_rounded,
                                size: 14,
                                color: Colors.white,
                              ),
                              SizedBox(width: 3),
                              Text(
                                '热搜',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    for (final t in tags.take(5))
                      Padding(
                        padding: const EdgeInsets.only(right: 7),
                        child: _chip(c, '#$t', () => _topic(t)),
                      ),
                  ],
                ),
              ),
            ),
          ),
        if (widget.q != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: _chip(
                c,
                '搜索相关用户',
                () => visit(_People('search', widget.q!)),
                icon: Icons.person_search_rounded,
              ),
            ),
          ),
        if (channel == 'history')
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () async {
                if (await _prompt(c, '清空浏览历史？', danger: true) != null &&
                    c.mounted &&
                    await _do(c, 'clear', {})) {
                  _load();
                }
              },
              icon: Icon(Icons.delete_outline_rounded, size: 17, color: p.dangerFg),
              label: Text('清空浏览记录', style: TextStyle(color: p.dangerFg)),
            ),
          ),
        if (widget.tag != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _chip(
                  c,
                  '${extra['followers'] ?? 0} 人关注 · ${followTag ? '取消关注' : '关注话题'}',
                  () async {
                    if (await _edge(
                      c,
                      'topic',
                      widget.tag!,
                      followTag ? '' : '1',
                    )) {
                      _load();
                    }
                  },
                  active: followTag,
                ),
                _chip(c, '参与讨论', compose, icon: Icons.edit_rounded),
              ],
            ),
          ),
        if (person.isNotEmpty && widget.user == null)
          _Profile(person, () => _load()),
        const SizedBox(height: 6),
      ],
    );
  }

  bool get followTag => (init['filters'] as List? ?? []).any(
    (e) => e['kind'] == 'topic' && e['target'] == widget.tag,
  );
  void _topic(String t) =>
      visit(SquarePage(title: '#$t', tag: t, channel: 'topic'));
  @override
  Widget build(BuildContext c) {
    final p = _p(c);
    final body = RefreshIndicator(
      onRefresh: () => _load(),
      child: ListView.builder(
        controller: scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(14, 6, 14, main ? 130 : 66),
        itemCount: rows.length + 2,
        itemBuilder: (c, i) {
          if (i == 0) return intro(c);
          if (i <= rows.length) {
            final d = rows[i - 1];
            return _Post(
              d,
              () => _refreshCard(d),
              key: ValueKey(d['id']),
              onBlock: () {
                final user = d['author']['user'];
                setState(() {
                  rows.removeWhere((r) => r['author']['user'] == user);
                  for (final r in rows) {
                    if (r['original']?['author']?['user'] == user) {
                      r.remove('original');
                    }
                  }
                });
              },
            );
          }
          if (error.isNotEmpty) {
            return _empty(
              c,
              error,
              retry: () => _load(more: rows.isNotEmpty && cursor != null),
            );
          }
          if (loading) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(),
              ),
            );
          }
          if (cursor != null) {
            return TextButton(
              onPressed: () => _load(more: true),
              child: const Text('加载更多'),
            );
          }
          return _empty(
            c,
            rows.isNotEmpty
                ? '已经到底了'
                : channel == 'following'
                ? '还没有新帖，去推荐页关注感兴趣的作者吧'
                : '这里还没有帖子',
          );
        },
      ),
    );
    if (!main && widget.user != null) {
      final skin = ShopSkin.of(c);
      final topInset = MediaQuery.paddingOf(c).top;
      final bottomInset = MediaQuery.paddingOf(c).bottom;
      return _SquarePulseScope(
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light.copyWith(
            statusBarColor: Colors.transparent,
          ),
          child: Scaffold(
            backgroundColor: p.pageBg,
            body: Stack(
              children: [
                Positioned.fill(child: JadeAmbientBackdrop(palette: p)),
                if (skin.suite > 0)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: Opacity(
                        opacity: p.isDark ? 0.34 : 0.24,
                        child: ShopSuiteAmbientLayer(suite: skin.suite),
                      ),
                    ),
                  ),
                MediaQuery.removePadding(
                  context: c,
                  removeTop: true,
                  child: RefreshIndicator(
                    onRefresh: () => _load(),
                    child: ListView.builder(
                      controller: scroll,
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: EdgeInsets.only(bottom: bottomInset + 56),
                      itemCount: rows.length + 2,
                      itemBuilder: (c, i) {
                        if (i == 0) {
                          if (person.isNotEmpty) {
                            return _Profile(
                              person,
                              () => _load(),
                              topInset: topInset,
                            );
                          }
                          return Padding(
                            padding: EdgeInsets.fromLTRB(
                              16,
                              topInset + 10,
                              16,
                              12,
                            ),
                            child: Row(
                              children: [
                                JadeGlassCircleButton(
                                  icon: Icons.arrow_back_ios_new_rounded,
                                  size: 38,
                                  iconSize: 17,
                                  tooltip: '返回',
                                  onPressed: () => Navigator.pop(c),
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  widget.title ?? '作者主页',
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }
                        if (i <= rows.length) {
                          final d = rows[i - 1];
                          return Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: _Post(
                              d,
                              () => _refreshCard(d),
                              key: ValueKey(d['id']),
                              onBlock: () {
                                final user = d['author']['user'];
                                setState(() {
                                  rows.removeWhere(
                                    (r) => r['author']['user'] == user,
                                  );
                                });
                              },
                            ),
                          );
                        }
                        if (error.isNotEmpty) {
                          return _empty(
                            c,
                            error,
                            retry: () =>
                                _load(more: rows.isNotEmpty && cursor != null),
                          );
                        }
                        if (loading) {
                          return const Center(
                            child: Padding(
                              padding: EdgeInsets.all(24),
                              child: CircularProgressIndicator(),
                            ),
                          );
                        }
                        if (cursor != null) {
                          return TextButton(
                            onPressed: () => _load(more: true),
                            child: const Text('加载更多'),
                          );
                        }
                        return _empty(
                          c,
                          rows.isNotEmpty ? '已经到底了' : '这里还没有帖子',
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (!main) {
      return _SquarePulseScope(
        child: JadeGlassPageScaffold(title: widget.title!, body: body),
      );
    }
    final skin = ShopSkin.of(c);
    final bottomInset = MediaQuery.paddingOf(c).bottom;
    return _SquarePulseScope(
      child: ColoredBox(
        color: p.pageBg,
        child: Stack(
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
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: _heading(c),
                  ),
                  Expanded(child: body),
                ],
              ),
            ),
            Positioned(
              right: 16,
              bottom: bottomInset + 16,
              child: _SqComposeFab(onPressed: compose),
            ),
          ],
        ),
      ),
    );
  }
}

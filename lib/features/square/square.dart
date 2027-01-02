import '../flash/flash.dart' show flash, FlashTile;
import '../../shared/widgets/jade_glass_effects.dart';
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
import '../games/game_room.dart' show BuiltInGame;
import '../games/games_page.dart' show openGame;
import '../games/game_session.dart' show GameSession;
part 'creator.dart';
part 'hubs.dart';
part 'compose.dart';
part 'community.dart';
part 'post.dart';

typedef Sq = Map<String, dynamic>;
String get _me => GlobalUtil().userName ?? '';
final squareUnread = ValueNotifier(0);
String _badgeOwner = '';
@visibleForTesting
Future<Sq> Function(Sq)? squareRequestOverride;
String _nonce() =>
    base64UrlEncode(List.generate(18, (_) => Random.secure().nextInt(256)));
String _time(dynamic n) => DateFormat(
  'yyyy年M月d日 HH:mm',
).format(DateTime.fromMillisecondsSinceEpoch(n as int));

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
    if (op == 'hub' && result['code'] == 429) throw '已达到创建或申请上限，请稍后再试';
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
Widget _chip(
  BuildContext c,
  String label,
  VoidCallback onTap, {
  bool active = false,
  IconData? icon,
}) {
  final p = _p(c);
  return ActionChip(
    avatar: icon == null ? null : Icon(icon, size: 16, color: p.accentIcon),
    backgroundColor: active ? p.jadeTileBg : p.softChipBg,
    side: BorderSide(color: active ? p.accentIcon : p.softChipBorder),
    label: Text(
      label,
      style: TextStyle(
        fontWeight: FontWeight.w600,
        color: active ? p.jadeIcon : p.textPrimary,
      ),
    ),
    onPressed: onTap,
  );
}

Widget _avatar(BuildContext c, Sq a, {double size = 40}) {
  final p = _p(c);
  final name = a['name'] as String? ?? '';
  final fallback = Center(
    child: Text(
      name.isEmpty ? '星' : name.characters.first,
      style: TextStyle(color: p.jadeIcon, fontWeight: FontWeight.bold),
    ),
  );
  return DressedAvatar(
    style: _style(a, 'frame'),
    child: Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(colors: [p.jadeTileBg, p.tealTileBg]),
        border: Border.all(color: p.glassCardBorder),
      ),
      child: (a['avatar'] ?? '') == ''
          ? fallback
          : Image.network(
              GlobalUtil().getImageURL(a['user'], a['avatar']),
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => fallback,
            ),
    ),
  );
}

Widget _empty(BuildContext c, String label, {VoidCallback? retry}) {
  final p = _p(c);
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 42, horizontal: 12),
    child: Column(
      children: [
        Icon(Icons.auto_awesome_rounded, color: p.accentIcon, size: 36),
        const SizedBox(height: 12),
        Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(color: p.textSecondary, height: 1.6),
        ),
        if (retry != null)
          TextButton(onPressed: retry, child: const Text('重新加载')),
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
    final choice = await _menu(context, '我的广场', [
      '我的主页',
      '收藏夹',
      '浏览历史',
      '草稿箱',
      '兴趣与隐私',
      '通知设置',
    ]);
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
    final q = await _prompt(context, '搜索星广场', hint: '帖子、话题或作者');
    if (!mounted || q == null || q.isEmpty) return;
    await visit(SquarePage(title: '搜索 · $q', q: q, channel: 'search'));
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '星广场',
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  letterSpacing: .6,
                ),
              ),
            ),
            IconButton(
              tooltip: '搜索',
              onPressed: search,
              icon: const Icon(Icons.search_rounded),
            ),
            ValueListenableBuilder(
              valueListenable: squareUnread,
              builder: (_, n, _) => IconButton(
                tooltip: '消息中心',
                onPressed: () => visit(const SquareInbox()),
                icon: Badge.count(
                  count: n,
                  isLabelVisible: n > 0,
                  child: const Icon(Icons.notifications_none_rounded),
                ),
              ),
            ),
            IconButton(
              tooltip: '我的广场',
              icon: const Icon(Icons.person_outline_rounded),
              onPressed: init.isEmpty ? null : options,
            ),
          ],
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final e in const {
                'following': '关注',
                'recommend': '推荐',
                'hot': '热门',
                'hubs': '星圈',
                'city': '同城',
              }.entries)
                InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => e.key == 'hubs'
                      ? visit(const HubDirectory())
                      : switchTab(e.key),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 18, 6),
                    child: Column(
                      children: [
                        Text(
                          e.value,
                          style: TextStyle(
                            color: channel == e.key
                                ? p.textPrimary
                                : p.textSecondary,
                            fontSize: 17,
                            fontWeight: channel == e.key
                                ? FontWeight.w900
                                : FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 5),
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          height: 4,
                          width: channel == e.key ? 22 : 0,
                          decoration: BoxDecoration(
                            color: skin.suite == 0
                                ? p.accentIcon
                                : Theme.of(c).colorScheme.primary,
                            borderRadius: BorderRadius.circular(9),
                          ),
                        ),
                      ],
                    ),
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
    final tags = (extra['topics'] as List? ?? []).cast<String>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (extra['hub'] != null) hubHeader(c, extra['hub']),
        if (widget.tag != null)
          Wrap(
            spacing: 6,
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
        if (main)
          JadeGlassCard(
            child: InkWell(
              onTap: compose,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [p.jadeTileBg, p.glassCardBg, p.tealTileBg],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.auto_awesome_rounded,
                      color: p.accentIcon,
                      size: 27,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        '分享你的新鲜事',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: p.textPrimary,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: compose,
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('发帖'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (channel == 'city')
          ListTile(
            title: Text(
              (init['prefs']?['city'] ?? '') == ''
                  ? '选择浏览城市'
                  : init['prefs']['city'],
            ),
            subtitle: const Text('只展示作者主动公开城市的帖子'),
            trailing: const Icon(Icons.tune),
            onTap: init['prefs'] == null
                ? null
                : () => visit(_Preferences(data: init)),
          ),
        if (main && tags.isNotEmpty && channel != 'following')
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  TextButton.icon(
                    onPressed: () async {
                      final tag = await _menu(c, '热搜榜', [
                        for (var i = 0; i < tags.length; i++)
                          '${i + 1}  ${tags[i]}',
                      ]);
                      if (tag != null && mounted) {
                        _topic(tags[int.parse(tag.split(' ').first) - 1]);
                      }
                    },
                    icon: const Icon(Icons.local_fire_department_rounded),
                    label: const Text('热搜'),
                  ),
                  for (final t in tags.take(5))
                    Padding(
                      padding: const EdgeInsets.only(right: 7),
                      child: _chip(c, '#$t', () => _topic(t)),
                    ),
                ],
              ),
            ),
          ),
        if (widget.q != null)
          TextButton.icon(
            onPressed: () => visit(_People('search', widget.q!)),
            icon: const Icon(Icons.person_search),
            label: const Text('搜索相关用户'),
          ),
        if (channel == 'history')
          TextButton(
            onPressed: () async {
              if (await _prompt(c, '清空浏览历史？', danger: true) != null &&
                  c.mounted &&
                  await _do(c, 'clear', {})) {
                _load();
              }
            },
            child: const Text('清空浏览记录'),
          ),
        if (widget.tag != null)
          Wrap(
            spacing: 8,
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
              ),
              _chip(c, '参与讨论', compose),
            ],
          ),
        if (person.isNotEmpty) _Profile(person, () => _load()),
        const SizedBox(height: 10),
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
    if (!main) return JadeGlassPageScaffold(title: widget.title!, body: body);
    return ColoredBox(
      color: p.pageBg,
      child: Stack(
        children: [
          Positioned.fill(child: JadeAmbientBackdrop(palette: p)),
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
        ],
      ),
    );
  }
}

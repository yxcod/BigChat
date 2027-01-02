import '../../core/cache/app_image_cache.dart';
import '../../core/media/chat_file.dart';
import '../chat/data/hidden_messages_store.dart';
import 'package:dio/dio.dart' show Options;
import '../../core/network/large_transfer.dart' show transferAccountKey;
import '../../shared/widgets/message_action_menu.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show EagerGestureRecognizer;
import 'package:intl/intl.dart' show DateFormat;
import '../../core/media/app_media_url.dart';
import '../../model/messageModel.dart';
import '../../shared/widgets/app_modal.dart';
import '../../shared/widgets/jade_glass_scaffold.dart';
import '../../shared/widgets/photo_preview.dart';
import '../../shared/widgets/user_avatar.dart';
import '../../utils/gloabl.dart';
import '../../utils/http.dart';
import '../../utils/storageUtil.dart';
import '../star_shop/skin.dart';
part 'desk.dart';
part 'games.dart';
part 'editor.dart';

typedef Data = Map<String, dynamic>;
@visibleForTesting
Future<Data> Function(Data)? circleOverride;

class CircleNoticePreview {
  const CircleNoticePreview({this.id, required this.title});
  final int? id;
  final String title;
}

final _circleNoticeInviteRe = RegExp(
  r'^【群互动 #([1-9][0-9]{0,14})】公告板\s*·\s*(.+)$',
);
final _legacyGroupNoticeRe = RegExp(r'^\[群公告\]\s*(.+)$');

CircleNoticePreview? parseCircleNoticePreview(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  final invite = _circleNoticeInviteRe.firstMatch(text);
  if (invite != null) {
    final id = int.tryParse(invite.group(1) ?? '');
    final title = (invite.group(2) ?? '').trim();
    if (title.isNotEmpty) return CircleNoticePreview(id: id, title: title);
  }
  final legacy = _legacyGroupNoticeRe.firstMatch(text);
  if (legacy != null) {
    final title = (legacy.group(1) ?? '').trim();
    if (title.isNotEmpty) return CircleNoticePreview(title: title);
  }
  return null;
}

class CircleNoticeAckStore extends ChangeNotifier {
  CircleNoticeAckStore._();
  static final CircleNoticeAckStore instance = CircleNoticeAckStore._();

  String _owner = '';
  final Set<int> _acked = {};

  String _storageKey(String owner) =>
      'circle_notice_ack_v1_${Uri.encodeComponent(owner)}';

  void _ensureLoaded() {
    final owner = _me.trim();
    if (owner == _owner) return;
    _owner = owner;
    _acked.clear();
    if (owner.isEmpty) return;
    final raw = StorageUtil.getString(_storageKey(owner));
    if (raw == null || raw.isEmpty) return;
    for (final part in raw.split(',')) {
      final id = int.tryParse(part);
      if (id != null && id > 0) _acked.add(id);
    }
  }

  bool isAcknowledged(int? id) {
    if (id == null || id <= 0) return false;
    _ensureLoaded();
    return _acked.contains(id);
  }

  Future<void> markAcknowledged(int id) async {
    if (id <= 0) return;
    _ensureLoaded();
    if (!_acked.add(id)) return;
    if (_acked.length > 200) {
      final sorted = _acked.toList()..sort();
      _acked
        ..clear()
        ..addAll(sorted.skip(sorted.length - 200));
    }
    notifyListeners();
    if (_owner.isNotEmpty) {
      await StorageUtil.setString(_storageKey(_owner), _acked.join(','));
    }
  }

  @visibleForTesting
  void resetForTest() {
    _owner = '';
    _acked.clear();
    notifyListeners();
  }
}

bool _sameIntMap(Map<String, int> a, Map<String, int> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (final e in a.entries) {
    if (b[e.key] != e.value) return false;
  }
  return true;
}

/// Memory + local persistent cache for group member activity levels so
/// [CircleMemberLevelBadge] renders on Frame 0 when entering a group chat
/// without pop-in jitter, while silently refreshing in the background.
class CircleMemberLevelCache {
  CircleMemberLevelCache._();
  static final CircleMemberLevelCache instance = CircleMemberLevelCache._();

  static const Duration _freshTtl = Duration(seconds: 45);
  static const int _maxPrefetchGroups = 6;

  String _owner = '';
  final Map<int, Map<String, int>> _levels = {};
  final Map<int, DateTime> _syncedAt = {};
  final Map<int, Future<Map<String, int>?>> _inflight = {};

  String _storageKey(String owner, int groupId) =>
      'circle_member_levels_v1_${Uri.encodeComponent(owner)}_$groupId';

  void _ensureOwner() {
    final owner = _me.trim();
    if (owner == _owner) return;
    _owner = owner;
    _levels.clear();
    _syncedAt.clear();
    _inflight.clear();
  }

  /// Synchronously returns cached levels from memory or local storage.
  Map<String, int> read(int groupId) {
    if (groupId <= 0) return const {};
    _ensureOwner();
    final mem = _levels[groupId];
    if (mem != null) return mem;
    if (_owner.isEmpty) return const {};
    final raw = StorageUtil.getString(_storageKey(_owner, groupId));
    if (raw == null || raw.isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const {};
      final parsed = <String, int>{};
      decoded.forEach((k, v) {
        final acc = k?.toString().trim() ?? '';
        final lv = (v as num?)?.toInt() ?? 0;
        if (acc.isNotEmpty && lv > 0) parsed[acc] = lv;
      });
      if (parsed.isNotEmpty) {
        final unmodifiable = Map<String, int>.unmodifiable(parsed);
        _levels[groupId] = unmodifiable;
        return unmodifiable;
      }
    } catch (_) {}
    return const {};
  }

  /// Refreshes levels for [groupId] (deduplicated & throttled unless [force]).
  Future<Map<String, int>?> refresh(int groupId, {bool force = false}) {
    if (groupId <= 0) return Future.value(null);
    _ensureOwner();
    final owner = _owner;
    if (owner.isEmpty) return Future.value(null);
    if (circleOverride == null && (GlobalUtil().token ?? '').isEmpty) {
      return Future.value(_levels[groupId]);
    }
    if (!force) {
      final last = _syncedAt[groupId];
      if (last != null && DateTime.now().difference(last) < _freshTtl) {
        return Future.value(_levels[groupId]);
      }
    }
    final existing = _inflight[groupId];
    if (existing != null) return existing;

    final future = () async {
      try {
        final r = await _Api(groupId, null).call('rank');
        if (_me.trim() != owner) return null;
        final map = <String, int>{};
        for (final u in _rows(r['users'])) {
          final acc = u['account']?.toString().trim() ?? '';
          if (acc.isEmpty) continue;
          final xp = (u['xp'] as num?)?.toInt() ?? 0;
          map[acc] = 1 + xp ~/ 100;
        }
        final frozen = Map<String, int>.unmodifiable(map);
        _levels[groupId] = frozen;
        _syncedAt[groupId] = DateTime.now();
        unawaited(
          StorageUtil.setString(_storageKey(owner, groupId), jsonEncode(map)),
        );
        return frozen;
      } catch (_) {
        return _levels[groupId];
      } finally {
        _inflight.remove(groupId);
      }
    }();
    _inflight[groupId] = future;
    return future;
  }

  /// Gently warms the cache for top active group conversations in background.
  void prefetchGroups(Iterable<int> groupIds) {
    _ensureOwner();
    if (_owner.isEmpty) return;
    if (circleOverride == null && (GlobalUtil().token ?? '').isEmpty) return;
    var count = 0;
    for (final gid in groupIds) {
      if (gid <= 0) continue;
      if (count >= _maxPrefetchGroups) break;
      final last = _syncedAt[gid];
      if (last != null && DateTime.now().difference(last) < _freshTtl) {
        continue;
      }
      count++;
      unawaited(refresh(gid));
    }
  }

  @visibleForTesting
  void resetForTest() {
    _owner = '';
    _levels.clear();
    _syncedAt.clear();
    _inflight.clear();
  }
}
const _faces = ['👍', '❤️', '😂', '🎉', '👏', '🥹', '🔥', '🎮'];
const _tools = {
  'poll': ('群投票', Icons.poll_rounded),
  'chain': ('群接龙', Icons.format_list_numbered_rounded),
  'notice': ('公告板', Icons.campaign_rounded),
  'search': ('查找聊天内容', Icons.manage_search_rounded),
  'marks': ('置顶与精华', Icons.bookmarks_rounded),
  'rank': ('签到与荣誉', Icons.workspace_premium_rounded),
  'games': ('群游戏记录', Icons.history_rounded),
  'dice': ('掷骰子', Icons.casino_rounded),
  'wheel': ('幸运转盘', Icons.donut_large_rounded),
  'truth': ('真心话大冒险', Icons.style_rounded),
  'draw': ('你画我猜', Icons.draw_rounded),
};
const _toolKeys = ['poll', 'chain', 'notice', 'marks', 'rank'];
const _games = ['dice', 'wheel', 'truth', 'draw'];
const _toolSubtitles = {
  'poll': '单选/匿名',
  'chain': '报名统计',
  'notice': '已读确认',
  'search': '按人/日期',
  'marks': '重要沉淀',
  'rank': '成长活跃',
  'dice': '随机拼手气',
  'wheel': '聚餐/抽签',
  'truth': '聚会破冰',
  'draw': '5分钟猜词',
};
const _toolGradients = <String, List<Color>>{
  'poll': [Color(0xFF10B981), Color(0xFF059669)],
  'chain': [Color(0xFF0EA5E9), Color(0xFF2563EB)],
  'notice': [Color(0xFFF59E0B), Color(0xFFEA580C)],
  'search': [Color(0xFF6366F1), Color(0xFF4F46E5)],
  'marks': [Color(0xFFEC4899), Color(0xFFDB2777)],
  'rank': [Color(0xFF8B5CF6), Color(0xFF7C3AED)],
  'games': [Color(0xFF3B82F6), Color(0xFF6366F1)],
  'dice': [Color(0xFF0EA5E9), Color(0xFF2563EB)],
  'wheel': [Color(0xFFF59E0B), Color(0xFFE11D48)],
  'truth': [Color(0xFF8B5CF6), Color(0xFFEC4899)],
  'draw': [Color(0xFF10B981), Color(0xFF0D9488)],
};
const _types = ['全部', '文字', '图片', '语音', '视频', '文件'];
String _date(dynamic ms) => DateFormat(
  'MM月dd日 HH:mm',
).format(DateTime.fromMillisecondsSinceEpoch(ms as int));
String _summary(Data m) => m['type'] == 5
    ? '[文件] ${ChatFilePayload.parse(m['body']).originalName}'
    : m['type'] == 1
    ? m['body']
    : '[${_types[m['type']]}]';
List<Data> _rows(dynamic list) => (list as List? ?? []).cast<Data>();
String get _me => GlobalUtil().userName ?? '';
void _toast(BuildContext c, String msg) {
  if (c.mounted) {
    ScaffoldMessenger.maybeOf(c)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }
}

class _Api {
  _Api(this.group, this.peer) : actor = _me;
  final int? group;
  final String? peer;
  final String actor;
  Future<Data> call(String op, [Data fields = const {}]) async {
    if (actor.isEmpty || _me != actor) throw '请重新进入聊天';
    final body = {
      'op': op,
      if (group != null) 'group': group else 'peer': peer,
      ...fields,
    };
    late Data result;
    try {
      result = circleOverride != null
          ? await circleOverride!(body)
          : Data.from(
              (await HttpUtil().post(
                '/api/circle',
                data: body,
                options: Options(extra: {transferAccountKey: actor}),
              )).data,
            );
    } catch (_) {
      throw '暂时无法连接群互动服务，请稍后重试';
    }
    if (actor != _me) throw '账号已切换';
    if (result['code'] != 100) {
      throw switch (result['code']) {
        400 => '请检查内容长度、选项和重复项',
        403 => '暂无操作权限，请检查成员或好友状态',
        404 => '内容已失效，请刷新',
        409 => '活动已结束或收藏数量已达上限',
        413 => '内容过多，请精简',
        429 => '操作太快，请稍后再试',
        _ => '互动服务暂不可用，请稍后再试',
      };
    }
    if (group != null &&
        (result.containsKey('messages') ||
            result.containsKey('pin') ||
            result.containsKey('star') ||
            result['item']?['photo'] != null)) {
      final hidden = HiddenMessagesStore().load(
        actor,
        GlobalUtil.groupConversationKey(group!),
      );
      if (hidden.isNotEmpty) {
        for (final key in ['messages', 'pin', 'star']) {
          final rows = _rows(result[key]);
          if (key == 'messages' && rows.length == 30) {
            result['next'] = rows.last['id'];
          }
          result[key] = rows.where((m) => !hidden.contains(m['id'])).toList();
        }
        if (hidden.contains(result['item']?['photo']?['id'])) {
          result['item'].remove('photo');
        }
      }
    }
    return result;
  }
}

// One batched request per visible conversation, including only mounted messages.
class CircleChat extends StatefulWidget {
  const CircleChat({
    super.key,
    this.group,
    this.peer,
    required this.child,
    this.announce,
  });
  final int? group;
  final String? peer;
  final Widget child;
  final ValueChanged<String>? announce;
  static Future<void> openOf(BuildContext context, [Data? item]) async {
    final state = context.findAncestorStateOfType<_Chat>();
    if (state != null) await state.open(item);
  }

  @override
  State<CircleChat> createState() => _Chat();
}

/// Opens the redesigned group message search screen directly from Group Settings.
Future<void> openGroupMessageSearch(
  BuildContext context, {
  required int groupId,
}) async {
  await Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) =>
          _Desk(_Api(groupId, null), null, initial: const {'kind': 'search'}),
    ),
  );
}

class _Chat extends State<CircleChat> {
  late final api = _Api(widget.group, widget.peer);
  final visible = <int, int>{};
  final data = ValueNotifier<Data>({});
  late final ValueNotifier<Map<String, int>> memberLevels =
      ValueNotifier<Map<String, int>>(
        widget.group != null
            ? CircleMemberLevelCache.instance.read(widget.group!)
            : const {},
      );
  Timer? periodic, debounce;
  bool busy = false, again = false;
  int generation = 0;
  @override
  void initState() {
    super.initState();
    // Kick off level sync immediately (0ms delay, parallel to sync) so even
    // first-time uncached entries resolve during the route transition.
    if (widget.group != null) unawaited(_syncLevels());
    schedule();
    periodic = Timer.periodic(const Duration(seconds: 9), (_) => sync());
  }

  void schedule() {
    debounce?.cancel();
    debounce = Timer(const Duration(milliseconds: 380), sync);
  }

  @override
  void dispose() {
    periodic?.cancel();
    debounce?.cancel();
    data.dispose();
    memberLevels.dispose();
    super.dispose();
  }

  Future<void> _syncLevels({bool force = false}) async {
    final groupId = api.group;
    if (!mounted || groupId == null) return;
    final fresh = await CircleMemberLevelCache.instance.refresh(
      groupId,
      force: force,
    );
    if (!mounted || fresh == null) return;
    if (!_sameIntMap(memberLevels.value, fresh)) {
      memberLevels.value = fresh;
    }
  }

  Future<void> sync() async {
    if (!mounted ||
        _me != api.actor ||
        _me.isEmpty ||
        ModalRoute.of(context)?.isCurrent != true ||
        (WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed) !=
            AppLifecycleState.resumed) {
      return;
    }
    if (api.group == null && ((api.peer ?? '').isEmpty || visible.isEmpty)) {
      return;
    }
    if (busy) {
      again = true;
      return;
    }
    busy = true;
    final seq = generation;
    try {
      final r = await api.call('sync', {
        'ids': visible.keys.take(100).toList(),
      });
      if (mounted && seq == generation) {
        data.value = r;
        if (api.group != null) unawaited(_syncLevels());
      }
    } catch (_) {
      if (mounted && seq == generation) data.value = {};
    } finally {
      busy = false;
      if (again && mounted) {
        again = false;
        schedule();
      }
    }
  }

  Future<void> open([Data? item]) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => _Desk(api, widget.announce, initial: item),
      ),
    );
    if (mounted) {
      sync();
      if (api.group != null) unawaited(_syncLevels(force: true));
    }
  }

  @override
  Widget build(BuildContext c) => widget.child;
}

/// Sculpted tiered group-activity level badge displayed alongside a member's
/// name in group chat. Tapping opens the group's Sign-in & Honor screen.
class CircleMemberLevelBadge extends StatelessWidget {
  const CircleMemberLevelBadge({
    super.key,
    required this.account,
    this.margin = EdgeInsets.zero,
  });

  final String? account;
  final EdgeInsetsGeometry margin;

  static (String title, IconData icon, List<Color> colors, Color border)
  tierForLevel(int level) {
    if (level >= 20) {
      return (
        '传说',
        Icons.workspace_premium_rounded,
        const [Color(0xFF312E81), Color(0xFF7C3AED), Color(0xFFF59E0B)],
        const Color(0xDDFDE047),
      );
    }
    if (level >= 10) {
      return (
        '璀璨',
        Icons.diamond_rounded,
        const [Color(0xFFF59E0B), Color(0xFFEA580C)],
        const Color(0xCCFEF08A),
      );
    }
    if (level >= 6) {
      return (
        '星耀',
        Icons.auto_awesome_rounded,
        const [Color(0xFF7C3AED), Color(0xFFEC4899)],
        const Color(0x99FFFFFF),
      );
    }
    if (level >= 3) {
      return (
        '活跃',
        Icons.bolt_rounded,
        const [Color(0xFF2563EB), Color(0xFF06B6D4)],
        const Color(0x99FFFFFF),
      );
    }
    return (
      level >= 2 ? '萌新' : '初见',
      Icons.eco_rounded,
      const [Color(0xFF14B8A6), Color(0xFF0EA5E9)],
      const Color(0x88FFFFFF),
    );
  }

  @override
  Widget build(BuildContext context) {
    final uid = account?.trim() ?? '';
    if (uid.isEmpty) return const SizedBox.shrink();
    final chat = context.findAncestorStateOfType<_Chat>();
    if (chat == null || chat.api.group == null) return const SizedBox.shrink();
    final motif = ShopSkin.of(context).spec.ambientMotif;
    final double radius = switch (motif) {
      ShopAmbientMotif.quantumOrbit => 5.0,
      ShopAmbientMotif.silverAurora => 6.5,
      _ => 999.0,
    };

    return ValueListenableBuilder<Map<String, int>>(
      valueListenable: chat.memberLevels,
      builder: (context, levels, _) {
        final level = levels[uid];
        if (level == null || level <= 0) return const SizedBox.shrink();
        final (title, icon, colors, border) = tierForLevel(level);
        return Padding(
          padding: margin,
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(radius),
            child: InkWell(
              key: ValueKey('circle_level_badge_$uid'),
              borderRadius: BorderRadius.circular(radius),
              onTap: () => chat.open(const {'kind': 'rank'}),
              child: Ink(
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 1.5,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(radius),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: colors,
                  ),
                  border: Border.all(
                    color: motif == ShopAmbientMotif.quantumOrbit
                        ? const Color(0xCC22D3EE)
                        : border,
                    width: 0.75,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: colors.first.withValues(alpha: 0.28),
                      blurRadius: 6,
                      offset: const Offset(0, 1.5),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      icon,
                      size: 10.5,
                      color: level >= 20
                          ? const Color(0xFFFEF08A)
                          : Colors.white,
                    ),
                    const SizedBox(width: 2.5),
                    Text(
                      'Lv.$level $title',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        height: 1.15,
                        letterSpacing: 0.15,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Minimalist floating announcement strip shown at the top of a group chat
/// ONLY when there is an unconfirmed group announcement; disappears as soon as
/// the user confirms it.
class CircleNoticeBanner extends StatelessWidget {
  const CircleNoticeBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final chat = context.findAncestorStateOfType<_Chat>();
    if (chat == null) return const SizedBox.shrink();
    final p = JadeGlassPalette.of(context);
    final skin = ShopSkin.of(context);
    final spec = skin.spec;
    final dark = p.isDark;
    final accent = spec.accent(dark);
    final accentEnd = dark ? spec.accentEndDark : spec.accentEndLight;

    return ListenableBuilder(
      listenable: Listenable.merge([chat.data, CircleNoticeAckStore.instance]),
      builder: (context, _) {
        final rawNotice = chat.data.value['notice'];
        final Data? notice = rawNotice is Map
            ? Data.from(rawNotice)
            : null;
        final int? noticeId = (notice?['id'] as num?)?.toInt();
        final bool visible =
            notice != null &&
            notice['ack'] != true &&
            !CircleNoticeAckStore.instance.isAcknowledged(noticeId);

        return AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: !visible
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
                  child: Material(
                    key: const ValueKey('circle_notice_banner'),
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => chat.open({'id': noticeId}),
                      child: Ink(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          gradient: LinearGradient(
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                            colors: [
                              Color.alphaBlend(
                                accent.withValues(alpha: dark ? 0.24 : 0.12),
                                p.glassCardBg,
                              ),
                              Color.alphaBlend(
                                accentEnd.withValues(alpha: dark ? 0.16 : 0.08),
                                p.glassCardBg,
                              ),
                            ],
                          ),
                          border: Border.all(
                            color: accent.withValues(alpha: dark ? 0.42 : 0.28),
                            width: 1,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: accent.withValues(
                                alpha: dark ? 0.16 : 0.10,
                              ),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2.5,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                gradient: LinearGradient(
                                  colors: [accent, accentEnd],
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.campaign_rounded,
                                    size: 12.5,
                                    color: Colors.white,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    notice['remind'] != null ? '提醒确认' : '群公告',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      height: 1.15,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${notice['title'] ?? ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '去确认 ›',
                              style: TextStyle(
                                color: accent,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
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
    );
  }
}

class CircleBar extends StatelessWidget {
  const CircleBar({super.key});
  @override
  Widget build(BuildContext c) {
    final s = c.findAncestorStateOfType<_Chat>()!;
    final p = JadeGlassPalette.of(c);
    return ValueListenableBuilder<Data>(
      valueListenable: s.data,
      builder: (c, d, _) {
        final pins = _rows(d['pin']);
        final a = d['notice'] ?? d['last'];
        return Material(
          color: p.glassCardBg,
          child: Row(
            children: [
              TextButton.icon(
                onPressed: s.open,
                icon: const Icon(Icons.dashboard_customize_rounded, size: 18),
                label: const Text('群互动'),
              ),
              if (pins.isNotEmpty)
                TextButton.icon(
                  onPressed: () => s.open({'kind': 'marks'}),
                  icon: const Icon(Icons.push_pin_rounded, size: 15),
                  label: Text('${pins.length}'),
                ),
              Expanded(
                child: InkWell(
                  onTap: () =>
                      s.open(a ?? (pins.isEmpty ? null : {'kind': 'marks'})),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text(
                      a != null
                          ? '${d['notice'] != null ? (a['remind'] != null ? '提醒确认' : '待确认') : _tools[a['kind']]!.$1} · ${a['title']}'
                          : pins.isNotEmpty
                          ? _summary(pins.first)
                          : '投票 · 接龙 · 小游戏',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: d['notice'] != null
                            ? p.accentIcon
                            : p.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: '搜索群消息',
                icon: const Icon(Icons.search_rounded, size: 21),
                onPressed: () => s.open({'kind': 'search'}),
              ),
            ],
          ),
        );
      },
    );
  }
}

class CircleReaction extends StatefulWidget {
  const CircleReaction(this.message, {super.key, required this.child});
  final Widget child;
  final Message message;
  @override
  State<CircleReaction> createState() => _Reaction();
}

class _Reaction extends State<CircleReaction> {
  late final _Chat chat;
  int? registered;
  bool working = false;
  @override
  void initState() {
    super.initState();
    chat = context.findAncestorStateOfType<_Chat>()!;
    track();
  }

  @override
  void didUpdateWidget(CircleReaction old) {
    super.didUpdateWidget(old);
    track();
  }

  void track() {
    final m = widget.message;
    final id =
        m.isPrivacy ||
            m.isFriendVerification ||
            m.messageType == MessageType.system ||
            m.status == MessageStatus.failed ||
            m.status == MessageStatus.sending ||
            m.msgId <= 0
        ? null
        : m.msgId;
    if (id == registered) return;
    release();
    registered = id;
    if (id != null) {
      chat.visible.update(id, (i) => i + 1, ifAbsent: () => 1);
      chat.schedule();
    }
  }

  void release() {
    final id = registered;
    if (id != null) {
      if (chat.visible[id] == 1) {
        chat.visible.remove(id);
      } else {
        chat.visible[id] = chat.visible[id]! - 1;
      }
    }
  }

  @override
  void dispose() {
    release();
    super.dispose();
  }

  String get ref =>
      '$registered${chat.api.group != null
          ? ""
          : widget.message.isMe
          ? "m"
          : "p"}';
  Future<void> respond(Data icons, [int? direct]) async {
    if (working) return;
    final id = registered, key = ref;
    final state = chat.data.value;
    final action =
        direct?.toString() ??
        await showAppMenu<String>(
          context: context,
          title: '消息互动',
          items: (sheet) => [
            Wrap(
              spacing: 4,
              children: [
                for (int i = 0; i < _faces.length; i++)
                  IconButton(
                    tooltip: '回应 ${_faces[i]}',
                    isSelected: icons['$i']?[_me] == true,
                    style: IconButton.styleFrom(
                      backgroundColor: icons['$i']?[_me] == true
                          ? JadeGlassPalette.of(sheet).softChipBg
                          : null,
                    ),
                    onPressed: () => Navigator.pop(sheet, '$i'),
                    icon: Text(_faces[i], style: const TextStyle(fontSize: 24)),
                  ),
              ],
            ),
            for (final e in icons.entries)
              ListTile(
                leading: Text(_faces[int.parse(e.key)]),
                title: Text((e.value as Map).keys.join('、')),
              ),
            if (state['admin'] == true)
              for (final k in ['pin', 'star'])
                ListTile(
                  leading: Icon(_tools['marks']!.$2),
                  title: Text(
                    k == 'pin'
                        ? (_rows(state['pin']).any((m) => m['id'] == id)
                              ? '取消置顶'
                              : '置顶消息')
                        : '加入群精华',
                  ),
                  onTap: () => Navigator.pop(sheet, k),
                ),
          ],
        );
    if (!mounted ||
        action == null ||
        registered != id ||
        key != ref ||
        working) {
      return;
    }
    working = true;
    try {
      if (action == 'pin' || action == 'star') {
        final on =
            action == 'star' || !_rows(state['pin']).any((m) => m['id'] == id);
        await chat.api.call('mark', {'id': id, 'kind': action, 'on': on});
        if (mounted) {
          _toast(
            context,
            on ? '已添加到${action == 'pin' ? '置顶' : '群精华'}' : '已取消置顶',
          );
        }
      } else {
        final result = await chat.api.call('react', {
          'ids': [id],
          'mine': widget.message.isMe,
          'emoji': int.parse(action),
          'on': icons[action]?[_me] != true,
        });
        if (!mounted) return;
        chat.generation++;
        chat.data.value = {
          ...chat.data.value,
          'reactions': {
            ...?chat.data.value['reactions'] as Data?,
            key: result['reactions'][key] ?? <String, dynamic>{},
          },
        };
      }
      if (mounted) chat.schedule();
    } catch (e) {
      if (mounted) _toast(context, '$e');
    } finally {
      working = false;
    }
  }

  @override
  Widget build(BuildContext c) {
    final p = JadeGlassPalette.of(c);
    return ValueListenableBuilder<Data>(
      valueListenable: chat.data,
      builder: (c, d, _) {
        final available = registered != null && d['code'] == 100;
        final Data icons = available
            ? (d['reactions']?[ref] ?? <String, dynamic>{})
            : <String, dynamic>{};
        void open() {
          if (mounted && registered != null) respond(icons);
        }

        return Column(
          children: [
            MessageInteractionScope(
              open: available ? open : null,
              child: GestureDetector(
                onLongPress: available ? open : null,
                child: widget.child,
              ),
            ),
            if (icons.isNotEmpty)
              Align(
                alignment: widget.message.isMe
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 46),
                  child: Wrap(
                    spacing: 4,
                    children: [
                      for (final e in icons.entries)
                        ActionChip(
                          visualDensity: VisualDensity.compact,
                          backgroundColor: e.value[_me] == true
                              ? p.emeraldTileBg
                              : p.softChipBg,
                          label: Text(
                            '${_faces[int.parse(e.key)]} ${e.value.length}',
                          ),
                          onPressed: () => respond(icons, int.parse(e.key)),
                        ),
                      IconButton(
                        tooltip: '消息互动',
                        icon: Icon(
                          Icons.add_reaction_outlined,
                          size: 17,
                          color: p.textSecondary,
                        ),
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints(
                          minHeight: 32,
                          minWidth: 36,
                        ),
                        padding: EdgeInsets.zero,
                        onPressed: () => respond(icons),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

Widget? circleInvite(BuildContext context, Message message) {
  if (message.isPrivacy || !message.content.startsWith('【群互动 #')) return null;
  final match = RegExp(
    r'^【群互动 #([1-9][0-9]{0,14})】(.+)$',
  ).firstMatch(message.content);
  final chat = context.findAncestorStateOfType<_Chat>();
  if (match == null || chat == null) return null;
  final id = int.parse(match[1]!);
  final p = JadeGlassPalette.of(context);
  final spec = ShopSkin.of(context).spec;
  final accent = spec.accent(p.isDark);
  final accentEnd = p.isDark ? spec.accentEndDark : spec.accentEndLight;
  final raw = match[2]!.trim();
  final sep = raw.indexOf(' · ');
  final tag = sep > 0 ? raw.substring(0, sep).trim() : '群互动';
  final headline = sep > 0 ? raw.substring(sep + 3).trim() : raw;
  return Semantics(
    button: true,
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => chat.open({'id': id}),
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * .68,
          ),
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                p.glassCardBg,
                Color.alphaBlend(
                  accent.withValues(alpha: p.isDark ? 0.14 : 0.08),
                  p.glassCardBg,
                ),
              ],
            ),
            border: Border.all(
              color: accent.withValues(alpha: p.isDark ? 0.36 : 0.24),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: accent.withValues(alpha: p.isDark ? 0.16 : 0.09),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  gradient: LinearGradient(
                    colors: [
                      accent.withValues(alpha: p.isDark ? 0.24 : 0.13),
                      accentEnd.withValues(alpha: p.isDark ? 0.18 : 0.09),
                    ],
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.auto_awesome_mosaic_rounded,
                      size: 12.5,
                      color: accent,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      tag,
                      style: TextStyle(
                        color: accent,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                headline,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: p.textPrimary,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '查看群互动',
                    style: TextStyle(
                      color: accent,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(Icons.chevron_right_rounded, size: 16, color: accent),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../utils/WebSocketManager.dart';
import '../../utils/gloabl.dart';
import '../../utils/http.dart';
import '../../utils/storageUtil.dart';
import 'spark_model.dart';

typedef SparkApiOverride = Future<Map<String, dynamic>> Function(
  Map<String, dynamic> payload,
);

/// Global reactive store for the Friend Spark System.
///
/// - Restores per-user cached sparks instantly on cold start (zero UI jump).
/// - Syncs with `POST /api/spark` (`list` / `detail` / `stoke`).
/// - Listens to real-time WebSocket `sparkUpdate` & `sparkStoke` events so both
///   friends see ignition, renewal, level-up, and space stoking live!
class SparkStore extends ChangeNotifier {
  SparkStore._();
  static final SparkStore instance = SparkStore._();

  static const _cachePrefix = 'friend_sparks_v1.';

  @visibleForTesting
  static SparkApiOverride? apiOverride;

  final Map<String, FriendSpark> _byPeer = {};
  final StreamController<SparkRealtimeEvent> _events =
      StreamController<SparkRealtimeEvent>.broadcast();

  Stream<SparkRealtimeEvent> get events => _events.stream;

  String? _owner;
  bool _syncing = false;
  DateTime? _lastSyncAt;
  WebSocketMessageSubscription? _wsSub;

  FriendSpark? of(String peer) => _byPeer[peer.trim()];
  Map<String, FriendSpark> get all => Map.unmodifiable(_byPeer);

  void ensureListening() {
    _wsSub ??= WebSocketManager().addMessageListener(_handleWsMessage);
  }

  void _handleWsMessage(dynamic raw) {
    if (raw is! Map) return;
    final type = raw['type']?.toString();
    if (type != 'sparkUpdate' && type != 'sparkStoke') return;
    final sparkRaw = raw['spark'];
    if (sparkRaw is! Map) return;
    final spark = FriendSpark.fromJson(Map<String, dynamic>.from(sparkRaw));
    if (spark.peer.isEmpty) return;
    _byPeer[spark.peer] = spark;
    _persistCache();
    notifyListeners();
    final kind = type == 'sparkStoke'
        ? 'stoke'
        : (raw['event']?.toString() ?? 'renewed');
    final prevLv = (raw['prevLevel'] as num?)?.toInt() ?? spark.level;
    _events.add(
      SparkRealtimeEvent(
        kind: kind,
        peer: spark.peer,
        spark: spark,
        prevLevel: prevLv,
      ),
    );
  }

  void clear() {
    _owner = null;
    _lastSyncAt = null;
    if (_byPeer.isNotEmpty) {
      _byPeer.clear();
      notifyListeners();
    }
  }

  @visibleForTesting
  void seedForTest(Iterable<FriendSpark> sparks) {
    _byPeer.clear();
    for (final s in sparks) {
      if (s.peer.isNotEmpty) _byPeer[s.peer] = s;
    }
    notifyListeners();
  }

  @visibleForTesting
  void emitEventForTest(SparkRealtimeEvent event) {
    _byPeer[event.peer] = event.spark;
    notifyListeners();
    _events.add(event);
  }

  void restoreCachedForCurrentUser() {
    ensureListening();
    final owner = GlobalUtil().userName?.trim() ?? '';
    if (owner.isEmpty) return;
    if (_owner == owner && _byPeer.isNotEmpty) return;
    _owner = owner;
    try {
      final raw = StorageUtil.getString('$_cachePrefix$owner');
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      var changed = false;
      for (final item in decoded) {
        if (item is! Map) continue;
        final s = FriendSpark.fromJson(Map<String, dynamic>.from(item));
        if (s.peer.isNotEmpty) {
          _byPeer[s.peer] = s;
          changed = true;
        }
      }
      if (changed) notifyListeners();
    } catch (_) {}
  }

  void _persistCache() {
    final owner = GlobalUtil().userName?.trim() ?? '';
    if (owner.isEmpty) return;
    try {
      final encoded = jsonEncode(
        _byPeer.values.map((e) => e.toJson()).toList(growable: false),
      );
      unawaited(StorageUtil.setString('$_cachePrefix$owner', encoded));
    } catch (_) {}
  }

  Future<Map<String, dynamic>> _call(Map<String, dynamic> body) async {
    final hook = apiOverride;
    if (hook != null) return hook(body);
    final resp = await HttpUtil().post('/api/spark', data: body);
    if (resp.data is Map) {
      return Map<String, dynamic>.from(resp.data as Map);
    }
    return const {'code': 500};
  }

  Future<void> syncAll({bool force = false}) async {
    ensureListening();
    final owner = GlobalUtil().userName?.trim() ?? '';
    if (owner.isEmpty || (GlobalUtil().token ?? '').isEmpty) return;
    restoreCachedForCurrentUser();
    if (_syncing) return;
    final now = DateTime.now();
    if (!force &&
        _lastSyncAt != null &&
        now.difference(_lastSyncAt!) < const Duration(seconds: 12)) {
      return;
    }
    _syncing = true;
    try {
      final res = await _call({'op': 'list'});
      if (res['code'] == 100 && res['sparks'] is List) {
        if (owner != (GlobalUtil().userName?.trim() ?? '')) return;
        _owner = owner;
        _lastSyncAt = DateTime.now();
        _byPeer.clear();
        for (final raw in res['sparks'] as List) {
          if (raw is! Map) continue;
          final s = FriendSpark.fromJson(Map<String, dynamic>.from(raw));
          if (s.peer.isNotEmpty) _byPeer[s.peer] = s;
        }
        _persistCache();
        notifyListeners();
      }
    } catch (_) {
      // Old server or offline: keep cached sparks quietly.
    } finally {
      _syncing = false;
    }
  }

  Future<FriendSpark?> fetchDetail(String peer) async {
    ensureListening();
    final trimmed = peer.trim();
    final owner = GlobalUtil().userName?.trim() ?? '';
    if (trimmed.isEmpty || owner.isEmpty || trimmed == owner) return null;
    try {
      final res = await _call({'op': 'detail', 'peer': trimmed});
      if (res['code'] == 100 && res['spark'] is Map) {
        final s = FriendSpark.fromJson(
          Map<String, dynamic>.from(res['spark'] as Map),
        );
        if (s.peer.isNotEmpty) {
          _byPeer[s.peer] = s;
          _persistCache();
          notifyListeners();
          return s;
        }
      }
    } catch (_) {}
    return _byPeer[trimmed];
  }

  /// Visitor taps "添柴充能" on a friend's space.
  /// Returns `(ok, alreadyStoked, message)`.
  Future<(bool, bool, String)> stokeSpace(String peer) async {
    ensureListening();
    final trimmed = peer.trim();
    if (trimmed.isEmpty) return (false, false, '好友信息无效');
    try {
      final res = await _call({'op': 'stoke', 'peer': trimmed});
      if (res['code'] == 100 && res['spark'] is Map) {
        final s = FriendSpark.fromJson(
          Map<String, dynamic>.from(res['spark'] as Map),
        );
        if (s.peer.isNotEmpty) {
          _byPeer[s.peer] = s;
          _persistCache();
          notifyListeners();
        }
        final already = res['alreadyStoked'] == true;
        return (
          true,
          already,
          already ? '今天已经给 TA 添过柴啦，火花正旺 🔥' : '🔥 添柴充能成功！对方已收到你的火星互动',
        );
      }
      final msg = res['message']?.toString() ?? '双方互聊点亮火花后即可添柴充能';
      return (false, false, msg);
    } catch (_) {
      return (false, false, '网络开小差了，稍后再试试');
    }
  }
}

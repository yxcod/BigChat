import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app/theme/app_effects_controller.dart';
import '../../app/theme/app_theme.dart';
import '../../utils/gloabl.dart';
import '../../utils/storageUtil.dart';
import '../points/points_api.dart';
import 'shop.dart';
import 'skin.dart';

bool get _isFlutterTestEnv {
  if (kIsWeb) return false;
  try {
    return Platform.environment['FLUTTER_TEST'] == 'true';
  } catch (_) {
    return false;
  }
}

/// Fetches and caches another user's publicly worn 5-slot theme outfit
/// (`[palette, wallpaper, bubble, frame, tap]`) for chats, Space visits & profile pages.
///
/// Uses stale-while-revalidate + per-account disk persistence + parallel pre-navigation
/// prefetch so entering a friend's profile/space/chat NEVER flashes the default theme
/// even right after the friend switches to a brand-new suite!
class PeerOutfitCache {
  PeerOutfitCache._();

  static const String _diskKeyPrefix = 'star_shop_peer_outfits_v1.';
  static const Duration _ttl = Duration(seconds: 20);

  static final Map<String, ({List<int> look, DateTime fetchedAt})> _cache = {};
  static final Map<String, Future<List<int>?>> _inFlight = {};
  static String? _loadedDiskOwner;

  @visibleForTesting
  static Future<List<int>?> Function(String userName)? overrideLoader;

  static void clear({bool clearOverride = true}) {
    _cache.clear();
    _inFlight.clear();
    _loadedDiskOwner = null;
    if (clearOverride) overrideLoader = null;
  }

  static void _ensureDiskLoaded() {
    final owner = (GlobalUtil().userName ?? '').trim();
    if (owner.isEmpty || _loadedDiskOwner == owner) return;
    _loadedDiskOwner = owner;
    try {
      final raw = StorageUtil.getString('$_diskKeyPrefix$owner');
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final epoch = DateTime.fromMillisecondsSinceEpoch(0);
      decoded.forEach((k, v) {
        final key = k.toString().trim();
        if (key.isEmpty || _cache.containsKey(key)) return;
        if (v is List && v.length == 5) {
          final look = v
              .map((e) => ((e as num?)?.toInt() ?? 0).clamp(0, maxDynamicSuiteId))
              .toList(growable: false);
          _cache[key] = (look: List<int>.unmodifiable(look), fetchedAt: epoch);
        }
      });
    } catch (_) {}
  }

  static void _persistDisk() {
    final owner = (GlobalUtil().userName ?? '').trim();
    if (owner.isEmpty) return;
    try {
      // Keep up to 120 most recently refreshed peers in lightweight local storage.
      final entries = _cache.entries.toList()
        ..sort((a, b) => b.value.fetchedAt.compareTo(a.value.fetchedAt));
      final map = <String, List<int>>{};
      for (final e in entries.take(120)) {
        map[e.key] = e.value.look;
      }
      unawaited(StorageUtil.setString('$_diskKeyPrefix$owner', jsonEncode(map)));
    } catch (_) {}
  }

  /// Stores a freshly fetched 5-slot outfit (e.g., from `PeerLooks` in chat)
  /// so subsequent profile/space visits render the friend's exact suite on Frame 1.
  static void remember(String userName, List<int> look) {
    final key = userName.trim();
    if (key.isEmpty || look.length != 5) return;
    if (key == (GlobalUtil().userName ?? '').trim()) return;
    _ensureDiskLoaded();
    final sanitized = List<int>.unmodifiable(
      look.map((v) => v.clamp(0, maxDynamicSuiteId)),
    );
    final prev = _cache[key]?.look;
    _cache[key] = (look: sanitized, fetchedAt: DateTime.now());
    if (prev == null || !listEquals(prev, sanitized)) {
      _persistDisk();
    }
  }

  /// Returns all currently known peer outfits (memory + disk cache).
  static Map<String, List<int>> snapshotAll() {
    _ensureDiskLoaded();
    return {
      for (final e in _cache.entries) e.key: e.value.look,
    };
  }

  /// Parses a single row returned by `op: 'peerStyles'` into a 5-slot look.
  static List<int> parseRow(Map<String, dynamic> row) {
    if (row['styles'] is List && (row['styles'] as List).length == 5) {
      return List<int>.unmodifiable(
        (row['styles'] as List).map(
          (e) => ((e as num?)?.toInt() ?? 0).clamp(0, maxDynamicSuiteId),
        ),
      );
    }
    final bubble = (row['bubble'] as num?)?.toInt() ?? 0;
    final frame = (row['frame'] as num?)?.toInt() ?? 0;
    final fallback = frame > 0 ? frame : bubble;
    final palette = (row['palette'] as num?)?.toInt() ?? fallback;
    final wallpaper = (row['wallpaper'] as num?)?.toInt() ?? fallback;
    final tap = (row['tap'] as num?)?.toInt() ?? fallback;
    return List<int>.unmodifiable(
      [palette, wallpaper, bubble, frame, tap].map(
        (v) => v.clamp(0, maxDynamicSuiteId),
      ),
    );
  }

  /// Synchronous stale-while-revalidate lookup: returns the last known outfit
  /// immediately (even if TTL expired) so UI NEVER flashes the default theme
  /// while a background refresh checks whether the friend changed suites.
  static List<int>? peek(String userName) {
    final key = userName.trim();
    if (key.isEmpty) return null;
    if (key == (GlobalUtil().userName ?? '').trim()) {
      return Wardrobe.applied.value;
    }
    _ensureDiskLoaded();
    return _cache[key]?.look;
  }

  static bool _isFresh(String key) {
    final hit = _cache[key];
    if (hit == null) return false;
    return DateTime.now().difference(hit.fetchedAt) <= _ttl;
  }

  static Future<List<int>?> fetch(
    String userName, {
    bool forceRefresh = false,
  }) {
    final key = userName.trim();
    if (key.isEmpty) return Future<List<int>?>.value();
    if (key == (GlobalUtil().userName ?? '').trim()) {
      return Future<List<int>?>.value(Wardrobe.applied.value);
    }
    _ensureDiskLoaded();
    if (!forceRefresh && _isFresh(key)) {
      return Future<List<int>?>.value(_cache[key]!.look);
    }
    final existing = _inFlight[key];
    if (existing != null) return existing;

    final fut = _fetchImpl(key).whenComplete(() {
      _inFlight.remove(key);
    });
    _inFlight[key] = fut;
    return fut;
  }

  static Future<List<int>?> _fetchImpl(String key) async {
    final hook = overrideLoader;
    if (hook != null) {
      final res = await hook(key);
      if (res != null && res.length == 5) {
        remember(key, res);
      }
      return res;
    }
    if ((GlobalUtil().token ?? '').isEmpty) return _cache[key]?.look;
    try {
      final data = await requestPoints({'op': 'peerStyles', 'target': key});
      final rows = data['rows'];
      if (rows is! List || rows.isEmpty) {
        remember(key, emptyLook);
        return emptyLook;
      }
      final row = Map<String, dynamic>.from(rows.first as Map);
      final parsed = parseRow(row);
      remember(key, parsed);
      return parsed;
    } catch (_) {
      return _cache[key]?.look;
    }
  }

  /// Resolves the primary Star Shop suite ID from a 5-slot outfit array.
  static int primarySuiteOf(List<int>? look) {
    if (look == null || look.isEmpty) return 0;
    for (final idx in const [0, 1, 3, 2, 4]) {
      if (idx < look.length && look[idx] > 0) return look[idx];
    }
    return 0;
  }

  /// Batch-fetches active friends' equipped outfits in a single `scope: 'friends'`
  /// round-trip when supported by the server, gracefully falling back to bounded
  /// per-friend `peerStyles` lookups on older servers.
  static Future<Map<String, List<int>>> fetchFriends(
    Iterable<String> friendUserNames, {
    bool forceRefresh = false,
  }) async {
    _ensureDiskLoaded();
    final me = (GlobalUtil().userName ?? '').trim();
    final targets = <String>{
      for (final raw in friendUserNames)
        if (raw.trim().isNotEmpty && raw.trim() != me) raw.trim(),
    }.toList();
    if (targets.isEmpty) return const {};

    final hook = overrideLoader;
    if (hook == null && (GlobalUtil().token ?? '').isNotEmpty) {
      try {
        final data = await requestPoints({
          'op': 'peerStyles',
          'scope': 'friends',
        });
        final rows = data['rows'];
        if (rows is List) {
          final returned = <String, List<int>>{};
          for (final raw in rows) {
            if (raw is! Map) continue;
            final row = Map<String, dynamic>.from(raw);
            final account = (row['account'] ?? '').toString().trim();
            if (account.isEmpty) continue;
            final parsed = parseRow(row);
            remember(account, parsed);
            returned[account] = parsed;
          }
          for (final u in targets) {
            if (!returned.containsKey(u)) {
              remember(u, emptyLook);
              returned[u] = emptyLook;
            }
          }
          return returned;
        }
      } catch (_) {
        // Older server without scope=friends: fall through to bounded individual fetches.
      }
    }

    final result = <String, List<int>>{};
    final pending = <String>[];
    for (final u in targets) {
      final cached = peek(u);
      if (cached != null) result[u] = cached;
      if (forceRefresh || !_isFresh(u)) {
        pending.add(u);
      }
    }
    const maxBatch = 40;
    const concurrency = 4;
    final slice = pending.take(maxBatch).toList();
    for (int i = 0; i < slice.length; i += concurrency) {
      final chunk = slice.sublist(i, math.min(i + concurrency, slice.length));
      final looks = await Future.wait([
        for (final u in chunk)
          fetch(u, forceRefresh: forceRefresh).catchError((_) => peek(u)),
      ]);
      for (int j = 0; j < chunk.length; j++) {
        final look = looks[j];
        if (look != null && look.length == 5) {
          result[chunk[j]] = look;
        }
      }
    }
    return result;
  }

  /// Best-effort bounded pre-navigation fetch so opening a friend's profile or
  /// Space right after they switched suites renders their NEW suite on Frame 1.
  static Future<List<int>?> prefetch(
    String userName, {
    Duration timeout = const Duration(milliseconds: 380),
  }) async {
    try {
      return await fetch(userName, forceRefresh: true).timeout(timeout);
    } catch (_) {
      return peek(userName);
    }
  }
}

/// Controller allowing a Space cover button or user gesture to replay the grand
/// entrance showcase on demand.
class SpaceThemeFxController extends ChangeNotifier {
  int _replayTicket = 0;
  int get replayTicket => _replayTicket;

  void replayEntrance() {
    _replayTicket++;
    notifyListeners();
  }
}

/// Wraps a Space page (`我的空间` or `TA的空间`) so that:
/// 1. When visiting another user, the entire Space seamlessly renders using
///    **their** equipped theme suite (colors, wallpaper, cover, avatar frame,
///    tap sparkles, and living Space FX).
/// 2. Plays a brief (~2.1s) suite-specific **Cinematic Entry Showcase** upon
///    entering a themed Space (warp starship, luminous whale, meteor shower,
///    sakura whirlwind, forest firefly spiral, crystal butterfly flurry).
/// 3. Renders a continuous **Interactive Living Scene** (cruising starships,
///    swimming whale/fish, drifting ribbons, fluttering butterflies, fireflies)
///    and spawns interactive suite mini-events right where the user taps!
class PeerSpaceThemeHost extends StatefulWidget {
  const PeerSpaceThemeHost({
    super.key,
    required this.targetUserName,
    required this.isOwner,
    required this.builder,
    this.controller,
    this.ownerDisplayName = '',
    this.animateInTests = false,
  });

  final String targetUserName;
  final bool isOwner;
  final String ownerDisplayName;
  final SpaceThemeFxController? controller;
  final bool animateInTests;
  final Widget Function(
    BuildContext context,
    List<int> effectiveLook,
    VoidCallback replayEntrance,
  )
  builder;

  @override
  State<PeerSpaceThemeHost> createState() => _PeerSpaceThemeHostState();
}

class _PeerSpaceThemeHostState extends State<PeerSpaceThemeHost> {
  late final SpaceThemeFxController _internalController =
      widget.controller ?? SpaceThemeFxController();
  List<int>? _peerLook;

  @override
  void initState() {
    super.initState();
    if (!widget.isOwner) {
      _peerLook = PeerOutfitCache.peek(widget.targetUserName);
      unawaited(_loadPeerLook());
    }
  }

  @override
  void didUpdateWidget(covariant PeerSpaceThemeHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.targetUserName != widget.targetUserName ||
        oldWidget.isOwner != widget.isOwner) {
      if (widget.isOwner) {
        _peerLook = null;
      } else {
        _peerLook = PeerOutfitCache.peek(widget.targetUserName);
        unawaited(_loadPeerLook());
      }
    }
  }

  Animation<double>? _routeAnim;
  List<int>? _pendingPeerLook;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final anim = ModalRoute.of(context)?.animation;
    if (!identical(_routeAnim, anim)) {
      _routeAnim?.removeStatusListener(_onRouteAnimStatus);
      _routeAnim = anim;
      _routeAnim?.addStatusListener(_onRouteAnimStatus);
    }
  }

  void _onRouteAnimStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed &&
        _pendingPeerLook != null &&
        mounted) {
      final look = _pendingPeerLook!;
      _pendingPeerLook = null;
      if (!listEquals(_peerLook, look)) {
        setState(() => _peerLook = look);
      }
    }
  }

  @override
  void dispose() {
    _routeAnim?.removeStatusListener(_onRouteAnimStatus);
    if (widget.controller == null) {
      _internalController.dispose();
    }
    super.dispose();
  }

  Future<void> _loadPeerLook() async {
    final look = await PeerOutfitCache.fetch(
      widget.targetUserName,
      forceRefresh: true,
    );
    if (!mounted || look == null) return;
    if (listEquals(_peerLook, look)) return;
    // If we ALREADY rendered a cached non-null look, defer any theme update
    // until the iOS push animation settles so the slide never drops frames.
    // If we had no cached look yet, apply immediately to avoid sitting in default!
    if (_peerLook != null &&
        _routeAnim != null &&
        _routeAnim!.status == AnimationStatus.forward &&
        !_isFlutterTestEnv) {
      _pendingPeerLook = look;
      return;
    }
    setState(() => _peerLook = look);
  }

  @override
  Widget build(BuildContext context) {
    final inherited = ShopSkin.of(context);
    final effectiveLook = widget.isOwner
        ? inherited.look
        : (_peerLook ?? emptyLook);
    final suite = effectiveLook.isEmpty
        ? 0
        : (effectiveLook[0] > 0
              ? effectiveLook[0]
              : effectiveLook[1] > 0
              ? effectiveLook[1]
              : effectiveLook[3]);

    final hostDark = Theme.of(context).brightness == Brightness.dark;
    final dark = suite > 0 && isDarkLockedSuite(suite) ? true : hostDark;
    final base = dark ? AppTheme.dark : AppTheme.light;
    final themed = widget.isOwner
        ? Theme.of(context)
        : ShopSkin(effectiveLook).apply(base);

    final tapStyle = effectiveLook.length > 4 && effectiveLook[4] > 0
        ? effectiveLook[4]
        : suite;

    // Keep the wrapper tree shape 100% invariant between suite == 0 and
    // suite > 0 so async peer theme resolution NEVER unmounts/recreates the
    // child Scaffold or ScrollView mid-transition!
    return Theme(
      data: themed,
      child: Builder(
        builder: (themedCtx) {
          final content = widget.builder(
            themedCtx,
            effectiveLook,
            _internalController.replayEntrance,
          );
          return TapSparkles(
            preview: tapStyle,
            child: SpaceThemeStage(
              suite: suite,
              controller: _internalController,
              animateInTests: widget.animateInTests,
              child: content,
            ),
          );
        },
      ),
    );
  }
}

/// Interactive Space stage rendering:
/// - A brief (~2.1s) cinematic entrance showcase + translucent arrival badge
/// - Continuous suite-specific living hero objects (cruising starship, swimming
///   whale, shooting stars, sakura ribbons, fireflies, crystal butterflies)
/// - Touch-interactive mini-events launched right from where the visitor taps!
class SpaceThemeStage extends StatefulWidget {
  const SpaceThemeStage({
    super.key,
    required this.suite,
    required this.child,
    this.controller,
    this.animateInTests = false,
  });

  final int suite;
  final Widget child;
  final SpaceThemeFxController? controller;
  final bool animateInTests;

  @override
  State<SpaceThemeStage> createState() => _SpaceThemeStageState();
}

class _InteractivePulse {
  _InteractivePulse({required this.origin, required this.createdAt});
  final Offset origin;
  final DateTime createdAt;
}

class _SpaceThemeStageState extends State<SpaceThemeStage>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _entryController;
  late final AnimationController _livingController;
  final List<_InteractivePulse> _pulses = [];
  Offset? _tapDownPos;
  bool _resumed = true;
  int _lastSuitePlayed = -1;
  Animation<double>? _routeAnim;
  bool _routeTransitionSettled = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppEffectsController.instance.addListener(_syncAnimations);
    widget.controller?.addListener(_onReplay);
    _entryController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );
    _livingController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 14000),
    );
  }

  void _onRouteStatus(AnimationStatus status) {
    final settled = status != AnimationStatus.forward;
    if (settled == _routeTransitionSettled) return;
    _routeTransitionSettled = settled;
    if (mounted && settled) {
      _syncAnimations();
      _maybeTriggerEntry();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final anim = ModalRoute.of(context)?.animation;
    if (!identical(_routeAnim, anim)) {
      _routeAnim?.removeStatusListener(_onRouteStatus);
      _routeAnim = anim;
      _routeAnim?.addStatusListener(_onRouteStatus);
    }
    _routeTransitionSettled =
        _isFlutterTestEnv ||
        _routeAnim == null ||
        _routeAnim!.status != AnimationStatus.forward;
    _syncAnimations();
    _maybeTriggerEntry();
  }

  @override
  void didUpdateWidget(covariant SpaceThemeStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_onReplay);
      widget.controller?.addListener(_onReplay);
    }
    if (oldWidget.suite != widget.suite) {
      _syncAnimations();
      _maybeTriggerEntry();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final next = state == AppLifecycleState.resumed;
    if (next != _resumed) {
      _resumed = next;
      _syncAnimations();
    }
  }

  bool get _canAnimate {
    if (widget.suite <= 0) return false;
    if (!_routeTransitionSettled) return false;
    if (!_resumed || !AppEffectsController.instance.enabled) return false;
    if (MediaQuery.disableAnimationsOf(context)) return false;
    if (!TickerMode.valuesOf(context).enabled) return false;
    if (_isFlutterTestEnv && !widget.animateInTests) return false;
    return true;
  }

  void _syncAnimations() {
    if (!mounted) return;
    if (_canAnimate) {
      if (!_livingController.isAnimating) _livingController.repeat();
    } else {
      if (_livingController.isAnimating) _livingController.stop();
      if (_entryController.isAnimating) _entryController.stop();
    }
  }

  void _maybeTriggerEntry() {
    if (widget.suite <= 0 || !_canAnimate || widget.suite == _lastSuitePlayed) {
      return;
    }
    _lastSuitePlayed = widget.suite;
    _entryController.forward(from: 0);
  }

  void _onReplay() {
    if (!mounted || !_canAnimate) return;
    _entryController.forward(from: 0);
  }

  void _spawnPulse(Offset position) {
    if (!_canAnimate) return;
    final now = DateTime.now();
    _pulses.removeWhere((p) => now.difference(p.createdAt).inMilliseconds > 1500);
    if (_pulses.length >= 6) _pulses.removeAt(0);
    _pulses.add(_InteractivePulse(origin: position, createdAt: now));
  }

  @override
  void dispose() {
    _routeAnim?.removeStatusListener(_onRouteStatus);
    widget.controller?.removeListener(_onReplay);
    AppEffectsController.instance.removeListener(_syncAnimations);
    WidgetsBinding.instance.removeObserver(this);
    _entryController.dispose();
    _livingController.dispose();
    super.dispose();
  }

  static String _entryTitleFor(int suite) {
    final name = ShopCatalog.nameOf(suite);
    final motif = ShopSkin.suiteSpec(suite).ambientMotif;
    return switch (motif) {
      ShopAmbientMotif.quantumOrbit => '已跃迁至「$name」轨道空间',
      ShopAmbientMotif.silverAurora => '抵达「$name」白银星港',
      ShopAmbientMotif.oceanBubbles => '潜入「$name」珊瑚海域',
      ShopAmbientMotif.cosmicStars => '踏入「$name」银河观星台',
      ShopAmbientMotif.sakuraPetals => '步入「$name」樱花云庭',
      ShopAmbientMotif.summerForest => '漫步「$name」静谧林涧',
      ShopAmbientMotif.youthfulPrism => '走进「$name」少女星梦花园',
      ShopAmbientMotif.none => '欢迎来到「$name」空间',
    };
  }

  @override
  Widget build(BuildContext context) {
    final enabled =
        widget.suite > 0 &&
        AppEffectsController.instance.enabled &&
        !MediaQuery.disableAnimationsOf(context);
    final spec = ShopSkin.suiteSpec(widget.suite);

    // Keep Listener + Stack shape invariant so toggling suite or effects never
    // remounts widget.child.
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: enabled ? (e) => _tapDownPos = e.localPosition : null,
      onPointerCancel: enabled ? (_) => _tapDownPos = null : null,
      onPointerMove: enabled
          ? (e) {
              if (_tapDownPos != null &&
                  (e.localPosition - _tapDownPos!).distance > 12) {
                _tapDownPos = null;
              }
            }
          : null,
      onPointerUp: enabled
          ? (e) {
              if (_tapDownPos != null) {
                _spawnPulse(e.localPosition);
                _tapDownPos = null;
              }
            }
          : null,
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          if (enabled) ...[
            // Continuous interactive living scene layer (starships, whale, butterflies, etc.)
            Positioned.fill(
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: AnimatedBuilder(
                    animation: _livingController,
                    builder: (_, _) => CustomPaint(
                      painter: _SpaceLivingScenePainter(
                        spec: spec,
                        progress: _livingController.value,
                        pulses: _pulses,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // Brief cinematic entry showcase overlay + arrival pill
            Positioned.fill(
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: AnimatedBuilder(
                    animation: _entryController,
                    builder: (_, _) {
                      final v = _entryController.value;
                      if (v <= 0 || v >= 1) return const SizedBox.shrink();
                      final pillOpacity = v < 0.16
                          ? (v / 0.16)
                          : v > 0.78
                          ? ((1 - v) / 0.22)
                          : 1.0;
                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          CustomPaint(
                            painter: _SpaceEntryShowcasePainter(
                              spec: spec,
                              t: v,
                            ),
                          ),
                          Positioned(
                            top: MediaQuery.paddingOf(context).top + 54,
                            left: 24,
                            right: 24,
                            child: Opacity(
                              opacity: pillOpacity.clamp(0.0, 1.0),
                              child: Transform.translate(
                                offset: Offset(
                                  0,
                                  (1 - Curves.easeOutCubic.transform(
                                        (v / 0.25).clamp(0.0, 1.0),
                                      )) *
                                      -14,
                                ),
                                child: Center(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      color: spec.deep.withValues(alpha: 0.78),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: spec.highlight.withValues(
                                          alpha: 0.72,
                                        ),
                                        width: 1.1,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: spec.accentLight.withValues(
                                            alpha: 0.40,
                                          ),
                                          blurRadius: 16,
                                          offset: const Offset(0, 4),
                                        ),
                                      ],
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Charm(widget.suite, size: 15),
                                        const SizedBox(width: 7),
                                        Flexible(
                                          child: Text(
                                            _entryTitleFor(widget.suite),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: 0.3,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Small sleek glass pill placed on the Space cover allowing visitors to replay
/// the Space Entry Showcase anytime.
class SpaceReplayFxPill extends StatelessWidget {
  const SpaceReplayFxPill({
    super.key,
    required this.suite,
    required this.onTap,
  });

  final int suite;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    if (suite <= 0 || !AppEffectsController.instance.enabled) {
      return const SizedBox.shrink();
    }
    final spec = ShopSkin.suiteSpec(suite);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5.5),
          decoration: BoxDecoration(
            color: spec.deep.withValues(alpha: 0.62),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: spec.highlight.withValues(alpha: 0.58),
              width: 0.9,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.auto_awesome_rounded,
                size: 13.5,
                color: spec.highlight,
              ),
              const SizedBox(width: 4),
              const Text(
                '空间特效',
                style: TextStyle(
                  color: Colors.white,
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
}

/// Paints the brief (~2.2s) grand entrance animation tailored to each suite.
class _SpaceEntryShowcasePainter extends CustomPainter {
  const _SpaceEntryShowcasePainter({required this.spec, required this.t});

  final ShopSuiteSpec spec;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || t <= 0 || t >= 1) return;
    final fade = t < 0.14
        ? (t / 0.14)
        : t > 0.76
        ? ((1 - t) / 0.24)
        : 1.0;

    switch (spec.ambientMotif) {
      case ShopAmbientMotif.quantumOrbit:
        _paintWarpEntry(canvas, size, t, fade, isSilver: false);
      case ShopAmbientMotif.silverAurora:
        _paintWarpEntry(canvas, size, t, fade, isSilver: true);
      case ShopAmbientMotif.oceanBubbles:
        _paintWhaleEntry(canvas, size, t, fade);
      case ShopAmbientMotif.cosmicStars:
        _paintMeteorEntry(canvas, size, t, fade);
      case ShopAmbientMotif.sakuraPetals:
        _paintSakuraEntry(canvas, size, t, fade);
      case ShopAmbientMotif.summerForest:
        _paintForestEntry(canvas, size, t, fade);
      case ShopAmbientMotif.youthfulPrism:
        _paintButterflyEntry(canvas, size, t, fade);
      case ShopAmbientMotif.none:
        return;
    }
  }

  void _paintWarpEntry(
    Canvas canvas,
    Size size,
    double t,
    double fade, {
    required bool isSilver,
  }) {
    final center = Offset(size.width * 0.5, size.height * 0.34);
    final primary = isSilver ? const Color(0xFF38BDF8) : const Color(0xFF38E8FF);
    final accent = isSilver ? const Color(0xFFFDE68A) : const Color(0xFFA5F3FC);

    // 1. Hyperspace radial warp streaks.
    final warpFade = (1 - t).clamp(0.0, 1.0) * fade;
    for (int i = 0; i < 28; i++) {
      final angle = (math.pi * 2 * i / 28) + 0.11;
      final r1 = 24 + t * size.longestSide * (0.28 + (i % 3) * 0.12);
      final r2 = r1 + 36 + (1 - t) * 78;
      final p1 = center + Offset(math.cos(angle) * r1, math.sin(angle) * r1);
      final p2 = center + Offset(math.cos(angle) * r2, math.sin(angle) * r2);
      canvas.drawLine(
        p1,
        p2,
        Paint()
          ..color = (i.isEven ? primary : accent).withValues(alpha: 0.42 * warpFade)
          ..strokeWidth = i % 3 == 0 ? 2.0 : 1.1
          ..strokeCap = StrokeCap.round,
      );
    }

    // 2. Expanding orbital lock-on ring.
    final ringR = 26 + Curves.easeOutCubic.transform(t) * size.width * 0.56;
    canvas.drawCircle(
      center,
      ringR,
      Paint()
        ..color = primary.withValues(alpha: 0.34 * fade)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );

    // 3. Hero Starship swooping dramatically across the screen with ion wake!
    final fly = Curves.easeInOutCubic.transform(t);
    final shipPos = Offset(
      -60 + (size.width + 130) * fly,
      size.height * 0.38 - math.sin(fly * math.pi) * 74,
    );
    final heading = -0.22 + math.cos(fly * math.pi) * -0.18;
    _drawStarship(
      canvas,
      shipPos,
      heading,
      scale: 1.35,
      hullColor: isSilver ? const Color(0xFFF1F5F9) : const Color(0xFF0E2A47),
      trimColor: primary,
      flameColor: accent,
      alpha: fade,
      trailLength: 118,
      solarSail: isSilver,
    );
  }

  void _paintWhaleEntry(Canvas canvas, Size size, double t, double fade) {
    final glide = Curves.easeInOutSine.transform(t);
    final whalePos = Offset(
      -90 + (size.width + 190) * glide,
      size.height * 0.32 + math.sin(glide * math.pi * 2) * 26,
    );
    final heading = math.cos(glide * math.pi * 2) * 0.14;
    _drawCelestialWhale(
      canvas,
      whalePos,
      heading,
      scale: 1.3,
      phase: t * 8,
      alpha: 0.85 * fade,
    );
    // Trailing pearl bubbles behind the whale.
    for (int i = 0; i < 16; i++) {
      final trail = (glide - i * 0.032).clamp(0.0, 1.0);
      if (trail <= 0) continue;
      final bx = -90 + (size.width + 190) * trail - 18;
      final by =
          size.height * 0.32 +
          math.sin(trail * math.pi * 2) * 26 -
          i * 3.5 +
          math.cos(i * 1.7) * 14;
      final r = 2.6 + (i % 4) * 1.6;
      canvas.drawCircle(
        Offset(bx, by),
        r,
        Paint()
          ..color = const Color(0xFF79EEE6).withValues(alpha: 0.55 * fade)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
      canvas.drawCircle(
        Offset(bx - r * 0.3, by - r * 0.3),
        r * 0.25,
        Paint()..color = Colors.white.withValues(alpha: 0.8 * fade),
      );
    }
  }

  void _paintMeteorEntry(Canvas canvas, Size size, double t, double fade) {
    // Rotating cosmic ring halo.
    final center = Offset(size.width * 0.5, size.height * 0.30);
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-0.34 + t * 0.4);
    final rScale = 0.6 + Curves.easeOutCubic.transform(t) * 0.6;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset.zero,
        width: size.width * 0.85 * rScale,
        height: 68 * rScale,
      ),
      Paint()
        ..color = const Color(0xFFD9C2FF).withValues(alpha: 0.42 * fade)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
    canvas.restore();

    // 7 bright shooting stars streaking diagonally across the sky.
    for (int i = 0; i < 7; i++) {
      final local = ((t * 1.45) - i * 0.09).clamp(0.0, 1.0);
      if (local <= 0 || local >= 1) continue;
      final start = Offset(
        size.width * (0.28 + i * 0.14),
        size.height * (0.04 + (i % 3) * 0.08),
      );
      final delta = Offset(-size.width * 0.55, size.height * 0.34);
      final head = start + delta * local;
      final tail = head - delta * 0.18;
      final op = math.sin(local * math.pi) * fade;
      canvas.drawLine(
        head,
        tail,
        Paint()
          ..shader = LinearGradient(
            colors: [
              const Color(0xFFFDE68A).withValues(alpha: 0.95 * op),
              const Color(0xFFC084FC).withValues(alpha: 0.45 * op),
              Colors.transparent,
            ],
          ).createShader(Rect.fromPoints(head, tail))
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round,
      );
      _drawSparkStar(
        canvas,
        head,
        5.5,
        Paint()..color = Colors.white.withValues(alpha: op),
      );
    }
  }

  void _paintSakuraEntry(Canvas canvas, Size size, double t, double fade) {
    for (int i = 0; i < 24; i++) {
      final frac = ((t * 1.25) - (i % 6) * 0.05).clamp(0.0, 1.0);
      final x = -20 + (size.width + 60) * frac + math.sin(frac * 6 + i) * 24;
      final y =
          size.height * (0.08 + (i * 0.036) % 0.65) +
          math.cos(frac * 5 + i) * 26;
      final op = math.sin(frac * math.pi).clamp(0.0, 1.0) * 0.85 * fade;
      if (op <= 0.01) continue;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(frac * 5 + i);
      _drawPetalShape(
        canvas,
        6.5 + (i % 3) * 2.0,
        (i.isEven ? const Color(0xFFFFB6D1) : const Color(0xFFF472B6))
            .withValues(alpha: op),
      );
      canvas.restore();
    }
  }

  void _paintForestEntry(Canvas canvas, Size size, double t, double fade) {
    final center = Offset(size.width * 0.5, size.height * 0.34);
    for (int i = 0; i < 22; i++) {
      final ang = i * 0.55 + t * 3.2;
      final rad = 18 + Curves.easeOutCubic.transform(t) * (60 + (i % 5) * 42);
      final p = center + Offset(math.cos(ang) * rad, math.sin(ang) * rad * 0.68);
      if (i % 3 == 0) {
        canvas.save();
        canvas.translate(p.dx, p.dy);
        canvas.rotate(ang);
        _drawLeafShape(
          canvas,
          7.0,
          const Color(0xFF4ADE80).withValues(alpha: 0.82 * fade),
        );
        canvas.restore();
      } else {
        canvas.drawCircle(
          p,
          7.5,
          Paint()
            ..color = const Color(0xFFBEF264).withValues(alpha: 0.28 * fade)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
        );
        canvas.drawCircle(
          p,
          2.4,
          Paint()..color = const Color(0xFFFEF9C3).withValues(alpha: 0.92 * fade),
        );
      }
    }
  }

  void _paintButterflyEntry(Canvas canvas, Size size, double t, double fade) {
    // 1. Flowing sky-blue & lilac starlight silk ribbon sweeping gracefully.
    final ribbon = Path();
    for (int i = 0; i <= 20; i++) {
      final frac = i / 20.0;
      if (frac > (t * 1.35).clamp(0.0, 1.0)) break;
      final x = size.width * frac;
      final y =
          size.height * (0.42 - frac * 0.16) +
          math.sin(frac * 5.2 + t * 4.0) * 24;
      if (i == 0) {
        ribbon.moveTo(x, y);
      } else {
        ribbon.lineTo(x, y);
      }
    }
    canvas.drawPath(
      ribbon,
      Paint()
        ..shader = LinearGradient(
          colors: [
            const Color(0xFF7DD3FC).withValues(alpha: 0.55 * fade),
            const Color(0xFFC084FC).withValues(alpha: 0.62 * fade),
            const Color(0xFFF9A8D4).withValues(alpha: 0.58 * fade),
          ],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height * 0.55))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round,
    );

    // 2. Iridescent rainbow soap bubbles & glowing maiden hearts rising.
    for (int i = 0; i < 10; i++) {
      final local = ((t * 1.3) - i * 0.045).clamp(0.0, 1.0);
      if (local <= 0) continue;
      final x =
          size.width * (0.08 + i * 0.092) + math.cos(local * 5 + i) * 18;
      final y = size.height * (0.68 - local * 0.52);
      final op = math.sin(local * math.pi).clamp(0.0, 1.0) * 0.85 * fade;
      if (op <= 0.01) continue;
      if (i.isEven) {
        final r = 4.2 + (i % 3) * 2.2;
        canvas.drawCircle(
          Offset(x, y),
          r,
          Paint()
            ..color = const Color(0xFF7DD3FC).withValues(alpha: 0.25 * op),
        );
        canvas.drawCircle(
          Offset(x, y),
          r,
          Paint()
            ..color = const Color(0xFFFDE68A).withValues(alpha: 0.80 * op)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.1,
        );
      } else {
        canvas.save();
        canvas.translate(x, y);
        canvas.rotate(math.sin(local * 4 + i) * 0.25);
        _drawSpaceHeart(
          canvas,
          5.6,
          (i % 3 == 1 ? const Color(0xFFF472B6) : const Color(0xFFC084FC))
              .withValues(alpha: op),
        );
        canvas.restore();
      }
    }

    // 3. Fluttering crystal butterflies in sky-blue, lilac & rose.
    for (int i = 0; i < 9; i++) {
      final local = ((t * 1.25) - i * 0.05).clamp(0.0, 1.0);
      if (local <= 0) continue;
      final x =
          size.width * (0.06 + i * 0.105) + math.sin(local * 7 + i * 1.3) * 26;
      final y = size.height * (0.64 - local * 0.54) + math.cos(local * 5 + i) * 14;
      final op = math.sin(local * math.pi).clamp(0.0, 1.0) * 0.92 * fade;
      if (op <= 0.01) continue;
      final flap = 0.48 + 0.52 * math.cos(t * 24 + i * 1.7).abs();
      final wing = i % 3 == 0
          ? const Color(0xFF7DD3FC)
          : i % 3 == 1
          ? const Color(0xFFC084FC)
          : const Color(0xFFF472B6);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(math.sin(local * 5 + i) * 0.28);
      canvas.scale(flap, 1.0);
      _drawCrystalButterfly(
        canvas,
        9.2 + (i % 3) * 2.2,
        wing.withValues(alpha: op),
        const Color(0xFFFFFBEB).withValues(alpha: op),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_SpaceEntryShowcasePainter old) =>
      old.t != t || old.spec.id != spec.id;
}

/// Paints continuous suite-specific living hero elements (e.g., cruising
/// starships in Space themes, swimming whale in Ocean, fluttering crystal
/// butterflies in Youthful Prism) plus tap-triggered interactive bursts!
class _SpaceLivingScenePainter extends CustomPainter {
  const _SpaceLivingScenePainter({
    required this.spec,
    required this.progress,
    required this.pulses,
  });

  final ShopSuiteSpec spec;
  final double progress;
  final List<_InteractivePulse> pulses;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final t = progress * 2 * math.pi;

    switch (spec.ambientMotif) {
      case ShopAmbientMotif.quantumOrbit:
        _paintCruisingFleet(canvas, size, progress, t, isSilver: false);
      case ShopAmbientMotif.silverAurora:
        _paintCruisingFleet(canvas, size, progress, t, isSilver: true);
      case ShopAmbientMotif.oceanBubbles:
        _paintLivingOcean(canvas, size, progress, t);
      case ShopAmbientMotif.cosmicStars:
        _paintLivingCosmos(canvas, size, progress, t);
      case ShopAmbientMotif.sakuraPetals:
        _paintLivingSakura(canvas, size, progress, t);
      case ShopAmbientMotif.summerForest:
        _paintLivingForest(canvas, size, progress, t);
      case ShopAmbientMotif.youthfulPrism:
        _paintLivingButterflies(canvas, size, progress, t);
      case ShopAmbientMotif.none:
        break;
    }

    // Interactive visitor tap pulses!
    final now = DateTime.now();
    for (final pulse in pulses) {
      final elapsed = now.difference(pulse.createdAt).inMilliseconds / 1300.0;
      if (elapsed < 0 || elapsed >= 1.0) continue;
      _paintTapInteraction(canvas, pulse.origin, elapsed);
    }
  }

  void _paintCruisingFleet(
    Canvas canvas,
    Size size,
    double p,
    double t, {
    required bool isSilver,
  }) {
    final primary = isSilver ? const Color(0xFF38BDF8) : const Color(0xFF38E8FF);
    final accent = isSilver ? const Color(0xFFFDE68A) : const Color(0xFFA5F3FC);
    final hull = isSilver ? const Color(0xFFF1F5F9) : const Color(0xFF0E2A47);

    // Primary cruiser gliding smoothly across the upper Space viewport.
    final x1 = -55 + (size.width + 120) * p;
    final y1 = size.height * 0.19 + math.sin(t * 2) * 18;
    final angle1 = math.cos(t * 2) * 0.14;
    _drawStarship(
      canvas,
      Offset(x1, y1),
      angle1,
      scale: 0.92,
      hullColor: hull,
      trimColor: primary,
      flameColor: accent,
      alpha: 0.88,
      trailLength: 74,
      solarSail: isSilver,
    );

    // Escort shuttle flying in reverse along a higher orbital arc.
    final p2 = (p + 0.48) % 1.0;
    final x2 = size.width + 45 - (size.width + 95) * p2;
    final y2 = size.height * 0.11 + math.cos(t * 1.5) * 12;
    _drawStarship(
      canvas,
      Offset(x2, y2),
      math.pi + math.sin(t * 1.5) * 0.10,
      scale: 0.56,
      hullColor: hull,
      trimColor: primary,
      flameColor: accent,
      alpha: 0.72,
      trailLength: 42,
      solarSail: isSilver,
    );
  }

  void _paintLivingOcean(Canvas canvas, Size size, double p, double t) {
    final x = -80 + (size.width + 170) * p;
    final y = size.height * 0.21 + math.sin(t * 2) * 14;
    _drawCelestialWhale(
      canvas,
      Offset(x, y),
      math.cos(t * 2) * 0.10,
      scale: 0.82,
      phase: t * 3,
      alpha: 0.55,
    );
    // Tiny shimmering fish escort.
    for (int i = 0; i < 4; i++) {
      final fp = (p + 0.16 + i * 0.05) % 1.0;
      final fx = size.width + 30 - (size.width + 60) * fp;
      final fy = size.height * (0.14 + i * 0.025) + math.sin(t * 3 + i) * 6;
      canvas.drawOval(
        Rect.fromCenter(center: Offset(fx, fy), width: 8, height: 3.6),
        Paint()..color = const Color(0xFF79EEE6).withValues(alpha: 0.52),
      );
    }
  }

  void _paintLivingCosmos(Canvas canvas, Size size, double p, double t) {
    // Periodic diagonal shooting stars across the Space header.
    for (int i = 0; i < 2; i++) {
      final cycle = (p * 2 + i * 0.52) % 1.0;
      if (cycle > 0.36) continue;
      final f = cycle / 0.36;
      final start = Offset(size.width * (0.72 + i * 0.18), size.height * (0.06 + i * 0.09));
      final delta = Offset(-size.width * 0.45, size.height * 0.18);
      final head = start + delta * f;
      final tail = head - delta * 0.22;
      final op = math.sin(f * math.pi);
      canvas.drawLine(
        head,
        tail,
        Paint()
          ..shader = LinearGradient(
            colors: [
              const Color(0xFFFDE68A).withValues(alpha: 0.90 * op),
              const Color(0xFFC084FC).withValues(alpha: 0.35 * op),
              Colors.transparent,
            ],
          ).createShader(Rect.fromPoints(head, tail))
          ..strokeWidth = 1.9
          ..strokeCap = StrokeCap.round,
      );
      _drawSparkStar(
        canvas,
        head,
        4.2,
        Paint()..color = Colors.white.withValues(alpha: op),
      );
    }
  }

  void _paintLivingSakura(Canvas canvas, Size size, double p, double t) {
    // Soft translucent silk ribbon floating along the upper Space edge.
    final ribbon = Path();
    for (int i = 0; i <= 16; i++) {
      final frac = i / 16.0;
      final x = size.width * frac;
      final y = size.height * 0.16 + math.sin(frac * 4 + t * 2) * 14;
      if (i == 0) {
        ribbon.moveTo(x, y);
      } else {
        ribbon.lineTo(x, y);
      }
    }
    canvas.drawPath(
      ribbon,
      Paint()
        ..color = const Color(0xFFFFB6D1).withValues(alpha: 0.22)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round,
    );
  }

  void _paintLivingForest(Canvas canvas, Size size, double p, double t) {
    // 8 wandering golden fireflies glowing around the Space cover.
    for (int i = 0; i < 8; i++) {
      final x =
          size.width * (0.10 + (i * 0.115) % 0.82) + math.sin(t + i * 1.4) * 18;
      final y =
          size.height * (0.09 + (i * 0.045) % 0.22) + math.cos(t * 1.3 + i) * 12;
      final glow = 0.3 + 0.7 * (0.5 + 0.5 * math.sin(t * 3 + i * 1.9));
      canvas.drawCircle(
        Offset(x, y),
        6.5,
        Paint()
          ..color = const Color(0xFFBEF264).withValues(alpha: 0.28 * glow)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
      canvas.drawCircle(
        Offset(x, y),
        2.0,
        Paint()..color = const Color(0xFFFEF9C3).withValues(alpha: 0.88 * glow),
      );
    }
  }

  void _paintLivingButterflies(Canvas canvas, Size size, double p, double t) {
    // Graceful sky-lilac silk ribbon floating gently across upper Space cover.
    final ribbon = Path();
    for (int i = 0; i <= 16; i++) {
      final frac = i / 16.0;
      final x = size.width * frac;
      final y = size.height * 0.15 + math.sin(frac * 4.2 + t * 2) * 12;
      if (i == 0) {
        ribbon.moveTo(x, y);
      } else {
        ribbon.lineTo(x, y);
      }
    }
    canvas.drawPath(
      ribbon,
      Paint()
        ..shader = LinearGradient(
          colors: [
            const Color(0xFF7DD3FC).withValues(alpha: 0.22),
            const Color(0xFFC084FC).withValues(alpha: 0.28),
            const Color(0xFFF9A8D4).withValues(alpha: 0.24),
          ],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height * 0.30))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );

    // 3 fluttering sky-blue / lilac / rose crystal butterflies.
    for (int i = 0; i < 3; i++) {
      final ang = t + i * 2.1;
      final x = size.width * (0.22 + i * 0.28) + math.sin(ang) * 34;
      final y = size.height * (0.14 + (i % 2) * 0.08) + math.sin(ang * 2) * 14;
      final flap = 0.45 + 0.55 * math.cos(t * 18 + i * 2.0).abs();
      final wing = i == 0
          ? const Color(0xFF7DD3FC)
          : i == 1
          ? const Color(0xFFC084FC)
          : const Color(0xFFF472B6);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(math.cos(ang) * 0.28);
      canvas.scale(flap, 1.0);
      _drawCrystalButterfly(
        canvas,
        8.4,
        wing.withValues(alpha: 0.80),
        const Color(0xFFFFFBEB).withValues(alpha: 0.88),
      );
      canvas.restore();
    }

    // Soft floating rainbow bubbles & tiny pearl hearts.
    for (int i = 0; i < 4; i++) {
      final cyc = (p + i * 0.25) % 1.0;
      final bx = size.width * (0.15 + i * 0.22) + math.sin(t * 2 + i) * 10;
      final by = size.height * (0.28 - cyc * 0.22);
      final op = math.sin(cyc * math.pi).clamp(0.0, 1.0) * 0.65;
      if (i.isEven) {
        canvas.drawCircle(
          Offset(bx, by),
          4.0,
          Paint()
            ..color = const Color(0xFFE0F2FE).withValues(alpha: op)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.1,
        );
      } else {
        canvas.save();
        canvas.translate(bx, by);
        _drawSpaceHeart(
          canvas,
          3.8,
          const Color(0xFFF472B6).withValues(alpha: op),
        );
        canvas.restore();
      }
    }
  }

  void _paintTapInteraction(Canvas canvas, Offset origin, double e) {
    final fade = (1 - e).clamp(0.0, 1.0);
    final ease = Curves.easeOutCubic.transform(e);
    if (spec.ambientMotif == ShopAmbientMotif.quantumOrbit ||
        spec.ambientMotif == ShopAmbientMotif.silverAurora) {
      // Mini probe dashes diagonally away from tap point!
      final isSilver = spec.ambientMotif == ShopAmbientMotif.silverAurora;
      final probePos = origin + Offset(95 * ease, -68 * ease);
      _drawStarship(
        canvas,
        probePos,
        -0.62,
        scale: 0.58,
        hullColor: isSilver ? const Color(0xFFF1F5F9) : const Color(0xFF0E2A47),
        trimColor: isSilver ? const Color(0xFF38BDF8) : const Color(0xFF38E8FF),
        flameColor: isSilver ? const Color(0xFFFDE68A) : const Color(0xFFA5F3FC),
        alpha: fade,
        trailLength: 48 * ease,
        solarSail: isSilver,
      );
    } else if (spec.ambientMotif == ShopAmbientMotif.youthfulPrism) {
      // Twin crystal butterflies + glowing maiden heart + iridescent bubble!
      for (final dir in [-1.0, 1.0]) {
        final pos = origin + Offset(dir * 38 * ease, -66 * ease);
        final flap = 0.5 + 0.5 * math.cos(e * 28).abs();
        canvas.save();
        canvas.translate(pos.dx, pos.dy);
        canvas.scale(flap, 1.0);
        _drawCrystalButterfly(
          canvas,
          7.4,
          (dir < 0 ? const Color(0xFF7DD3FC) : const Color(0xFFC084FC))
              .withValues(alpha: fade),
          const Color(0xFFFFFBEB).withValues(alpha: fade),
        );
        canvas.restore();
      }
      canvas.save();
      canvas.translate(origin.dx, origin.dy - 46 * ease);
      _drawSpaceHeart(
        canvas,
        6.2 * (0.7 + 0.4 * ease),
        const Color(0xFFF472B6).withValues(alpha: fade),
      );
      canvas.restore();
      _drawSparkStar(
        canvas,
        origin + Offset(18 * ease, -82 * ease),
        4.6,
        Paint()..color = const Color(0xFFFDE68A).withValues(alpha: fade),
      );
    } else if (spec.ambientMotif == ShopAmbientMotif.summerForest) {
      for (int i = 0; i < 6; i++) {
        final a = i * math.pi / 3 + e * 1.4;
        final pos = origin + Offset(math.cos(a) * 44 * ease, math.sin(a) * 44 * ease - 22 * ease);
        canvas.drawCircle(
          pos,
          3.2 * fade + 1.2,
          Paint()..color = const Color(0xFFFEF08A).withValues(alpha: fade),
        );
      }
    } else if (spec.ambientMotif == ShopAmbientMotif.oceanBubbles) {
      for (int i = 0; i < 5; i++) {
        final pos = origin + Offset((i - 2) * 14.0 * ease, -56 * ease - i * 5);
        canvas.drawCircle(
          pos,
          4.2 + (i % 2) * 2.0,
          Paint()
            ..color = const Color(0xFF79EEE6).withValues(alpha: 0.85 * fade)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2,
        );
      }
    } else if (spec.ambientMotif == ShopAmbientMotif.cosmicStars) {
      final head = origin + Offset(-78 * ease, -42 * ease);
      final tail = origin + Offset(-24 * ease, -12 * ease);
      canvas.drawLine(
        head,
        tail,
        Paint()
          ..color = const Color(0xFFFDE68A).withValues(alpha: 0.9 * fade)
          ..strokeWidth = 2.0
          ..strokeCap = StrokeCap.round,
      );
      _drawSparkStar(
        canvas,
        head,
        5.5,
        Paint()..color = Colors.white.withValues(alpha: fade),
      );
    } else if (spec.ambientMotif == ShopAmbientMotif.sakuraPetals) {
      for (int i = 0; i < 5; i++) {
        final a = i * 1.25 + e * 2.0;
        final pos = origin + Offset(math.cos(a) * 42 * ease, math.sin(a) * 42 * ease - 18 * ease);
        canvas.save();
        canvas.translate(pos.dx, pos.dy);
        canvas.rotate(a);
        _drawPetalShape(
          canvas,
          5.8,
          const Color(0xFFFFB6D1).withValues(alpha: 0.9 * fade),
        );
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_SpaceLivingScenePainter old) => true;
}

// ==================== Shared High-Detail Hero Vector Shapes ====================

void _drawStarship(
  Canvas canvas,
  Offset pos,
  double angle, {
  required double scale,
  required Color hullColor,
  required Color trimColor,
  required Color flameColor,
  required double alpha,
  required double trailLength,
  bool solarSail = false,
}) {
  if (alpha <= 0.01) return;
  canvas.save();
  canvas.translate(pos.dx, pos.dy);
  canvas.rotate(angle);
  canvas.scale(scale);

  // Twin luminous ion engine trails.
  if (trailLength > 2) {
    for (final dy in [-4.5, 4.5]) {
      final trailRect = Rect.fromLTRB(-14 - trailLength, dy - 2.2, -12, dy + 2.2);
      canvas.drawRRect(
        RRect.fromRectAndRadius(trailRect, const Radius.circular(3)),
        Paint()
          ..shader = LinearGradient(
            colors: [
              Colors.transparent,
              trimColor.withValues(alpha: 0.42 * alpha),
              flameColor.withValues(alpha: 0.92 * alpha),
            ],
          ).createShader(trailRect),
      );
    }
  }

  // Optional golden solar sails for Silver Aurora (#5).
  if (solarSail) {
    final sail = Path()
      ..moveTo(-2, -6)
      ..lineTo(-10, -24)
      ..lineTo(6, -14)
      ..close();
    final sail2 = Path()
      ..moveTo(-2, 6)
      ..lineTo(-10, 24)
      ..lineTo(6, 14)
      ..close();
    final sailPaint = Paint()
      ..color = flameColor.withValues(alpha: 0.34 * alpha);
    final sailStroke = Paint()
      ..color = flameColor.withValues(alpha: 0.80 * alpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawPath(sail, sailPaint);
    canvas.drawPath(sail2, sailPaint);
    canvas.drawPath(sail, sailStroke);
    canvas.drawPath(sail2, sailStroke);
  }

  // Sleek delta-wing cruiser silhouette.
  final wing = Path()
    ..moveTo(22, 0)
    ..lineTo(4, -5.5)
    ..lineTo(-13, -15)
    ..lineTo(-17, -11.5)
    ..lineTo(-11, -4)
    ..lineTo(-15, 0)
    ..lineTo(-11, 4)
    ..lineTo(-17, 11.5)
    ..lineTo(-13, 15)
    ..lineTo(4, 5.5)
    ..close();
  canvas.drawPath(wing, Paint()..color = hullColor.withValues(alpha: 0.95 * alpha));
  canvas.drawPath(
    wing,
    Paint()
      ..color = trimColor.withValues(alpha: 0.92 * alpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.35,
  );
  // Glowing cockpit visor + engine core.
  canvas.drawOval(
    Rect.fromCenter(center: const Offset(7.5, 0), width: 8.5, height: 3.4),
    Paint()..color = flameColor.withValues(alpha: 0.95 * alpha),
  );
  canvas.drawCircle(
    const Offset(-12.5, -4.5),
    1.8,
    Paint()..color = Colors.white.withValues(alpha: alpha),
  );
  canvas.drawCircle(
    const Offset(-12.5, 4.5),
    1.8,
    Paint()..color = Colors.white.withValues(alpha: alpha),
  );
  canvas.restore();
}

void _drawCelestialWhale(
  Canvas canvas,
  Offset pos,
  double angle, {
  required double scale,
  required double phase,
  required double alpha,
}) {
  if (alpha <= 0.01) return;
  canvas.save();
  canvas.translate(pos.dx, pos.dy);
  canvas.rotate(angle);
  canvas.scale(scale);
  final wag = math.sin(phase) * 4.5;

  final body = Path()
    ..moveTo(28, 1)
    ..cubicTo(24, -12, 4, -14, -12, -5)
    ..cubicTo(-22, 0, -28, -2 + wag * 0.5, -34, -8 + wag)
    ..cubicTo(-30, -1 + wag * 0.5, -30, 3 + wag * 0.5, -35, 8 + wag)
    ..cubicTo(-26, 4 + wag * 0.3, -18, 6, -6, 8)
    ..cubicTo(10, 11, 24, 9, 28, 1)
    ..close();
  canvas.drawPath(
    body,
    Paint()
      ..shader = LinearGradient(
        colors: [
          const Color(0xFF0EA5B7).withValues(alpha: 0.34 * alpha),
          const Color(0xFF79EEE6).withValues(alpha: 0.62 * alpha),
        ],
      ).createShader(const Rect.fromLTWH(-36, -16, 66, 30)),
  );
  canvas.drawPath(
    body,
    Paint()
      ..color = const Color(0xFFCCFBF1).withValues(alpha: 0.85 * alpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2,
  );
  // Glowing star spots on whale's back.
  for (final o in const [Offset(12, -4), Offset(3, -3), Offset(-5, -1)]) {
    canvas.drawCircle(
      o,
      1.4,
      Paint()..color = const Color(0xFFFEF08A).withValues(alpha: 0.9 * alpha),
    );
  }
  canvas.restore();
}

void _drawSparkStar(Canvas canvas, Offset c, double r, Paint p) {
  final inn = r * 0.28;
  final path = Path()
    ..moveTo(c.dx, c.dy - r)
    ..lineTo(c.dx + inn, c.dy - inn)
    ..lineTo(c.dx + r, c.dy)
    ..lineTo(c.dx + inn, c.dy + inn)
    ..lineTo(c.dx, c.dy + r)
    ..lineTo(c.dx - inn, c.dy + inn)
    ..lineTo(c.dx - r, c.dy)
    ..lineTo(c.dx - inn, c.dy - inn)
    ..close();
  canvas.drawPath(path, p);
}

void _drawPetalShape(Canvas canvas, double r, Color color) {
  final p = Path()
    ..moveTo(0, -r)
    ..cubicTo(r * 0.72, -r * 0.5, r * 0.65, r * 0.55, 0, r)
    ..cubicTo(-r * 0.65, r * 0.55, -r * 0.72, -r * 0.5, 0, -r)
    ..close();
  canvas.drawPath(p, Paint()..color = color);
}

void _drawLeafShape(Canvas canvas, double r, Color color) {
  final p = Path()
    ..moveTo(0, -r)
    ..cubicTo(r * 0.8, -r * 0.3, r * 0.7, r * 0.5, 0, r)
    ..cubicTo(-r * 0.7, r * 0.5, -r * 0.8, -r * 0.3, 0, -r)
    ..close();
  canvas.drawPath(p, Paint()..color = color);
}

void _drawCrystalButterfly(
  Canvas canvas,
  double r,
  Color wingColor,
  Color rimColor,
) {
  final leftTop = Path()
    ..moveTo(0, 0)
    ..cubicTo(-r * 0.45, -r * 1.15, -r * 1.35, -r * 0.65, -r * 0.95, 0)
    ..cubicTo(-r * 0.6, r * 0.22, -r * 0.2, r * 0.12, 0, 0)
    ..close();
  final rightTop = Path()
    ..moveTo(0, 0)
    ..cubicTo(r * 0.45, -r * 1.15, r * 1.35, -r * 0.65, r * 0.95, 0)
    ..cubicTo(r * 0.6, r * 0.22, r * 0.2, r * 0.12, 0, 0)
    ..close();
  final leftBot = Path()
    ..moveTo(0, 0)
    ..cubicTo(-r * 0.78, r * 0.18, -r * 0.68, r * 0.95, -r * 0.18, r * 0.65)
    ..close();
  final rightBot = Path()
    ..moveTo(0, 0)
    ..cubicTo(r * 0.78, r * 0.18, r * 0.68, r * 0.95, r * 0.18, r * 0.65)
    ..close();
  final fill = Paint()..color = wingColor;
  final stroke = Paint()
    ..color = rimColor
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.9;
  for (final p in [leftTop, rightTop, leftBot, rightBot]) {
    canvas.drawPath(p, fill);
    canvas.drawPath(p, stroke);
  }
}

void _drawSpaceHeart(Canvas canvas, double r, Color color) {
  final h = Path()
    ..moveTo(0, r * 0.85)
    ..cubicTo(-r * 1.15, r * 0.15, -r * 0.98, -r * 0.78, 0, -r * 0.25)
    ..cubicTo(r * 0.98, -r * 0.78, r * 1.15, r * 0.15, 0, r * 0.85)
    ..close();
  canvas.drawPath(h, Paint()..color = color);
  canvas.drawPath(
    h,
    Paint()
      ..color = Colors.white.withValues(alpha: color.a * 0.75)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85,
  );
}

// ============================================================================
// Friend List Scheme A Suite Showcase (Rotating Luminous Frame + Micro-Particles
// + Styled Gradient Nickname & Suite Badge)
// ============================================================================

String friendSuiteDisplayName(int suiteId) {
  if (suiteId <= 0) return '';
  final dynamicName = ShopCatalog.nameOf(suiteId).trim();
  if (dynamicName.isNotEmpty) return dynamicName;
  if (suiteId < suiteNames.length) return suiteNames[suiteId];
  return '星品套装';
}

IconData friendSuiteMotifIcon(ShopAmbientMotif motif) => switch (motif) {
  ShopAmbientMotif.oceanBubbles => Icons.water_drop_rounded,
  ShopAmbientMotif.cosmicStars => Icons.auto_awesome_rounded,
  ShopAmbientMotif.sakuraPetals => Icons.local_florist_rounded,
  ShopAmbientMotif.quantumOrbit => Icons.bolt_rounded,
  ShopAmbientMotif.silverAurora => Icons.flare_rounded,
  ShopAmbientMotif.summerForest => Icons.eco_rounded,
  ShopAmbientMotif.youthfulPrism => Icons.flutter_dash_rounded,
  ShopAmbientMotif.none => Icons.auto_awesome_rounded,
};

/// Wraps a friend's avatar with a Scheme A rotating luminous sweep ring and
/// their equipped Star Shop [DressedAvatar] ornament frame.
class FriendSuiteAvatarFrame extends StatelessWidget {
  const FriendSuiteAvatarFrame({
    super.key,
    required this.suiteId,
    required this.frameStyle,
    required this.cutoutColor,
    required this.child,
    this.pulse,
  });

  final int suiteId;
  final int frameStyle;
  final Color cutoutColor;
  final Widget child;
  final Animation<double>? pulse;

  @override
  Widget build(BuildContext context) {
    final effectiveSuite = suiteId > 0 ? suiteId : frameStyle;
    if (effectiveSuite <= 0) return child;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final spec = ShopSkin.suiteSpec(effectiveSuite);
    final accent = spec.accent(dark);
    final accentEnd = dark ? spec.accentEndDark : spec.accentEndLight;
    final highlight = spec.highlight;
    final effectiveFrame = frameStyle > 0 ? frameStyle : effectiveSuite;

    Widget buildRing(double turn) {
      return Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: Transform.rotate(
              angle: turn * math.pi * 2,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: SweepGradient(
                    colors: [accent, highlight, accentEnd, accent],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: accent.withValues(alpha: dark ? 0.36 : 0.26),
                      blurRadius: 9,
                      spreadRadius: 0.5,
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(2.2),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: cutoutColor,
                shape: BoxShape.circle,
              ),
              child: Padding(
                padding: const EdgeInsets.all(1.3),
                child: DressedAvatar(style: effectiveFrame, child: child),
              ),
            ),
          ),
        ],
      );
    }

    if (pulse == null) return buildRing(0.18);
    return AnimatedBuilder(
      animation: pulse!,
      builder: (_, _) => buildRing(pulse!.value),
    );
  }
}

/// Compact themed suite badge shown next to a friend's nickname.
class FriendSuiteBadgePill extends StatelessWidget {
  const FriendSuiteBadgePill({
    super.key,
    required this.suiteId,
    required this.isDark,
  });

  final int suiteId;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    if (suiteId <= 0) return const SizedBox.shrink();
    final spec = ShopSkin.suiteSpec(suiteId);
    final accent = spec.accent(isDark);
    final label = friendSuiteDisplayName(suiteId);
    final fg = isDark ? spec.highlight : accent;
    return Container(
      key: ValueKey('friend_suite_badge_$suiteId'),
      padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: accent.withValues(alpha: isDark ? 0.22 : 0.12),
        border: Border.all(
          color: accent.withValues(alpha: isDark ? 0.42 : 0.26),
          width: 0.85,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(friendSuiteMotifIcon(spec.ambientMotif), size: 10.5, color: fg),
          const SizedBox(width: 3),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                height: 1.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Gradient-styled friend nickname harmonized with their equipped Star Shop suite.
class FriendSuiteNameText extends StatelessWidget {
  const FriendSuiteNameText({
    super.key,
    required this.name,
    required this.suiteId,
    required this.isDark,
    this.fontSize = 16,
  });

  final String name;
  final int suiteId;
  final bool isDark;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final spec = ShopSkin.suiteSpec(suiteId);
    final start = isDark ? spec.highlight : spec.accentLight;
    final end = isDark ? spec.accentDark : spec.accentEndLight;
    final letterSpacing = spec.ambientMotif == ShopAmbientMotif.quantumOrbit
        ? 0.45
        : null;
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (bounds) => LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [start, end],
      ).createShader(bounds),
      child: Text(
        name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: Colors.white,
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          letterSpacing: letterSpacing,
        ),
      ),
    );
  }
}

/// Scheme A lightweight right-side ambient motif particle overlay driven by a
/// single shared [Animation<double>] across the entire friend list.
class FriendSuiteRowFxOverlay extends StatelessWidget {
  const FriendSuiteRowFxOverlay({
    super.key,
    required this.suiteId,
    required this.seed,
    required this.isDark,
    this.pulse,
  });

  final int suiteId;
  final int seed;
  final bool isDark;
  final Animation<double>? pulse;

  @override
  Widget build(BuildContext context) {
    if (suiteId <= 0) return const SizedBox.shrink();
    final spec = ShopSkin.suiteSpec(suiteId);
    Widget paintWith(double phase) => RepaintBoundary(
      child: CustomPaint(
        key: ValueKey('friend_suite_fx_$suiteId'),
        painter: _FriendSuiteParticlesPainter(
          spec: spec,
          phase: phase,
          seed: seed,
          isDark: isDark,
        ),
        child: const SizedBox.expand(),
      ),
    );
    if (pulse == null) return paintWith(0.32);
    return AnimatedBuilder(
      animation: pulse!,
      builder: (_, _) => paintWith(pulse!.value),
    );
  }
}

class _FriendSuiteParticlesPainter extends CustomPainter {
  const _FriendSuiteParticlesPainter({
    required this.spec,
    required this.phase,
    required this.seed,
    required this.isDark,
  });

  final ShopSuiteSpec spec;
  final double phase;
  final int seed;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = size.width;
    final h = size.height;
    final accent = spec.accent(isDark);
    final accentEnd = isDark ? spec.accentEndDark : spec.accentEndLight;
    final highlight = spec.highlight;
    final rect = Offset.zero & size;

    // Right-side soft theme shimmer mist (alpha-0 matching color avoids Impeller dark fringe).
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          stops: const [0.38, 0.78, 1.0],
          colors: [
            accent.withValues(alpha: 0),
            accent.withValues(alpha: isDark ? 0.08 : 0.05),
            accentEnd.withValues(alpha: isDark ? 0.16 : 0.11),
          ],
        ).createShader(rect),
    );

    final motif = spec.ambientMotif;
    final t = phase * math.pi * 2;

    if (motif == ShopAmbientMotif.silverAurora) {
      // Gentle translucent diagonal aurora band on right side
      final bandX = w * (0.58 + 0.18 * math.sin(t + seed));
      canvas.save();
      canvas.translate(bandX, h * 0.5);
      canvas.rotate(-0.42);
      final bandRect = Rect.fromCenter(
        center: Offset.zero,
        width: w * 0.24,
        height: h * 1.6,
      );
      canvas.drawRect(
        bandRect,
        Paint()
          ..shader = LinearGradient(
            colors: [
              highlight.withValues(alpha: 0),
              highlight.withValues(alpha: isDark ? 0.16 : 0.22),
              highlight.withValues(alpha: 0),
            ],
          ).createShader(bandRect),
      );
      canvas.restore();
    }

    // 5 gentle motif micro-particles drifting across the right half
    for (int i = 0; i < 5; i++) {
      final speed = 1 + (i % 2);
      final p = (phase * speed + i * 0.21 + (seed % 19) * 0.053) % 1.0;
      final fade = math.sin(p * math.pi).clamp(0.0, 1.0);
      final alpha = fade * (isDark ? 0.72 : 0.60);
      if (alpha <= 0.02) continue;

      final xFrac = 0.54 + (((i * 37 + seed * 13).abs() % 42) / 100.0);
      final px = w * xFrac + math.sin(t + i * 1.7 + seed) * 6.5;
      final pyUp = h * (0.94 - p * 0.88);
      final pyDown = h * (0.06 + p * 0.88);
      final tone = i.isEven ? accent : accentEnd;

      switch (motif) {
        case ShopAmbientMotif.oceanBubbles:
          final r = 2.8 + (i % 3) * 1.25;
          canvas.drawCircle(
            Offset(px, pyUp),
            r,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.15
              ..color = Color.lerp(
                tone,
                Colors.white,
                isDark ? 0.35 : 0.15,
              )!.withValues(alpha: alpha),
          );
          canvas.drawCircle(
            Offset(px - r * 0.3, pyUp - r * 0.3),
            r * 0.26,
            Paint()..color = Colors.white.withValues(alpha: alpha * 0.9),
          );
        case ShopAmbientMotif.sakuraPetals:
          final r = 4.2 + (i % 2) * 1.4;
          canvas.save();
          canvas.translate(px - p * 12, pyDown);
          canvas.rotate(t * 0.6 + i * 1.1);
          final path = Path()
            ..moveTo(0, -r)
            ..cubicTo(r * 0.72, -r * 0.42, r * 0.65, r * 0.55, 0, r)
            ..cubicTo(-r * 0.65, r * 0.55, -r * 0.72, -r * 0.42, 0, -r)
            ..close();
          canvas.drawPath(
            path,
            Paint()..color = tone.withValues(alpha: alpha),
          );
          canvas.restore();
        case ShopAmbientMotif.quantumOrbit:
          final barX = w * (0.54 + p * 0.42);
          final barY = h * (0.18 + i * 0.16);
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(barX, barY, 12 + (i % 2) * 6.0, 1.8),
              const Radius.circular(2),
            ),
            Paint()..color = tone.withValues(alpha: alpha),
          );
        case ShopAmbientMotif.summerForest:
          final r = 2.6 + (i % 2) * 1.1;
          canvas.drawCircle(
            Offset(px, pyUp),
            r * 2.1,
            Paint()
              ..color = highlight.withValues(alpha: alpha * 0.36)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.5),
          );
          canvas.drawCircle(
            Offset(px, pyUp),
            r * 0.7,
            Paint()
              ..color = Color.lerp(highlight, Colors.white, 0.5)!.withValues(
                alpha: alpha,
              ),
          );
        case ShopAmbientMotif.youthfulPrism:
          if (i.isEven) {
            final flap = 0.55 + 0.45 * math.sin(t * 3.0 + i * 1.8).abs();
            final r = 4.6 + (i % 2) * 1.1;
            canvas.save();
            canvas.translate(px, pyUp);
            canvas.scale(flap, 1.0);
            _drawCrystalButterfly(
              canvas,
              r,
              tone.withValues(alpha: alpha * 0.85),
              Colors.white.withValues(alpha: alpha * 0.55),
            );
            canvas.restore();
          } else {
            _paintMiniStar4(
              canvas,
              Offset(px, pyUp),
              3.8 + (i % 2) * 1.1,
              (isDark ? highlight : accentEnd).withValues(alpha: alpha),
            );
          }
        case ShopAmbientMotif.cosmicStars:
        case ShopAmbientMotif.silverAurora:
        case ShopAmbientMotif.none:
          final twinkle = 0.55 + 0.45 * math.sin(t * 2.0 + i * 1.5);
          _paintMiniStar4(
            canvas,
            Offset(px, pyUp),
            (3.4 + (i % 2) * 1.5) * twinkle,
            (isDark ? highlight : tone).withValues(alpha: alpha),
          );
      }
    }
  }

  void _paintMiniStar4(Canvas canvas, Offset c, double r, Color color) {
    final path = Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx + r * 0.82, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx - r * 0.82, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_FriendSuiteParticlesPainter old) =>
      old.phase != phase ||
      old.spec.id != spec.id ||
      old.isDark != isDark ||
      old.seed != seed;
}

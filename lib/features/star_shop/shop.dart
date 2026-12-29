import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../utils/gloabl.dart';
import '../../utils/storageUtil.dart';
import '../points/points_api.dart';
import 'theme_pack_manager.dart';

const int suiteCount = 7;
const int maxDynamicSuiteId = 250;

const suiteNames = [
  '全信默认',
  '浅海鲸歌',
  '星环漫游',
  '樱糖云梦',
  '苍穹跃迁',
  '星海晨曦',
  '夏森幽语',
  '初夏绮梦',
];

const slots = ['应用配色', '聊天背景', '聊天气泡', '头像框', '按键特效'];

const pieces = [
  ['默认配色', '原聊天背景', '默认气泡', '无头像框', '无特效'],
  ['潮汐青', '浅海鲸歌', '海盐珍珠', '贝壳花冠', '水珠飞溅'],
  ['星夜紫', '星环漫游', '星河之约', '行星轨道', '星芒散落'],
  ['蜜桃粉', '樱糖云梦', '丝带物语', '樱花蝴蝶结', '樱花飘落'],
  ['量子深空', '苍穹跃迁', '曲率脉冲', '轨道雷达环', '全息雷达'],
  ['银翼太空', '星海晨曦', '银翼光匣', '太阳帆金环', '星尘推进'],
  ['夏木青', '夏森幽语', '露叶青瓷', '绿叶萤环', '林叶萤火'],
  ['绮梦霞', '初夏绮梦', '幻彩蝶语', '星纱花冠', '蝶舞星芒'],
];

const defaultBundlePrices = [588, 688, 628, 728, 698, 658, 688];
const defaultPiecePrices = [218, 168, 128, 138, 108];

const emptyLook = [0, 0, 0, 0, 0];

/// Dynamic suite product received from the server's `star_suite_catalog` table
/// (or synthesized from built-in defaults for legacy servers).
class StarSuiteProduct {
  const StarSuiteProduct({
    required this.id,
    required this.name,
    required this.tagline,
    required this.badge,
    required this.bundlePrice,
    required this.piecePrices,
    required this.pieceNames,
    required this.wallpaperUrl,
    required this.status,
    required this.sortOrder,
    required this.unlockedMask,
    required this.spent,
    required this.theme,
    this.availableOnServer = true,
  });

  final int id;
  final String name;
  final String tagline;
  final String badge;
  final int bundlePrice;
  final List<int> piecePrices;
  final List<String> pieceNames;
  final String wallpaperUrl;
  final int status; // 1 = on sale, 0 = off shelf
  final int sortOrder;
  final int unlockedMask;
  final int spent;
  final Map<String, dynamic> theme;
  final bool availableOnServer;

  bool get onSale => status == 1;
}

/// Global in-memory registry of dynamic suites fetched from the server.
/// Allows any newly added suite in Admin Center (e.g., suite #6, #7...) to render
/// immediately across all screens without shipping a new client build.
class ShopCatalog {
  static final ValueNotifier<int> version = ValueNotifier<int>(0);
  static final Map<int, StarSuiteProduct> _byId = {};

  static void register(Iterable<StarSuiteProduct> items) {
    bool changed = false;
    for (final item in items) {
      if (item.id <= 0 || item.id > maxDynamicSuiteId) continue;
      final prev = _byId[item.id];
      if (prev == null ||
          prev.name != item.name ||
          prev.tagline != item.tagline ||
          prev.badge != item.badge ||
          prev.wallpaperUrl != item.wallpaperUrl ||
          prev.bundlePrice != item.bundlePrice ||
          !mapEquals(prev.theme, item.theme)) {
        _byId[item.id] = item;
        changed = true;
      }
    }
    if (changed) version.value++;
    unawaited(ThemePackManager.instance.syncSuites(_byId.values));
  }

  static void notifyPackInstalled() {
    version.value++;
  }

  static void clear() {
    if (_byId.isNotEmpty) {
      _byId.clear();
      version.value++;
    }
  }

  static StarSuiteProduct? of(int suiteId) => _byId[suiteId];

  static String nameOf(int suiteId) {
    if (suiteId <= 0) return suiteNames[0];
    final dynamicName = _byId[suiteId]?.name;
    if (dynamicName != null && dynamicName.isNotEmpty) return dynamicName;
    if (suiteId < suiteNames.length) return suiteNames[suiteId];
    return '主题套装 #$suiteId';
  }

  static String pieceNameOf(int suiteId, int slot) {
    if (suiteId <= 0) return pieces[0][slot];
    final dyn = _byId[suiteId]?.pieceNames;
    if (dyn != null && slot < dyn.length && dyn[slot].isNotEmpty) {
      return dyn[slot];
    }
    if (suiteId < pieces.length) return pieces[suiteId][slot];
    return '${nameOf(suiteId)}${slots[slot]}';
  }

  static String wallpaperUrlOf(int suiteId) {
    if (suiteId <= 0) return '';
    final url = _byId[suiteId]?.wallpaperUrl ?? '';
    if (url.isNotEmpty) return url;
    if (suiteId <= suiteCount) return 'asset:bg${suiteId - 1}';
    return 'asset:bg0';
  }

  static Map<String, dynamic>? themeOf(int suiteId) {
    final t = _byId[suiteId]?.theme;
    return (t != null && t.isNotEmpty) ? t : null;
  }

  static bool isDarkLocked(int suiteId) {
    if (suiteId <= 0) return false;
    final t = _byId[suiteId]?.theme;
    if (t != null && t['darkLocked'] is bool) {
      return t['darkLocked'] as bool;
    }
    return suiteId == 2 || suiteId == 4;
  }
}

bool isDarkLockedSuite(int suite) => ShopCatalog.isDarkLocked(suite);

String wallAsset(int suite) =>
    'assets/images/star_shop/bg${(suite - 1).clamp(0, suiteCount - 1)}.webp';

class ShopSnapshot {
  ShopSnapshot._({
    required this.catalog,
    required this.balance,
    required this.revision,
    required this.styles,
    required this.serverSuiteCount,
    required this.suites,
    required this.byId,
    required this.orders,
    required this.defaultPrices,
  });

  factory ShopSnapshot(PointData json) {
    final catalog = json['catalog'] as int;
    final balance = json['balance'] as int;
    final revision = json['revision'] as int;
    final styles = _fixedList(json, 'styles', 5, maxDynamicSuiteId);
    final prices = _fixedList(json, 'prices', 5, 1000000);
    final orders = List<PointData>.from(json['orders'] as List);

    final dynamicSuites = <StarSuiteProduct>[];
    final byId = <int, StarSuiteProduct>{};
    int serverCount = 0;

    if (json['suites'] is List && (json['suites'] as List).isNotEmpty) {
      final rawList = json['suites'] as List;
      for (final raw in rawList) {
        final m = Map<String, dynamic>.from(raw as Map);
        final id = m['id'] as int;
        final bundlePrice = m['bundlePrice'] as int;
        final unlocked = m['unlocked'] as int;
        final spent = m['spent'] as int;
        final status = (m['status'] as int?) ?? 1;
        final sortOrder = (m['sortOrder'] as int?) ?? (id * 10);
        if (id < 1 ||
            id > maxDynamicSuiteId ||
            bundlePrice <= 0 ||
            unlocked < 0 ||
            unlocked > 31 ||
            spent < 0 ||
            (spent >= bundlePrice && unlocked != 31)) {
          throw const PointsError('请更新全信后重新打开商城');
        }
        final pPrices = m['piecePrices'] is List &&
                (m['piecePrices'] as List).length == 5
            ? List<int>.unmodifiable(
                (m['piecePrices'] as List).map((e) => e as int),
              )
            : prices;
        final pNames = m['pieceNames'] is List &&
                (m['pieceNames'] as List).length == 5
            ? List<String>.unmodifiable(
                (m['pieceNames'] as List).map((e) => e.toString()),
              )
            : id <= suiteCount
            ? pieces[id]
            : List<String>.generate(
                5,
                (k) => '${m['name'] ?? '主题'}${slots[k]}',
              );
        final themeMap = m['theme'] is Map
            ? Map<String, dynamic>.from(m['theme'] as Map)
            : const <String, dynamic>{};
        final item = StarSuiteProduct(
          id: id,
          name: (m['name'] as String?)?.trim().isNotEmpty == true
              ? (m['name'] as String).trim()
              : ShopCatalog.nameOf(id),
          tagline: (m['tagline'] as String?) ?? '',
          badge: (m['badge'] as String?) ?? '',
          bundlePrice: bundlePrice,
          piecePrices: pPrices,
          pieceNames: pNames,
          wallpaperUrl: (m['wallpaperUrl'] as String?) ??
              (id <= suiteCount ? 'asset:bg${id - 1}' : ''),
          status: status,
          sortOrder: sortOrder,
          unlockedMask: unlocked,
          spent: spent,
          theme: themeMap,
          availableOnServer: true,
        );
        dynamicSuites.add(item);
        byId[id] = item;
        if (id > serverCount) serverCount = id;
      }
      dynamicSuites.sort((a, b) {
        final cmp = a.sortOrder.compareTo(b.sortOrder);
        return cmp != 0 ? cmp : a.id.compareTo(b.id);
      });
    } else {
      // Legacy server without dynamic `suites[]` array.
      final rawBundles = _varList(json, 'bundles', 1000000);
      final rawUnlocked = _varList(json, 'unlocked', 31);
      final rawSpent = _varList(json, 'spent', 1000000);
      serverCount = rawBundles.length;
      if (serverCount < 3 ||
          rawUnlocked.length != serverCount ||
          rawSpent.length != serverCount ||
          rawBundles.any((n) => n <= 0)) {
        throw const PointsError('请更新全信后重新打开商城');
      }
      final totalSuites = max(serverCount, suiteCount);
      for (int id = 1; id <= totalSuites; id++) {
        final onServer = id <= serverCount;
        final bp = onServer
            ? rawBundles[id - 1]
            : defaultBundlePrices[id - 1];
        final u = onServer ? rawUnlocked[id - 1] : 0;
        final sp = onServer ? rawSpent[id - 1] : 0;
        if (onServer && sp >= bp && u != 31) {
          throw const PointsError('请更新全信后重新打开商城');
        }
        final item = StarSuiteProduct(
          id: id,
          name: id < suiteNames.length ? suiteNames[id] : '主题 #$id',
          tagline: '',
          badge: '',
          bundlePrice: bp,
          piecePrices: prices,
          pieceNames: id < pieces.length ? pieces[id] : pieces[1],
          wallpaperUrl: id <= suiteCount ? 'asset:bg${id - 1}' : '',
          status: 1,
          sortOrder: id * 10,
          unlockedMask: u,
          spent: sp,
          theme: const {},
          availableOnServer: onServer,
        );
        dynamicSuites.add(item);
        byId[id] = item;
      }
    }

    final snapshot = ShopSnapshot._(
      catalog: catalog,
      balance: balance,
      revision: revision,
      styles: styles,
      serverSuiteCount: serverCount,
      suites: List<StarSuiteProduct>.unmodifiable(dynamicSuites),
      byId: Map<int, StarSuiteProduct>.unmodifiable(byId),
      orders: orders,
      defaultPrices: prices,
    );

    if ((catalog != 1 && catalog != 2) ||
        balance < 0 ||
        revision < 0 ||
        prices.contains(0) ||
        !snapshot.canWear(styles)) {
      throw const PointsError('请更新全信后重新打开商城');
    }

    ShopCatalog.register(dynamicSuites);
    return snapshot;
  }

  final int catalog;
  final int balance, revision, serverSuiteCount;
  final List<int> styles;
  final List<StarSuiteProduct> suites;
  final Map<int, StarSuiteProduct> byId;
  final List<PointData> orders;
  final List<int> defaultPrices;

  /// Suites visible in the storefront (on sale or already partially/fully owned).
  List<StarSuiteProduct> get storeSuites =>
      suites.where((s) => s.onSale).toList(growable: false);

  /// Suites available in Wardrobe outfit picker (on sale or owned).
  List<StarSuiteProduct> get wardrobeSuites => suites
      .where((s) => s.onSale || s.unlockedMask != 0)
      .toList(growable: false);

  static List<int> _fixedList(
    PointData json,
    String name,
    int length,
    int limit,
  ) {
    final values = List<int>.unmodifiable(json[name] as List);
    if (values.length != length || values.any((n) => n < 0 || n > limit)) {
      throw const FormatException();
    }
    return values;
  }

  static List<int> _varList(PointData json, String name, int limit) {
    final values = List<int>.unmodifiable(json[name] as List);
    if (values.isEmpty ||
        values.length > maxDynamicSuiteId ||
        values.any((n) => n < 0 || n > limit)) {
      throw const FormatException();
    }
    return values;
  }

  bool isAvailableOnServer(int s) {
    if (s == 0) return true;
    final item = byId[s];
    return item != null && item.availableOnServer && item.onSale;
  }

  int bundlePriceOf(int s) =>
      byId[s]?.bundlePrice ??
      (s >= 1 && s <= defaultBundlePrices.length
          ? defaultBundlePrices[s - 1]
          : 688);

  int spentOf(int s) => byId[s]?.spent ?? 0;

  // Wire suite IDs are 1..maxDynamicSuiteId. Internally -1 denotes bundle, 0..4 slot.
  bool owns(int s, int k) {
    if (s == 0) return true;
    final item = byId[s];
    if (item == null) return false;
    return k < 0 ? item.unlockedMask == 31 : item.unlockedMask & (1 << k) != 0;
  }

  bool canWear(List<int> look) =>
      look.length == 5 && look.indexed.every((v) => owns(v.$2, v.$1));

  int due(int s, int k) {
    if (owns(s, k)) return 0;
    final item = byId[s];
    if (item == null) return 0;
    final rest = item.bundlePrice - item.spent;
    return k < 0 ? rest : min(item.piecePrices[k], rest);
  }

  // Estimate for the list only. Each order still has its own server quote.
  int missingCost(List<int> look) {
    final totals = <int, int>{};
    for (final (k, s) in look.indexed) {
      if (s > 0) totals[s] = (totals[s] ?? 0) + due(s, k);
    }
    var sum = 0;
    totals.forEach((s, raw) {
      sum += min(raw, due(s, -1));
    });
    return sum;
  }

  PointData purchase(int s, int k, String key) => {
    'op': 'buyStyle',
    'suite': s,
    'part': k + 1,
    'amount': due(s, k),
    'catalog': catalog,
    'key': key,
  };
}

class Wardrobe {
  static final applied = ValueNotifier<List<int>>(emptyLook);
  static int _generation = 0;
  static String? _owner;
  static int _revision = -1;
  static const _lastLookKey = 'star_shop_last_look_v1';
  static const _lastWallPathKey = 'star_shop_last_wall_path_v1';

  static void clear() {
    _generation++;
    _owner = null;
    _revision = -1;
    applied.value = emptyLook;
    ShopCatalog.clear();
  }

  static void clearCachedStartup() {
    try {
      unawaited(StorageUtil.remove(_lastLookKey));
      unawaited(StorageUtil.remove(_lastWallPathKey));
    } catch (_) {
      // Ignore if StorageUtil is not initialized (e.g. isolated unit tests).
    }
  }

  static int cachedStartupSuite() {
    try {
      final raw = StorageUtil.getString(_lastLookKey)?.trim() ?? '';
      if (raw.isEmpty) return 0;
      final parts = raw.split(',');
      if (parts.length != 5) return 0;
      final look = parts
          .map((e) => (int.tryParse(e) ?? 0).clamp(0, maxDynamicSuiteId))
          .toList(growable: false);
      if (look[1] > 0) return look[1];
      if (look[0] > 0) return look[0];
      if (look[3] > 0) return look[3];
      return 0;
    } catch (_) {
      return 0;
    }
  }

  static File? cachedStartupWallpaperFile(int suite) {
    if (suite <= 0 || kIsWeb) return null;
    try {
      final raw = StorageUtil.getString(_lastWallPathKey)?.trim() ?? '';
      if (raw.isEmpty) return null;
      final sep = raw.indexOf('|');
      if (sep <= 0) return null;
      final storedSuite = int.tryParse(raw.substring(0, sep)) ?? -1;
      if (storedSuite != suite) return null;
      final path = raw.substring(sep + 1);
      if (path.isEmpty) return null;
      final f = File(path);
      return f.existsSync() ? f : null;
    } catch (_) {
      return null;
    }
  }

  static void rememberPackWallpaper(int suite, File? file) {
    if (suite <= 0 || file == null || kIsWeb) return;
    final cur = applied.value;
    final active = cur.length > 1 && cur[1] > 0
        ? cur[1]
        : (cur.isNotEmpty ? cur[0] : 0);
    if (active != suite) return;
    try {
      unawaited(StorageUtil.setString(_lastWallPathKey, '$suite|${file.path}'));
    } catch (_) {}
  }

  static void _persistLook(List<int> look) {
    try {
      unawaited(StorageUtil.setString(_lastLookKey, look.join(',')));
      final wallSuite = look.length > 1 && look[1] > 0
          ? look[1]
          : (look.isNotEmpty ? look[0] : 0);
      if (wallSuite > 0) {
        final packWall = ThemePackManager.instance.wallpaperFile(wallSuite);
        if (packWall != null) {
          unawaited(
            StorageUtil.setString(
              _lastWallPathKey,
              '$wallSuite|${packWall.path}',
            ),
          );
        }
      } else {
        unawaited(StorageUtil.remove(_lastWallPathKey));
      }
    } catch (_) {
      // Optional cache; never fail wardrobe updates when storage isn't ready.
    }
  }

  static void accept(String owner, ShopSnapshot shop) {
    if (owner != GlobalUtil().userName || owner.isEmpty) return;
    if (_owner == owner && shop.revision < _revision) return;
    _owner = owner;
    _revision = shop.revision;
    if (!listEquals(applied.value, shop.styles)) applied.value = shop.styles;
    _persistLook(shop.styles);
  }

  static Future<void> sync() async {
    final owner = GlobalUtil().userName ?? '';
    if (owner.isEmpty || (GlobalUtil().token ?? '').isEmpty) return;
    final generation = _generation;
    try {
      final shop = ShopSnapshot(await requestPoints({'op': 'shop'}));
      if (generation == _generation) accept(owner, shop);
    } catch (_) {
      /* Old server or offline: keep the last confirmed style for this session. */
    }
  }
}

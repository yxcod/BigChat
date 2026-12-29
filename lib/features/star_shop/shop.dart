import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../utils/gloabl.dart';
import '../../utils/storageUtil.dart';
import '../chat_effects/data/effect_pack_manager.dart';
import '../chat_effects/domain/chat_effect_sticker.dart';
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
  static const _catalogCacheKey = 'star_shop_suites_catalog_v1';

  static Iterable<StarSuiteProduct> get all => _byId.values;

  static void register(
    Iterable<StarSuiteProduct> items, {
    bool persist = true,
    bool syncPacks = true,
  }) {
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
    if (changed) {
      version.value++;
      if (persist) _persistCatalog();
    }
    if (syncPacks) {
      unawaited(ThemePackManager.instance.syncSuites(_byId.values));
    }
  }

  static void _persistCatalog() {
    if (_byId.isEmpty) return;
    try {
      final list = _byId.values
          .map(
            (s) => <String, dynamic>{
              'id': s.id,
              'name': s.name,
              'tagline': s.tagline,
              'badge': s.badge,
              'bundlePrice': s.bundlePrice,
              'piecePrices': s.piecePrices,
              'pieceNames': s.pieceNames,
              'wallpaperUrl': s.wallpaperUrl,
              'status': s.status,
              'sortOrder': s.sortOrder,
              'theme': s.theme,
            },
          )
          .toList(growable: false);
      unawaited(StorageUtil.setString(_catalogCacheKey, jsonEncode(list)));
    } catch (_) {
      // Ignore if storage is unavailable (e.g. isolated unit tests).
    }
  }

  /// Synchronously restores cached dynamic suite descriptors (colors, dark-lock,
  /// pack manifest metadata) on cold start so Frame 1 matches the user's suite
  /// even for cloud-published `theme_packs/` suites before the network returns.
  static void restoreCached() {
    try {
      final raw = StorageUtil.getString(_catalogCacheKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      final items = <StarSuiteProduct>[];
      for (final entry in decoded) {
        if (entry is! Map) continue;
        final m = Map<String, dynamic>.from(entry);
        final id = (m['id'] as num?)?.toInt() ?? 0;
        if (id < 1 || id > maxDynamicSuiteId) continue;
        final pPrices = m['piecePrices'] is List &&
                (m['piecePrices'] as List).length == 5
            ? List<int>.unmodifiable(
                (m['piecePrices'] as List).map((e) => (e as num).toInt()),
              )
            : defaultPiecePrices;
        final pNames = m['pieceNames'] is List &&
                (m['pieceNames'] as List).length == 5
            ? List<String>.unmodifiable(
                (m['pieceNames'] as List).map((e) => e.toString()),
              )
            : (id < pieces.length
                ? pieces[id]
                : List<String>.generate(5, (k) => '${m['name'] ?? '主题'}${slots[k]}'));
        final themeMap = m['theme'] is Map
            ? Map<String, dynamic>.from(m['theme'] as Map)
            : const <String, dynamic>{};
        items.add(
          StarSuiteProduct(
            id: id,
            name: (m['name'] as String?)?.trim().isNotEmpty == true
                ? (m['name'] as String).trim()
                : nameOf(id),
            tagline: (m['tagline'] as String?) ?? '',
            badge: (m['badge'] as String?) ?? '',
            bundlePrice: (m['bundlePrice'] as num?)?.toInt() ?? 588,
            piecePrices: pPrices,
            pieceNames: pNames,
            wallpaperUrl: (m['wallpaperUrl'] as String?) ??
                (id <= suiteCount ? 'asset:bg${id - 1}' : ''),
            status: (m['status'] as num?)?.toInt() ?? 1,
            sortOrder: (m['sortOrder'] as num?)?.toInt() ?? (id * 10),
            unlockedMask: 0,
            spent: 0,
            theme: themeMap,
            availableOnServer: true,
          ),
        );
      }
      if (items.isNotEmpty) {
        register(items, persist: false, syncPacks: false);
      }
    } catch (_) {}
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

class StarEffectProduct {
  const StarEffectProduct({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.category,
    required this.price,
    required this.status,
    required this.sortOrder,
    required this.owned,
    this.availableOnServer = true,
  });

  final String id;
  final String title;
  final String subtitle;
  final String badge;
  final String category; // 'epic' | 'funny'
  final int price;
  final int status;
  final int sortOrder;
  final bool owned;
  final bool availableOnServer;

  bool get onSale => status == 1;
}

class StarEffectBundle {
  const StarEffectBundle({
    required this.id,
    required this.group,
    required this.title,
    required this.price,
    required this.regularPrice,
    required this.spent,
    required this.due,
    required this.ownedCount,
    required this.totalCount,
    this.availableOnServer = true,
  });

  final String id; // 'bundle:epic' | 'bundle:funny'
  final String group; // 'epic' | 'funny'
  final String title;
  final int price;
  final int regularPrice;
  final int spent;
  final int due;
  final int ownedCount;
  final int totalCount;
  final bool availableOnServer;

  bool get allOwned => totalCount > 0 && ownedCount >= totalCount;
}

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
    required this.effectProducts,
    required this.effectBundles,
    required this.ownedEffects,
    required this.effectOrders,
    required this.hasServerEffects,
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

    // Parse effect emoji catalog, bundles, owned IDs & orders (backward-compatible with older servers).
    final ownedEffects = <String>{};
    if (json['ownedEffects'] is List) {
      for (final raw in json['ownedEffects'] as List) {
        final id = raw.toString().trim();
        if (id.isNotEmpty) ownedEffects.add(id);
      }
    }

    final effectProducts = <StarEffectProduct>[];
    final effectBundles = <StarEffectBundle>[];
    final effectOrders = json['effectOrders'] is List
        ? List<PointData>.from(
            (json['effectOrders'] as List).map(
              (e) => Map<String, dynamic>.from(e as Map),
            ),
          )
        : const <PointData>[];
    final hasServerEffects =
        json['effects'] is List && (json['effects'] as List).isNotEmpty;

    if (hasServerEffects) {
      final rawFxMaps = <Map<String, dynamic>>[];
      for (final raw in json['effects'] as List) {
        final m = Map<String, dynamic>.from(raw as Map);
        rawFxMaps.add(m);
        final id = (m['id'] ?? '').toString().trim();
        if (id.isEmpty) continue;
        final owned = (m['owned'] as bool?) ?? ownedEffects.contains(id);
        if (owned) ownedEffects.add(id);
        final fallback = ChatEffectSticker.byId(id);
        effectProducts.add(
          StarEffectProduct(
            id: id,
            title: (m['title'] as String?)?.trim().isNotEmpty == true
                ? (m['title'] as String).trim()
                : (fallback?.title ?? id),
            subtitle: (m['subtitle'] as String?) ?? (fallback?.subtitle ?? ''),
            badge: (m['badge'] as String?) ?? (fallback?.badge ?? ''),
            category: (m['category'] as String?) ?? (fallback?.category ?? 'epic'),
            price: (m['price'] as num?)?.toInt() ?? (fallback?.defaultPrice ?? 98),
            status: (m['status'] as num?)?.toInt() ?? 1,
            sortOrder: (m['sortOrder'] as num?)?.toInt() ?? 100,
            owned: owned,
            availableOnServer: true,
          ),
        );
      }
      effectProducts.sort((a, b) {
        final cmp = a.sortOrder.compareTo(b.sortOrder);
        return cmp != 0 ? cmp : a.id.compareTo(b.id);
      });
      if (rawFxMaps.isNotEmpty) {
        unawaited(EffectPackManager.instance.syncRawEffects(rawFxMaps));
      }
    } else {
      for (var i = 0; i < ChatEffectSticker.mallStickers.length; i++) {
        final st = ChatEffectSticker.mallStickers[i];
        effectProducts.add(
          StarEffectProduct(
            id: st.id,
            title: st.title,
            subtitle: st.subtitle,
            badge: st.badge,
            category: st.category,
            price: st.defaultPrice,
            status: 1,
            sortOrder: (i + 1) * 10,
            owned: ownedEffects.contains(st.id),
            availableOnServer: false,
          ),
        );
      }
    }

    if (json['effectBundles'] is List &&
        (json['effectBundles'] as List).isNotEmpty) {
      for (final raw in json['effectBundles'] as List) {
        final m = Map<String, dynamic>.from(raw as Map);
        effectBundles.add(
          StarEffectBundle(
            id: (m['id'] ?? '').toString(),
            group: (m['group'] ?? '').toString(),
            title: (m['title'] ?? '').toString(),
            price: (m['price'] as num?)?.toInt() ?? 0,
            regularPrice: (m['regularPrice'] as num?)?.toInt() ?? 0,
            spent: (m['spent'] as num?)?.toInt() ?? 0,
            due: (m['due'] as num?)?.toInt() ?? 0,
            ownedCount: (m['ownedCount'] as num?)?.toInt() ?? 0,
            totalCount: (m['totalCount'] as num?)?.toInt() ?? 0,
            availableOnServer: true,
          ),
        );
      }
    } else {
      effectBundles.addAll(const [
        StarEffectBundle(
          id: 'bundle:epic',
          group: 'epic',
          title: '史诗浪漫 5 枚礼盒',
          price: 498,
          regularPrice: 640,
          spent: 0,
          due: 498,
          ownedCount: 0,
          totalCount: 5,
          availableOnServer: false,
        ),
        StarEffectBundle(
          id: 'bundle:funny',
          group: 'funny',
          title: '恶搞整蛊 4 枚礼盒',
          price: 288,
          regularPrice: 372,
          spent: 0,
          due: 288,
          ownedCount: 0,
          totalCount: 4,
          availableOnServer: false,
        ),
      ]);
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
      effectProducts: List<StarEffectProduct>.unmodifiable(effectProducts),
      effectBundles: List<StarEffectBundle>.unmodifiable(effectBundles),
      ownedEffects: Set<String>.unmodifiable(ownedEffects),
      effectOrders: List<PointData>.unmodifiable(effectOrders),
      hasServerEffects: hasServerEffects,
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
  final List<StarEffectProduct> effectProducts;
  final List<StarEffectBundle> effectBundles;
  final Set<String> ownedEffects;
  final List<PointData> effectOrders;
  final bool hasServerEffects;

  bool ownsEffect(String id) => id.isEmpty || ownedEffects.contains(id);

  PointData purchaseEffect(String effectId, int amount, String key) => {
    'op': 'buyEffect',
    'effectId': effectId,
    'amount': amount,
    'key': key,
  };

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
  static final ownedEffects = ValueNotifier<Set<String>>(<String>{});
  static int _generation = 0;
  static String? _owner;
  static int _revision = -1;
  static const _lastLookKey = 'star_shop_last_look_v1';
  static const _lastOwnerKey = 'star_shop_last_owner_v1';
  static const _lookKeyPrefix = 'star_shop_look_v1.';
  static const _lastWallPathKey = 'star_shop_last_wall_path_v1';
  static const _ownedEffectsKeyPrefix = 'star_shop_owned_effects_v1.';

  static List<int>? _parseLook(String? raw) {
    final trimmed = raw?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    final parts = trimmed.split(',');
    if (parts.length != 5) return null;
    return List<int>.unmodifiable(
      parts.map((e) => (int.tryParse(e) ?? 0).clamp(0, maxDynamicSuiteId)),
    );
  }

  static bool ownsEffect(ChatEffectSticker sticker) {
    if (sticker.isFree || sticker.id.isEmpty) return true;
    return ownedEffects.value.contains(sticker.id);
  }

  static void clear() {
    _generation++;
    _owner = null;
    _revision = -1;
    applied.value = emptyLook;
    ownedEffects.value = const <String>{};
    ShopCatalog.clear();
  }

  static void clearCachedStartup() {
    try {
      unawaited(StorageUtil.remove(_lastLookKey));
      unawaited(StorageUtil.remove(_lastOwnerKey));
      unawaited(StorageUtil.remove(_lastWallPathKey));
    } catch (_) {
      // Ignore if StorageUtil is not initialized (e.g. isolated unit tests).
    }
  }

  static int cachedStartupSuite() {
    try {
      final look = _parseLook(StorageUtil.getString(_lastLookKey));
      if (look == null) return 0;
      if (look[1] > 0) return look[1];
      if (look[0] > 0) return look[0];
      if (look[3] > 0) return look[3];
      return 0;
    } catch (_) {
      return 0;
    }
  }

  /// Hydrates the authenticated user's last confirmed 5-slot suite, dynamic
  /// catalog descriptors, owned effects, and locally installed theme packs from
  /// disk before [MyApp] renders its first frame — preventing any flash of the
  /// default theme while waiting for the network `op: 'shop'` response.
  static Future<void> restoreCachedForCurrentUser() async {
    final owner = GlobalUtil().userName?.trim() ?? '';
    if (owner.isEmpty) return;
    // Never overwrite live server-confirmed state already loaded in this session.
    if (_owner == owner && _revision >= 0) return;

    ShopCatalog.restoreCached();
    EffectPackManager.instance.restoreCachedCatalog();

    try {
      List<int>? cachedLook = _parseLook(
        StorageUtil.getString('$_lookKeyPrefix$owner'),
      );
      if (cachedLook == null) {
        final lastOwner = StorageUtil.getString(_lastOwnerKey)?.trim() ?? '';
        if (lastOwner.isEmpty || lastOwner == owner) {
          cachedLook = _parseLook(StorageUtil.getString(_lastLookKey));
        }
      }
      if (cachedLook != null && !listEquals(applied.value, cachedLook)) {
        applied.value = cachedLook;
      }
      final cachedFx =
          StorageUtil.getString('$_ownedEffectsKeyPrefix$owner') ?? '';
      if (cachedFx.isNotEmpty && ownedEffects.value.isEmpty) {
        final parsed = cachedFx
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toSet();
        if (parsed.isNotEmpty) {
          ownedEffects.value = Set<String>.unmodifiable(parsed);
        }
      }
    } catch (_) {}

    if (ShopCatalog.all.isNotEmpty) {
      await ThemePackManager.instance.hydrateLocalPacks(ShopCatalog.all);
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

  static void _persistLook(String owner, List<int> look) {
    try {
      final encoded = look.join(',');
      unawaited(StorageUtil.setString(_lastLookKey, encoded));
      if (owner.isNotEmpty) {
        unawaited(StorageUtil.setString(_lastOwnerKey, owner));
        unawaited(StorageUtil.setString('$_lookKeyPrefix$owner', encoded));
      }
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
        } else {
          unawaited(StorageUtil.remove(_lastWallPathKey));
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
    if (!setEquals(ownedEffects.value, shop.ownedEffects)) {
      ownedEffects.value = Set<String>.unmodifiable(shop.ownedEffects);
    }
    _persistLook(owner, shop.styles);
    try {
      unawaited(
        StorageUtil.setString(
          '$_ownedEffectsKeyPrefix$owner',
          shop.ownedEffects.join(','),
        ),
      );
    } catch (_) {}
  }

  static Future<void> sync() async {
    EffectPackManager.instance.restoreCachedCatalog();
    final owner = GlobalUtil().userName ?? '';
    if (owner.isEmpty || (GlobalUtil().token ?? '').isEmpty) return;
    await restoreCachedForCurrentUser();
    final generation = _generation;
    try {
      final shop = ShopSnapshot(await requestPoints({'op': 'shop'}));
      if (generation == _generation) accept(owner, shop);
    } catch (_) {
      /* Old server or offline: keep the last confirmed style for this session. */
    }
  }
}

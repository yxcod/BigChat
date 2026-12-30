import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app/theme/app_effects_controller.dart';
import '../../core/cache/app_image_cache.dart';
import '../../utils/gloabl.dart';
import '../games/game_session.dart';
import '../points/points_api.dart';
import 'shop.dart';
import 'space_theme_fx.dart';
import 'theme_pack_manager.dart';

/// Resolves a suite's wallpaper into either a locally cached Theme Pack file
/// (silently installed in the background), a cached network image, or a bundled
/// local WebP asset.
ImageProvider<Object> wallImageProvider(int suite) {
  final cachedPackWall = ThemePackManager.instance.wallpaperFile(suite);
  if (cachedPackWall != null) {
    return FileImage(cachedPackWall);
  }
  final raw = ShopCatalog.wallpaperUrlOf(suite).trim();
  if (raw.startsWith('pack://')) {
    final rest = raw.substring('pack://'.length);
    final slash = rest.indexOf('/');
    if (slash > 0) {
      final packId = rest.substring(0, slash);
      final relPath = rest.substring(slash + 1);
      final manifest = ThemePackManager.instance.manifestOf(suite);
      if (ThemePackManifest.isValidPackId(packId) &&
          ThemePackManifest.isSafeRelPath(relPath)) {
        final url = ThemePackManager.instance.buildServerFileUrl(
          packId,
          relPath,
          hash: manifest?.hash ?? '',
        );
        return AppImageCache.provider(url);
      }
    }
  }
  if (raw.startsWith('https://')) {
    return AppImageCache.provider(raw);
  }
  if (raw.startsWith('asset:')) {
    final name = raw.substring('asset:'.length).trim();
    if (RegExp(r'^bg\d+$').hasMatch(name)) {
      return AssetImage('assets/images/star_shop/$name.webp');
    }
  }
  return AssetImage(wallAsset(suite));
}

bool get _isFlutterTestEnv {
  if (kIsWeb) return false;
  try {
    return Platform.environment['FLUTTER_TEST'] == 'true';
  } catch (_) {
    return false;
  }
}

/// Ambient motion motif rendered across every themed screen and chat backdrop.
/// Future suites simply declare a [ShopSuiteSpec] with a motif to inherit full
/// app-wide styling and effects automatically.
enum ShopAmbientMotif {
  none,
  oceanBubbles,
  cosmicStars,
  sakuraPetals,
  quantumOrbit,
  silverAurora,
  summerForest,
  youthfulPrism,
}

/// Single source of truth for a global theme suite's palette, gradients,
/// dynamic aurora orbs, and ambient particle motif.
class ShopSuiteSpec {
  const ShopSuiteSpec({
    required this.id,
    required this.accentLight,
    required this.accentDark,
    required this.accentEndLight,
    required this.accentEndDark,
    required this.highlight,
    required this.lightBg,
    required this.darkBg,
    required this.deep,
    required this.mistLight,
    required this.mistDark,
    required this.orbsLight,
    required this.orbsDark,
    required this.balanceGradient,
    required this.secondaryTintLight,
    required this.secondaryTintDark,
    required this.tertiaryTintLight,
    required this.tertiaryTintDark,
    required this.ambientMotif,
    this.iconPack = 1,
    this.darkLocked = false,
    this.tagline = '',
    this.badgeLabel = '',
    this.distancePrefix = '',
    this.timeChannelTag = '',
  });

  final int id;
  final Color accentLight;
  final Color accentDark;
  final Color accentEndLight;
  final Color accentEndDark;
  final Color highlight;
  final Color lightBg;
  final Color darkBg;
  final Color deep;
  final List<Color> mistLight;
  final List<Color> mistDark;
  final List<Color> orbsLight;
  final List<Color> orbsDark;
  final List<Color> balanceGradient;
  final Color secondaryTintLight;
  final Color secondaryTintDark;
  final Color tertiaryTintLight;
  final Color tertiaryTintDark;
  final ShopAmbientMotif ambientMotif;
  final int iconPack;
  final bool darkLocked;
  final String tagline;
  final String badgeLabel;
  final String distancePrefix;
  final String timeChannelTag;

  Color accent(bool dark) => dark ? accentDark : accentLight;
  List<Color> buttonGradient(bool dark) => dark
      ? [accentDark, accentEndDark]
      : [accentLight, accentEndLight];
}

class ShopSkin extends ThemeExtension<ShopSkin> {
  const ShopSkin(this.look);
  final List<int> look;
  int get suite =>
      look.isEmpty ? 0 : look.first.clamp(0, maxDynamicSuiteId);

  ShopSuiteSpec get spec => suiteSpec(suite);

  static ShopSkin of(BuildContext c) =>
      Theme.of(c).extension<ShopSkin>() ?? const ShopSkin(emptyLook);

  static Color _hex(Object? value, Color fallback) {
    if (value is! String) return fallback;
    final cleaned = value.trim().replaceFirst('#', '');
    if (cleaned.length != 6 && cleaned.length != 8) return fallback;
    final parsed = int.tryParse(cleaned, radix: 16);
    if (parsed == null) return fallback;
    return Color(cleaned.length == 6 ? (0xFF000000 | parsed) : parsed);
  }

  static ShopAmbientMotif _parseMotif(Object? raw, ShopAmbientMotif fallback) {
    return switch (raw) {
      'oceanBubbles' => ShopAmbientMotif.oceanBubbles,
      'cosmicStars' => ShopAmbientMotif.cosmicStars,
      'sakuraPetals' => ShopAmbientMotif.sakuraPetals,
      'quantumOrbit' => ShopAmbientMotif.quantumOrbit,
      'silverAurora' => ShopAmbientMotif.silverAurora,
      'summerForest' => ShopAmbientMotif.summerForest,
      'youthfulPrism' => ShopAmbientMotif.youthfulPrism,
      'none' => ShopAmbientMotif.none,
      _ => fallback,
    };
  }

  static ShopSuiteSpec suiteSpec(int s) {
    if (s <= 0) return suites[0];
    final base = s < suites.length ? suites[s] : suites[4];
    final product = ShopCatalog.of(s);
    final theme = ShopCatalog.themeOf(s);
    if (theme == null && product == null) return base;

    final accentLight = _hex(theme?['accentLight'], base.accentLight);
    final accentDark = _hex(theme?['accentDark'], base.accentDark);
    final accentEndLight = _hex(
      theme?['accentEndLight'],
      Color.lerp(accentLight, _hex(theme?['highlight'], base.highlight), 0.35)!,
    );
    final accentEndDark = _hex(
      theme?['accentEndDark'],
      Color.lerp(accentDark, accentLight, 0.35)!,
    );
    final highlight = _hex(theme?['highlight'], base.highlight);
    final lightBg = _hex(theme?['lightBg'], base.lightBg);
    final darkBg = _hex(theme?['darkBg'], base.darkBg);
    final deep = _hex(theme?['deep'], base.deep);
    final darkLocked = theme?['darkLocked'] is bool
        ? theme!['darkLocked'] as bool
        : base.darkLocked;
    final motif = _parseMotif(theme?['motif'], base.ambientMotif);
    final iconPack = theme?['iconPack'] is int
        ? (theme!['iconPack'] as int).clamp(1, 7)
        : (s < suites.length ? s : 4);

    return ShopSuiteSpec(
      id: s,
      accentLight: accentLight,
      accentDark: accentDark,
      accentEndLight: accentEndLight,
      accentEndDark: accentEndDark,
      highlight: highlight,
      lightBg: lightBg,
      darkBg: darkBg,
      deep: deep,
      mistLight: [
        Color.lerp(lightBg, highlight, 0.25)!,
        Color.lerp(lightBg, Colors.white, 0.35)!,
      ],
      mistDark: [darkBg, Color.lerp(darkBg, accentLight, 0.25)!],
      orbsLight: [
        accentLight.withValues(alpha: 0.44),
        accentEndLight.withValues(alpha: 0.40),
        highlight.withValues(alpha: 0.44),
        accentLight.withValues(alpha: 0.32),
      ],
      orbsDark: [
        accentLight.withValues(alpha: 0.42),
        accentEndDark.withValues(alpha: 0.38),
        accentDark.withValues(alpha: 0.34),
        highlight.withValues(alpha: 0.28),
      ],
      balanceGradient: [
        Color.lerp(deep, darkBg, 0.4)!,
        accentLight,
        accentEndLight,
      ],
      secondaryTintLight: accentEndLight,
      secondaryTintDark: accentDark,
      tertiaryTintLight: Color.lerp(accentLight, deep, 0.2)!,
      tertiaryTintDark: highlight,
      ambientMotif: motif,
      iconPack: iconPack,
      darkLocked: darkLocked,
      tagline: product != null && product.tagline.isNotEmpty
          ? product.tagline
          : base.tagline,
      badgeLabel: product != null && product.badge.isNotEmpty
          ? product.badge
          : base.badgeLabel,
      distancePrefix: theme?['distancePrefix'] is String &&
              (theme!['distancePrefix'] as String).trim().isNotEmpty
          ? (theme['distancePrefix'] as String).trim()
          : base.distancePrefix,
      timeChannelTag: theme?['timeChannelTag'] is String &&
              (theme!['timeChannelTag'] as String).trim().isNotEmpty
          ? (theme['timeChannelTag'] as String).trim()
          : base.timeChannelTag,
    );
  }

  static const List<ShopSuiteSpec> suites = [
    // 0: 全信默认 · 玉璃极简
    ShopSuiteSpec(
      id: 0,
      accentLight: Color(0xFF059669),
      accentDark: Color(0xFF34D399),
      accentEndLight: Color(0xFF10B981),
      accentEndDark: Color(0xFF10B981),
      highlight: Color(0xFF69E3B7),
      lightBg: Color(0xFFF3F8F6),
      darkBg: Color(0xFF0B1210),
      deep: Color(0xFF11241D),
      mistLight: [Color(0xFFDFF9EC), Color(0xFFE0F3FE)],
      mistDark: [Color(0xFF0A1612), Color(0xFF0D242B)],
      orbsLight: [
        Color(0x8C10B981),
        Color(0x7838BDF8),
        Color(0x782DD4BF),
        Color(0x7534D399),
      ],
      orbsDark: [
        Color(0x7A10B981),
        Color(0x6B0EA5E9),
        Color(0x6614B8A6),
        Color(0x5C34D399),
      ],
      balanceGradient: [
        Color(0xFF064D42),
        Color(0xFF08795F),
        Color(0xFF17A780),
      ],
      secondaryTintLight: Color(0xFF0D9488),
      secondaryTintDark: Color(0xFF5EEAD4),
      tertiaryTintLight: Color(0xFF15803D),
      tertiaryTintDark: Color(0xFF86EFAC),
      ambientMotif: ShopAmbientMotif.none,
      tagline: '青雾流光 · 温润极简',
      badgeLabel: '默认主题',
    ),
    // 1: 浅海鲸歌
    ShopSuiteSpec(
      id: 1,
      accentLight: Color(0xFF007B8A),
      accentDark: Color(0xFF67EFE6),
      accentEndLight: Color(0xFF0EA5B7),
      accentEndDark: Color(0xFF22D3EE),
      highlight: Color(0xFF79EEE6),
      lightBg: Color(0xFFE4F8FA),
      darkBg: Color(0xFF072128),
      deep: Color(0xFF073F49),
      mistLight: [Color(0xFFCFF7FA), Color(0xFFE0F2FE)],
      mistDark: [Color(0xFF05242E), Color(0xFF0A3242)],
      orbsLight: [
        Color(0x7A06B6D4),
        Color(0x7038BDF8),
        Color(0x7A2DD4BF),
        Color(0x6679EEE6),
      ],
      orbsDark: [
        Color(0x6B0891B2),
        Color(0x5E0284C7),
        Color(0x6114B8A6),
        Color(0x5267E8F9),
      ],
      balanceGradient: [
        Color(0xFF054B5A),
        Color(0xFF007980),
        Color(0xFF1BC2C7),
      ],
      secondaryTintLight: Color(0xFF0284C7),
      secondaryTintDark: Color(0xFF7DD3FC),
      tertiaryTintLight: Color(0xFF0F766E),
      tertiaryTintDark: Color(0xFF5EEAD4),
      ambientMotif: ShopAmbientMotif.oceanBubbles,
      iconPack: 1,
      darkLocked: false,
      tagline: '潮汐青 · 珍珠气泡 · 浮光掠影',
      badgeLabel: '人气首发',
      distancePrefix: '潮汐声纳',
      timeChannelTag: '深海回声',
    ),
    // 2: 星环漫游
    ShopSuiteSpec(
      id: 2,
      accentLight: Color(0xFF6D3FD1),
      accentDark: Color(0xFFCDB2FF),
      accentEndLight: Color(0xFF9353F5),
      accentEndDark: Color(0xFF9D73F9),
      highlight: Color(0xFFD9C2FF),
      lightBg: Color(0xFFEEE8FC),
      darkBg: Color(0xFF0F122B),
      deep: Color(0xFF332059),
      mistLight: [Color(0xFFE9DDFF), Color(0xFFDBEAFE)],
      mistDark: [Color(0xFF121238), Color(0xFF281952)],
      orbsLight: [
        Color(0x6E8B5CF6),
        Color(0x666366F1),
        Color(0x61C084FC),
        Color(0x54F59E0B),
      ],
      orbsDark: [
        Color(0x707C3AED),
        Color(0x614F46E5),
        Color(0x61A855F7),
        Color(0x47FDE68A),
      ],
      balanceGradient: [
        Color(0xFF241A5E),
        Color(0xFF5634A6),
        Color(0xFF8C5CE6),
      ],
      secondaryTintLight: Color(0xFF4F46E5),
      secondaryTintDark: Color(0xFFA5B4FC),
      tertiaryTintLight: Color(0xFF9333EA),
      tertiaryTintDark: Color(0xFFE9D5FF),
      ambientMotif: ShopAmbientMotif.cosmicStars,
      iconPack: 2,
      darkLocked: true,
      tagline: '星夜紫 · 银河雪山 · 流星微光',
      badgeLabel: '暗夜限定',
      distancePrefix: '星轨坐标',
      timeChannelTag: '星河频段',
    ),
    // 3: 樱糖云梦
    ShopSuiteSpec(
      id: 3,
      accentLight: Color(0xFFC0386B),
      accentDark: Color(0xFFFFB2CE),
      accentEndLight: Color(0xFFEC5C8F),
      accentEndDark: Color(0xFFF472B6),
      highlight: Color(0xFFFFB6D1),
      lightBg: Color(0xFFFFEEF6),
      darkBg: Color(0xFF291321),
      deep: Color(0xFF572239),
      mistLight: [Color(0xFFFFDCEB), Color(0xFFFFF1E6)],
      mistDark: [Color(0xFF2E1324), Color(0xFF3F1930)],
      orbsLight: [
        Color(0x70F472B6),
        Color(0x66FB7185),
        Color(0x66FBB6CE),
        Color(0x59FDBA74),
      ],
      orbsDark: [
        Color(0x66DB2777),
        Color(0x5CE11D48),
        Color(0x5CF472B6),
        Color(0x4DFDA4AF),
      ],
      balanceGradient: [
        Color(0xFF7D2047),
        Color(0xFFB93665),
        Color(0xFFEA6A98),
      ],
      secondaryTintLight: Color(0xFFDB2777),
      secondaryTintDark: Color(0xFFF9A8D4),
      tertiaryTintLight: Color(0xFFE11D48),
      tertiaryTintDark: Color(0xFFFDA4AF),
      ambientMotif: ShopAmbientMotif.sakuraPetals,
      iconPack: 3,
      darkLocked: false,
      tagline: '蜜桃粉 · 樱花云堡 · 落樱丝带',
      badgeLabel: '浪漫甜系',
      distancePrefix: '樱风轻语',
      timeChannelTag: '落樱时光',
    ),
    // 4: 苍穹跃迁（深空量子青 · 硬核科幻）
    ShopSuiteSpec(
      id: 4,
      accentLight: Color(0xFF0284C7),
      accentDark: Color(0xFF38E8FF),
      accentEndLight: Color(0xFF06B6D4),
      accentEndDark: Color(0xFF3B82F6),
      highlight: Color(0xFFA5F3FC),
      lightBg: Color(0xFFE6F4FA),
      darkBg: Color(0xFF060D1A),
      deep: Color(0xFF052138),
      mistLight: [Color(0xFFD8F3FF), Color(0xFFE0ECFF)],
      mistDark: [Color(0xFF050E1E), Color(0xFF09223B)],
      orbsLight: [
        Color(0x7006B6D4),
        Color(0x663B82F6),
        Color(0x6638BDF8),
        Color(0x5267E8F9),
      ],
      orbsDark: [
        Color(0x6E06B6D4),
        Color(0x662563EB),
        Color(0x6138E8FF),
        Color(0x4793C5FD),
      ],
      balanceGradient: [
        Color(0xFF071B34),
        Color(0xFF0C4A6E),
        Color(0xFF06B6D4),
      ],
      secondaryTintLight: Color(0xFF2563EB),
      secondaryTintDark: Color(0xFF60A5FA),
      tertiaryTintLight: Color(0xFF0891B2),
      tertiaryTintDark: Color(0xFF67E8F9),
      ambientMotif: ShopAmbientMotif.quantumOrbit,
      iconPack: 4,
      darkLocked: true,
      tagline: '量子深空 · 轨道空间站 · 全息跃迁',
      badgeLabel: '硬核科幻',
      distancePrefix: '轨道信号',
      timeChannelTag: '轨道同步频道',
    ),
    // 5: 星海晨曦（白银星舰 · 浅色未来）
    ShopSuiteSpec(
      id: 5,
      accentLight: Color(0xFF1D63DC),
      accentDark: Color(0xFF7DD3FC),
      accentEndLight: Color(0xFF0EA5E9),
      accentEndDark: Color(0xFF38BDF8),
      highlight: Color(0xFFF59E0B),
      lightBg: Color(0xFFEDF4FA),
      darkBg: Color(0xFF0D1B2E),
      deep: Color(0xFF0F2544),
      mistLight: [Color(0xFFE6F1FC), Color(0xFFFFF6E5)],
      mistDark: [Color(0xFF0C1A2E), Color(0xFF162B47)],
      orbsLight: [
        Color(0x663B82F6),
        Color(0x6138BDF8),
        Color(0x54F59E0B),
        Color(0x5993C5FD),
      ],
      orbsDark: [
        Color(0x612563EB),
        Color(0x590EA5E9),
        Color(0x47FBBF24),
        Color(0x4D7DD3FC),
      ],
      balanceGradient: [
        Color(0xFF13387A),
        Color(0xFF1D63DC),
        Color(0xFF38BDF8),
      ],
      secondaryTintLight: Color(0xFF0284C7),
      secondaryTintDark: Color(0xFF7DD3FC),
      tertiaryTintLight: Color(0xFFD97706),
      tertiaryTintDark: Color(0xFFFCD34D),
      ambientMotif: ShopAmbientMotif.silverAurora,
      iconPack: 5,
      darkLocked: false,
      tagline: '白银星舰 · 太阳帆晨曦 · 明快未来',
      badgeLabel: '白银未来',
      distancePrefix: '星舰航标',
      timeChannelTag: '晨曦跃迁频道',
    ),
    // 6: 夏森幽语（静谧夏日森林 · 治愈森绿）
    ShopSuiteSpec(
      id: 6,
      accentLight: Color(0xFF15803D),
      accentDark: Color(0xFF6EE7B7),
      accentEndLight: Color(0xFF10B981),
      accentEndDark: Color(0xFF34D399),
      highlight: Color(0xFFBEF264),
      lightBg: Color(0xFFECFDF3),
      darkBg: Color(0xFF081C12),
      deep: Color(0xFF0E3522),
      mistLight: [Color(0xFFD8FAE6), Color(0xFFF0FDF0)],
      mistDark: [Color(0xFF071A11), Color(0xFF0F2E1E)],
      orbsLight: [
        Color(0x7016A34A),
        Color(0x6610B981),
        Color(0x66BEF264),
        Color(0x5486EFAC),
      ],
      orbsDark: [
        Color(0x6615803D),
        Color(0x5C059669),
        Color(0x4DA3E635),
        Color(0x526EE7B7),
      ],
      balanceGradient: [
        Color(0xFF0E3A23),
        Color(0xFF15803D),
        Color(0xFF22C55E),
      ],
      secondaryTintLight: Color(0xFF0D9488),
      secondaryTintDark: Color(0xFF5EEAD4),
      tertiaryTintLight: Color(0xFF65A30D),
      tertiaryTintDark: Color(0xFFBEF264),
      ambientMotif: ShopAmbientMotif.summerForest,
      iconPack: 6,
      darkLocked: false,
      tagline: '盛夏绿林 · 丁达尔光束 · 萤火清溪',
      badgeLabel: '森系治愈',
      distancePrefix: '林间萤息',
      timeChannelTag: '夏木清风',
    ),
    // 7: 初夏绮梦（青春少女 · 晴空蓝×丁香紫×珍珠粉×晨金）
    ShopSuiteSpec(
      id: 7,
      accentLight: Color(0xFFD9468F),
      accentDark: Color(0xFFF9A8D4),
      accentEndLight: Color(0xFF7C3AED),
      accentEndDark: Color(0xFFC4B5FD),
      highlight: Color(0xFFFDE68A),
      lightBg: Color(0xFFF5F3FF),
      darkBg: Color(0xFF1A1228),
      deep: Color(0xFF3F1D52),
      mistLight: [Color(0xFFE0F2FE), Color(0xFFF5E8FF)],
      mistDark: [Color(0xFF19132D), Color(0xFF2E1A42)],
      orbsLight: [
        Color(0x667DD3FC),
        Color(0x66C084FC),
        Color(0x5CF9A8D4),
        Color(0x54FDE68A),
      ],
      orbsDark: [
        Color(0x5C38BDF8),
        Color(0x5C9333EA),
        Color(0x52F472B6),
        Color(0x47FDE68A),
      ],
      balanceGradient: [
        Color(0xFF5B21B6),
        Color(0xFFD9468F),
        Color(0xFF38BDF8),
      ],
      secondaryTintLight: Color(0xFF7C3AED),
      secondaryTintDark: Color(0xFFC4B5FD),
      tertiaryTintLight: Color(0xFF0284C7),
      tertiaryTintDark: Color(0xFF7DD3FC),
      ambientMotif: ShopAmbientMotif.youthfulPrism,
      iconPack: 7,
      darkLocked: false,
      tagline: '晴空少女 · 星冠蕾丝 · 蝶舞星纱',
      badgeLabel: '青春少女',
      distancePrefix: '绮梦蝶讯',
      timeChannelTag: '初夏花信',
    ),
  ];

  // Backward-compatible static color arrays derived from [suites].
  static const accents = [
    Color(0xFF207553),
    Color(0xFF007B8A),
    Color(0xFF6D3FD1),
    Color(0xFFC0386B),
    Color(0xFF0284C7),
    Color(0xFF1D63DC),
    Color(0xFF15803D),
    Color(0xFFD9468F),
  ];
  static const highlights = [
    Color(0xFF69E3B7),
    Color(0xFF79EEE6),
    Color(0xFFD9C2FF),
    Color(0xFFFFB6D1),
    Color(0xFF38E8FF),
    Color(0xFFF59E0B),
    Color(0xFFBEF264),
    Color(0xFFFDE68A),
  ];
  static const lightBg = [
    Color(0xFFF3F8F6),
    Color(0xFFE4F8FA),
    Color(0xFFEEE8FC),
    Color(0xFFFFEEF6),
    Color(0xFFE6F4FA),
    Color(0xFFEDF4FA),
    Color(0xFFECFDF3),
    Color(0xFFFDF2F8),
  ];
  static const darkBg = [
    Color(0xFF0B1210),
    Color(0xFF072128),
    Color(0xFF0F122B),
    Color(0xFF291321),
    Color(0xFF060D1A),
    Color(0xFF0D1B2E),
    Color(0xFF081C12),
    Color(0xFF1E1024),
  ];
  static const deep = [
    Color(0xFF19362C),
    Color(0xFF073F49),
    Color(0xFF332059),
    Color(0xFF572239),
    Color(0xFF052138),
    Color(0xFF0F2544),
  ];

  Color accent(bool dark) => spec.accent(dark);

  ThemeData apply(ThemeData base) {
    if (suite == 0 && look.every((n) => n == 0)) return base;
    final themed = base.copyWith(
      extensions: [
        ...base.extensions.values.where((e) => e is! ShopSkin),
        this,
      ],
    );
    if (suite == 0) return themed;
    final dark = base.brightness == Brightness.dark;
    final s = spec;
    final primary = s.accent(dark);
    final bg = dark ? s.darkBg : s.lightBg;
    final surface = Color.lerp(bg, Colors.white, dark ? .075 : .80)!;
    final text = dark ? const Color(0xFFF8F7FF) : s.deep;
    final muted = Color.lerp(text, surface, .30)!;
    final scheme =
        ColorScheme.fromSeed(
          seedColor: s.accentLight,
          brightness: base.brightness,
        ).copyWith(
          error: base.colorScheme.error,
          primary: primary,
          secondary: dark ? s.secondaryTintDark : s.secondaryTintLight,
          onPrimary: dark ? s.deep : Colors.white,
          surface: surface,
          onSurface: text,
          onSurfaceVariant: muted,
        );
    return themed.copyWith(
      colorScheme: scheme,
      primaryColor: primary,
      scaffoldBackgroundColor: bg,
      textTheme: base.textTheme.apply(bodyColor: text, displayColor: text),
      dividerColor: Color.lerp(bg, text, .12),
      cardColor: surface,
      canvasColor: surface,
      dialogTheme: base.dialogTheme.copyWith(backgroundColor: surface),
      bottomNavigationBarTheme: base.bottomNavigationBarTheme.copyWith(
        backgroundColor: surface,
        selectedItemColor: primary,
        unselectedItemColor: muted,
      ),
      inputDecorationTheme: base.inputDecorationTheme.copyWith(
        fillColor: Color.alphaBlend(primary.withValues(alpha: .08), surface),
        hintStyle: TextStyle(color: muted),
      ),
      appBarTheme: base.appBarTheme.copyWith(
        backgroundColor: surface,
        foregroundColor: text,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: s.accentLight,
          foregroundColor: Colors.white,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: dark ? s.deep : Colors.white,
        ),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: primary,
        selectionHandleColor: primary,
        selectionColor: primary.withValues(alpha: .25),
      ),
    );
  }

  @override
  ShopSkin copyWith({List<int>? look}) => ShopSkin(look ?? this.look);
  @override
  ShopSkin lerp(ShopSkin? other, double t) => t < .5 ? this : other ?? this;
}

/// Delicate themed ambient particle layer (ocean bubbles, twinkling starfield
/// & shooting stars, drifting sakura petals) rendered across themed pages and
/// chat rooms. Respects reduce-motion, AppEffectsController, and test safety.
class ShopSuiteAmbientLayer extends StatefulWidget {
  const ShopSuiteAmbientLayer({
    super.key,
    required this.suite,
    this.intensity = 1.0,
    this.animateInTests = false,
  });

  final int suite;
  final double intensity;
  final bool animateInTests;

  @override
  State<ShopSuiteAmbientLayer> createState() => _ShopSuiteAmbientLayerState();
}

class _ShopSuiteAmbientLayerState extends State<ShopSuiteAmbientLayer>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _controller;
  bool _resumed = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppEffectsController.instance.addListener(_onEffectsChanged);
    ThemePackManager.instance.revision.addListener(_onEffectsChanged);
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 11000),
    );
  }

  void _onEffectsChanged() {
    if (!mounted) return;
    _sync();
    setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant ShopSuiteAmbientLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.suite != widget.suite ||
        oldWidget.animateInTests != widget.animateInTests) {
      _sync();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final next = state == AppLifecycleState.resumed;
    if (next != _resumed) {
      _resumed = next;
      _sync();
    }
  }

  void _sync() {
    final motif = ShopSkin.suiteSpec(widget.suite).ambientMotif;
    final fx = ThemePackManager.instance.fxOf(widget.suite);
    final hasMotion =
        motif != ShopAmbientMotif.none || (fx?.hasAmbient ?? false);
    final run =
        hasMotion &&
        _resumed &&
        AppEffectsController.instance.enabled &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled &&
        (widget.animateInTests || !_isFlutterTestEnv);
    if (run) {
      if (!_controller.isAnimating) _controller.repeat();
    } else if (_controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    ThemePackManager.instance.revision.removeListener(_onEffectsChanged);
    AppEffectsController.instance.removeListener(_onEffectsChanged);
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final motif = ShopSkin.suiteSpec(widget.suite).ambientMotif;
    final fx = ThemePackManager.instance.fxOf(widget.suite);
    if ((motif == ShopAmbientMotif.none && !(fx?.hasAmbient ?? false)) ||
        !AppEffectsController.instance.enabled ||
        MediaQuery.disableAnimationsOf(context)) {
      return const SizedBox.shrink();
    }
    return IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (_, _) => CustomPaint(
            painter: _AmbientMotifPainter(
              suite: widget.suite,
              motif: motif,
              fx: fx,
              progress: _controller.value,
              intensity: widget.intensity,
            ),
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
  }
}

class _AmbientMotifPainter extends CustomPainter {
  const _AmbientMotifPainter({
    required this.suite,
    required this.motif,
    required this.fx,
    required this.progress,
    required this.intensity,
  });

  final int suite;
  final ShopAmbientMotif motif;
  final ThemePackFx? fx;
  final double progress;
  final double intensity;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || intensity <= 0) return;
    final t = progress * 2 * math.pi;
    final alphaScale = intensity.clamp(0.0, 1.0);

    if (fx != null && fx!.hasAmbient) {
      _paintDeclarativeFx(canvas, size, t, alphaScale, fx!);
      return;
    }

    switch (motif) {
      case ShopAmbientMotif.none:
        return;
      case ShopAmbientMotif.oceanBubbles:
        _paintOceanBubbles(canvas, size, t, alphaScale);
      case ShopAmbientMotif.cosmicStars:
        _paintCosmicStars(canvas, size, t, alphaScale);
      case ShopAmbientMotif.sakuraPetals:
        _paintSakuraPetals(canvas, size, t, alphaScale);
      case ShopAmbientMotif.quantumOrbit:
        _paintQuantumOrbit(canvas, size, t, alphaScale);
      case ShopAmbientMotif.silverAurora:
        _paintSilverAurora(canvas, size, t, alphaScale);
      case ShopAmbientMotif.summerForest:
        _paintSummerForest(canvas, size, t, alphaScale);
      case ShopAmbientMotif.youthfulPrism:
        _paintYouthfulPrism(canvas, size, t, alphaScale);
    }
  }

  void _paintOceanBubbles(Canvas canvas, Size size, double t, double a) {
    // Gentle caustic sheen bands near top surface.
    final rayPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          const Color(0xFFFFFFFF).withValues(alpha: 0.16 * a),
          const Color(0xFF79EEE6).withValues(alpha: 0.04 * a),
          Colors.transparent,
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height * 0.45));
    for (int i = 0; i < 3; i++) {
      final sway = math.sin(t + i * 2.1) * 18;
      final bx = size.width * (0.18 + i * 0.30) + sway;
      final ray = Path()
        ..moveTo(bx - 16, 0)
        ..lineTo(bx + 26, 0)
        ..lineTo(bx + 76, size.height * 0.42)
        ..lineTo(bx - 28, size.height * 0.42)
        ..close();
      canvas.drawPath(ray, rayPaint);
    }

    // Rising pearlescent bubbles with specular highlights.
    const count = 18;
    for (int i = 0; i < count; i++) {
      final seed = (i * 0.6180339887) % 1.0;
      final speed = 1 + (i % 3);
      final cycle = (progress * speed + seed) % 1.0;
      final y = size.height * (1.06 - cycle * 1.14);
      final x =
          size.width * ((i * 0.173 + 0.07) % 0.92 + 0.04) +
          math.sin(t * 2 + i * 1.3) * (8 + (i % 4) * 3);
      final radius = 3.0 + (i % 5) * 2.1;
      final edgeFade = math.sin(cycle * math.pi).clamp(0.0, 1.0);
      final op = edgeFade * 0.52 * a;
      if (op <= 0.01) continue;

      canvas.drawCircle(
        Offset(x, y),
        radius,
        Paint()
          ..color = const Color(0xFFCFFAFE).withValues(alpha: op * 0.32)
          ..style = PaintingStyle.fill,
      );
      canvas.drawCircle(
        Offset(x, y),
        radius,
        Paint()
          ..color = const Color(0xFFE0FFFF).withValues(alpha: op * 0.88)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.15,
      );
      canvas.drawCircle(
        Offset(x - radius * 0.32, y - radius * 0.32),
        radius * 0.26,
        Paint()..color = Colors.white.withValues(alpha: op * 0.95),
      );
    }
  }

  void _paintCosmicStars(Canvas canvas, Size size, double t, double a) {
    // Twinkling 4-point starlight dust across the deep sky.
    const count = 24;
    for (int i = 0; i < count; i++) {
      final x = size.width * ((i * 0.271 + 0.05) % 0.92 + 0.04);
      final y = size.height * ((i * 0.193 + 0.04) % 0.88 + 0.04);
      final pulse = 0.32 + 0.68 * (0.5 + 0.5 * math.sin(t * (1 + i % 3) + i));
      final r = (i % 4 == 0 ? 5.2 : 2.8) * (0.75 + 0.35 * pulse);
      final col = i % 3 == 0
          ? const Color(0xFFFDE68A)
          : i % 3 == 1
          ? const Color(0xFFE9D5FF)
          : Colors.white;
      final op = pulse * 0.72 * a;

      if (i % 3 == 0) {
        _drawFourPointStar(
          canvas,
          Offset(x, y),
          r,
          Paint()..color = col.withValues(alpha: op),
        );
      } else {
        canvas.drawCircle(
          Offset(x, y),
          r * 0.55,
          Paint()..color = col.withValues(alpha: op),
        );
      }
    }

    // Two periodic golden shooting stars gliding softly across upper sky.
    for (int m = 0; m < 2; m++) {
      final phase = (progress * 2 + m * 0.5) % 1.0;
      if (phase > 0.34) continue;
      final p = phase / 0.34;
      final fade = math.sin(p * math.pi);
      final sx = size.width * (0.15 + m * 0.36) + size.width * 0.42 * p;
      final sy = size.height * (0.07 + m * 0.14) + size.height * 0.18 * p;
      final tail = Offset(sx - 56, sy - 26);
      final head = Offset(sx, sy);
      canvas.drawLine(
        tail,
        head,
        Paint()
          ..shader = LinearGradient(
            colors: [
              Colors.transparent,
              const Color(0xFFFDE68A).withValues(alpha: 0.72 * fade * a),
            ],
          ).createShader(Rect.fromPoints(tail, head))
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.round,
      );
      _drawFourPointStar(
        canvas,
        head,
        4.2 * fade,
        Paint()..color = Colors.white.withValues(alpha: 0.9 * fade * a),
      );
    }
  }

  void _paintSakuraPetals(Canvas canvas, Size size, double t, double a) {
    const count = 16;
    for (int i = 0; i < count; i++) {
      final seed = (i * 0.381966) % 1.0;
      final speed = 1 + (i % 2);
      final cycle = (progress * speed + seed) % 1.0;
      final y = size.height * (-0.06 + cycle * 1.12);
      final drift = math.sin(t * 2 + i * 1.7) * 26 + cycle * 24;
      final x = ((size.width * ((i * 0.217 + 0.08) % 0.94)) + drift) %
          (size.width + 20);
      final edgeFade = math.sin(cycle * math.pi).clamp(0.0, 1.0);
      final op = edgeFade * 0.68 * a;
      if (op <= 0.01) continue;

      final scale = 0.75 + (i % 4) * 0.22;
      final rot = t * (i.isEven ? 1.5 : -1.2) + i * 0.9;
      final color = i % 3 == 0
          ? const Color(0xFFFFC1DA)
          : i % 3 == 1
          ? const Color(0xFFFFDFEC)
          : const Color(0xFFFF9EC4);

      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(rot);
      canvas.scale(scale);
      _drawSakuraPetal(canvas, Paint()..color = color.withValues(alpha: op));
      canvas.restore();
    }
  }

  void _paintQuantumOrbit(Canvas canvas, Size size, double t, double a) {
    // Slow holographic scanner band drifting vertically across the viewport.
    final scanY = size.height * ((progress * 1.0) % 1.0);
    final bandRect = Rect.fromLTWH(0, scanY - 48, size.width, 96);
    canvas.drawRect(
      bandRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.transparent,
            const Color(0xFF38E8FF).withValues(alpha: 0.12 * a),
            Colors.transparent,
          ],
        ).createShader(bandRect),
    );

    // Subtle orbital wireframe arc near upper right.
    canvas.save();
    canvas.translate(size.width * 0.78, size.height * 0.22);
    canvas.rotate(-0.35 + math.sin(t) * 0.04);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: size.width * 0.85, height: 84),
      Paint()
        ..color = const Color(0xFF38E8FF).withValues(alpha: 0.16 * a)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
    canvas.restore();

    // Floating quantum cyan & ice-blue prism particles.
    const count = 20;
    for (int i = 0; i < count; i++) {
      final seed = (i * 0.531) % 1.0;
      final cycle = (progress * (1 + i % 2) + seed) % 1.0;
      final y = size.height * (1.04 - cycle * 1.08);
      final x =
          size.width * ((i * 0.197 + 0.06) % 0.90 + 0.05) +
          math.sin(t * 2 + i) * 10;
      final op = math.sin(cycle * math.pi).clamp(0.0, 1.0) * 0.72 * a;
      if (op <= 0.01) continue;
      final col = i % 3 == 0
          ? const Color(0xFF38E8FF)
          : i % 3 == 1
          ? const Color(0xFFA5F3FC)
          : const Color(0xFF60A5FA);
      final r = i % 4 == 0 ? 3.8 : 2.1;
      if (i % 3 == 0) {
        final d = Path()
          ..moveTo(x, y - r)
          ..lineTo(x + r * 0.75, y)
          ..lineTo(x, y + r)
          ..lineTo(x - r * 0.75, y)
          ..close();
        canvas.drawPath(d, Paint()..color = col.withValues(alpha: op));
      } else {
        canvas.drawCircle(
          Offset(x, y),
          r * 0.75,
          Paint()..color = col.withValues(alpha: op),
        );
      }
    }
  }

  void _paintSilverAurora(Canvas canvas, Size size, double t, double a) {
    // Soft feathered morning space rays (top-to-bottom fade so edges never cut off).
    final rayPaint = Paint()
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14)
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        stops: const [0.0, 0.42, 0.84, 1.0],
        colors: [
          const Color(0xFFFFF4D1).withValues(alpha: 0.16 * a),
          const Color(0xFF93C5FD).withValues(alpha: 0.06 * a),
          const Color(0xFF93C5FD).withValues(alpha: 0.01 * a),
          Colors.transparent,
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height * 0.56));
    for (int i = 0; i < 2; i++) {
      final shift = math.sin(t + i * 1.9) * 20;
      final rx = size.width * (0.55 + i * 0.28) + shift;
      final path = Path()
        ..moveTo(rx, -12)
        ..lineTo(rx + 64, -12)
        ..lineTo(rx - 90, size.height * 0.54)
        ..lineTo(rx - 140, size.height * 0.54)
        ..close();
      canvas.drawPath(path, rayPaint);
    }

    // Fine silver-gold orbital halo & drifting stardust.
    canvas.save();
    canvas.translate(size.width * 0.24, size.height * 0.30);
    canvas.rotate(0.28 + math.cos(t) * 0.04);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: size.width * 0.78, height: 76),
      Paint()
        ..color = const Color(0xFF38BDF8).withValues(alpha: 0.16 * a)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
    canvas.restore();

    const count = 18;
    for (int i = 0; i < count; i++) {
      final seed = (i * 0.417) % 1.0;
      final cycle = (progress + seed) % 1.0;
      final x =
          size.width * ((i * 0.213 + 0.06) % 0.90 + 0.05) +
          math.cos(t * 2 + i) * 14;
      final y = size.height * (0.95 - cycle * 0.92);
      final op = math.sin(cycle * math.pi).clamp(0.0, 1.0) * 0.65 * a;
      if (op <= 0.01) continue;
      final col = i % 3 == 0
          ? const Color(0xFFF59E0B)
          : i % 3 == 1
          ? const Color(0xFF3B82F6)
          : Colors.white;
      if (i % 4 == 0) {
        _drawFourPointStar(
          canvas,
          Offset(x, y),
          4.2,
          Paint()..color = col.withValues(alpha: op),
        );
      } else {
        canvas.drawCircle(
          Offset(x, y),
          2.0 + (i % 3) * 0.6,
          Paint()..color = col.withValues(alpha: op),
        );
      }
    }
  }

  void _paintSummerForest(Canvas canvas, Size size, double t, double a) {
    // Soft feathered Tyndall sunbeams that never haze or leave hard edges.
    final rayPaint = Paint()
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16)
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        stops: const [0.0, 0.42, 0.84, 1.0],
        colors: [
          const Color(0xFFFEF9C3).withValues(alpha: 0.14 * a),
          const Color(0xFF86EFAC).withValues(alpha: 0.05 * a),
          const Color(0xFF86EFAC).withValues(alpha: 0.01 * a),
          Colors.transparent,
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height * 0.60));
    for (int i = 0; i < 3; i++) {
      final sway = math.sin(t + i * 1.8) * 16;
      final rx = size.width * (0.28 + i * 0.26) + sway;
      final beam = Path()
        ..moveTo(rx, -12)
        ..lineTo(rx + 46, -12)
        ..lineTo(rx - 70, size.height * 0.58)
        ..lineTo(rx - 120, size.height * 0.58)
        ..close();
      canvas.drawPath(beam, rayPaint);
    }

    // Gently drifting translucent emerald forest leaves.
    for (int i = 0; i < 10; i++) {
      final seed = (i * 0.437) % 1.0;
      final cycle = (progress + seed) % 1.0;
      final y = size.height * (-0.05 + cycle * 1.10);
      final x =
          size.width * ((i * 0.237 + 0.06) % 0.90 + 0.04) +
          math.sin(t * 1.6 + i * 1.4) * 24;
      final op = math.sin(cycle * math.pi).clamp(0.0, 1.0) * 0.58 * a;
      if (op <= 0.01) continue;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(math.sin(t + i) * 0.8 + i * 0.6);
      canvas.scale(0.8 + (i % 3) * 0.2);
      _drawForestLeaf(
        canvas,
        Paint()
          ..color = (i.isEven
                  ? const Color(0xFF4ADE80)
                  : const Color(0xFFBEF264))
              .withValues(alpha: op),
      );
      canvas.restore();
    }

    // Softly glowing summer fireflies drifting peacefully.
    for (int i = 0; i < 14; i++) {
      final x =
          size.width * ((i * 0.211 + 0.07) % 0.88 + 0.06) +
          math.cos(t + i * 1.3) * 16;
      final y =
          size.height * ((i * 0.173 + 0.15) % 0.78 + 0.12) +
          math.sin(t * 1.5 + i * 0.9) * 12;
      final pulse = 0.25 + 0.75 * (0.5 + 0.5 * math.sin(t * 2 + i * 1.7));
      final op = pulse * 0.75 * a;
      canvas.drawCircle(
        Offset(x, y),
        6.5,
        Paint()
          ..color = const Color(0xFFBEF264).withValues(alpha: op * 0.28)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
      canvas.drawCircle(
        Offset(x, y),
        2.1,
        Paint()..color = const Color(0xFFFEF9C3).withValues(alpha: op),
      );
    }
  }

  void _paintYouthfulPrism(Canvas canvas, Size size, double t, double a) {
    // Iridescent soap bubbles floating upward with sky-blue / lilac / pearl sheen.
    for (int i = 0; i < 10; i++) {
      final seed = (i * 0.517) % 1.0;
      final cycle = (progress + seed) % 1.0;
      final y = size.height * (1.04 - cycle * 1.08);
      final x =
          size.width * ((i * 0.223 + 0.08) % 0.86 + 0.06) +
          math.sin(t * 1.8 + i) * 14;
      final r = 4.2 + (i % 4) * 2.2;
      final op = math.sin(cycle * math.pi).clamp(0.0, 1.0) * 0.54 * a;
      if (op <= 0.01) continue;
      final tint = i % 3 == 0
          ? const Color(0xFF7DD3FC)
          : i % 3 == 1
          ? const Color(0xFFD8B4FE)
          : const Color(0xFFF9A8D4);
      canvas.drawCircle(
        Offset(x, y),
        r,
        Paint()..color = tint.withValues(alpha: op * 0.24),
      );
      canvas.drawCircle(
        Offset(x, y),
        r,
        Paint()
          ..color = (i.isEven ? const Color(0xFFE0F2FE) : const Color(0xFFFDE68A))
              .withValues(alpha: op * 0.80)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0,
      );
      canvas.drawCircle(
        Offset(x - r * 0.3, y - r * 0.3),
        r * 0.25,
        Paint()..color = Colors.white.withValues(alpha: op * 0.92),
      );
    }

    // Translucent fluttering crystal butterflies in sky-blue, lilac & rose.
    for (int i = 0; i < 6; i++) {
      final seed = (i * 0.37) % 1.0;
      final cycle = (progress * 0.9 + seed) % 1.0;
      final x =
          size.width * ((i * 0.29 + 0.10) % 0.82 + 0.08) +
          math.sin(t * 2 + i * 1.9) * 22;
      final y = size.height * (0.92 - cycle * 0.86);
      final op = math.sin(cycle * math.pi).clamp(0.0, 1.0) * 0.70 * a;
      if (op <= 0.01) continue;
      final flap = 0.55 + 0.45 * math.cos(t * 6 + i * 2.1).abs();
      final wingCol = i % 3 == 0
          ? const Color(0xFF7DD3FC)
          : i % 3 == 1
          ? const Color(0xFFC084FC)
          : const Color(0xFFF472B6);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(math.sin(t + i) * 0.32);
      canvas.scale(flap, 1.0);
      _drawMiniButterfly(
        canvas,
        5.8 + (i % 2) * 1.8,
        wingCol.withValues(alpha: op),
        const Color(0xFFFFFBEB).withValues(alpha: op * 0.92),
      );
      canvas.restore();
    }

    // Soft floating pastel maiden hearts.
    for (int i = 0; i < 5; i++) {
      final seed = (i * 0.43 + 0.12) % 1.0;
      final cycle = (progress * 0.75 + seed) % 1.0;
      final x =
          size.width * ((i * 0.19 + 0.11) % 0.80 + 0.08) +
          math.cos(t * 1.6 + i * 1.4) * 14;
      final y = size.height * (0.96 - cycle * 0.88);
      final op = math.sin(cycle * math.pi).clamp(0.0, 1.0) * 0.46 * a;
      if (op <= 0.01) continue;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(math.sin(t + i) * 0.22);
      _drawMiniHeart(
        canvas,
        3.8 + (i % 2) * 1.2,
        (i.isEven ? const Color(0xFFF472B6) : const Color(0xFFC084FC))
            .withValues(alpha: op),
      );
      canvas.restore();
    }

    // Morning champagne-gold starlight dust.
    for (int i = 0; i < 10; i++) {
      final x = size.width * ((i * 0.279 + 0.05) % 0.90 + 0.05);
      final y = size.height * ((i * 0.197 + 0.06) % 0.85 + 0.05);
      final pulse = 0.3 + 0.7 * (0.5 + 0.5 * math.sin(t * 2 + i * 1.5));
      _drawFourPointStar(
        canvas,
        Offset(x, y),
        3.5 + (i % 2) * 1.4,
        Paint()..color = const Color(0xFFFDE68A).withValues(alpha: pulse * 0.68 * a),
      );
    }
  }

  void _paintDeclarativeFx(
    Canvas canvas,
    Size size,
    double t,
    double a,
    ThemePackFx recipe,
  ) {
    final rays = recipe.rays;
    if (rays != null) {
      final fromLeft = rays.angle == 'topLeft';
      final rayOpacity = (rays.opacity * 0.68).clamp(0.02, 0.22);
      final rayPaint = Paint()
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16)
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0.0, 0.42, 0.84, 1.0],
          colors: [
            rays.color1.withValues(alpha: rayOpacity * a),
            rays.color2.withValues(alpha: rayOpacity * 0.36 * a),
            rays.color2.withValues(alpha: rayOpacity * 0.08 * a),
            Colors.transparent,
          ],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height * 0.62));
      for (int i = 0; i < rays.count; i++) {
        final sway = math.sin(t + i * 1.45) * 18;
        final frac = rays.count == 1
            ? 0.5
            : (0.18 + (i / (rays.count - 1)) * 0.64);
        final rx = size.width * frac + sway;
        final dx = fromLeft ? 105.0 : -105.0;
        final p = Path()
          ..moveTo(rx, -14)
          ..lineTo(rx + 56, -14)
          ..lineTo(rx + dx + 20, size.height * 0.60)
          ..lineTo(rx + dx - 38, size.height * 0.60)
          ..close();
        canvas.drawPath(p, rayPaint);
      }
    }

    for (int eIdx = 0; eIdx < recipe.emitters.length; eIdx++) {
      final em = recipe.emitters[eIdx];
      final spriteImg = em.sprite.isNotEmpty
          ? ThemePackManager.instance.spriteImage(suite, em.sprite)
          : null;
      for (int i = 0; i < em.count; i++) {
        final seed = ((i + 1) * 0.371 + eIdx * 0.193) % 1.0;
        final cycle = (progress + seed) % 1.0;
        final baseFrac = ((i * 0.271 + eIdx * 0.13 + 0.06) % 0.88) + 0.06;
        final sz =
            em.sizeMin + ((i * 37) % 100) / 100.0 * (em.sizeMax - em.sizeMin);
        final col = em.colors[i % em.colors.length];

        late double x;
        late double y;
        late double op;
        double rot = 0;
        switch (em.kind) {
          case 'fall':
            x = size.width * baseFrac + math.sin(t * 1.6 + i * 1.3) * em.sway;
            y = -18 + (size.height + 36) * cycle;
            op = math.sin(cycle * math.pi).clamp(0.0, 1.0) * em.opacity * a;
            rot = t * (i.isEven ? 1.1 : -0.9) + i;
          case 'rise':
            x = size.width * baseFrac + math.cos(t * 1.5 + i) * em.sway;
            y = size.height + 16 - (size.height + 32) * cycle;
            op = math.sin(cycle * math.pi).clamp(0.0, 1.0) * em.opacity * a;
            rot = math.sin(t + i) * 0.4;
          case 'flutter':
            x = size.width * baseFrac + math.sin(t * 2.1 + i * 1.7) * em.sway;
            y =
                size.height * (0.90 - cycle * 0.78) +
                math.cos(t * 2.4 + i) * 14;
            op = math.sin(cycle * math.pi).clamp(0.0, 1.0) * em.opacity * a;
            rot = math.sin(t * 2.4 + i) * 0.35;
          case 'orbit':
            final ang = t + seed * math.pi * 2;
            final rx = size.width * (0.22 + (i % 4) * 0.08);
            final ry = size.height * (0.14 + (i % 3) * 0.06);
            x = size.width * 0.5 + math.cos(ang) * rx;
            y = size.height * 0.36 + math.sin(ang) * ry;
            op =
                (0.35 + 0.65 * (0.5 + 0.5 * math.sin(t * 2 + i))) *
                em.opacity *
                a;
            rot = ang;
          default: // 'float'
            x = size.width * baseFrac + math.sin(t + i * 1.4) * em.sway;
            y =
                size.height * (((i * 0.313 + 0.08) % 0.84) + 0.06) +
                math.cos(t * 1.3 + i) * (em.sway * 0.7);
            final pulse =
                0.28 + 0.72 * (0.5 + 0.5 * math.sin(t * 2.4 + i * 1.9));
            op = pulse * em.opacity * a;
            rot = math.sin(t + i) * 0.3;
        }
        if (op <= 0.01) continue;

        canvas.save();
        canvas.translate(x, y);
        canvas.rotate(rot);
        if (spriteImg != null) {
          final dst = Rect.fromCenter(
            center: Offset.zero,
            width: sz * 2.4,
            height: sz * 2.4,
          );
          final src = Rect.fromLTWH(
            0,
            0,
            spriteImg.width.toDouble(),
            spriteImg.height.toDouble(),
          );
          canvas.drawImageRect(
            spriteImg,
            src,
            dst,
            Paint()..color = Colors.white.withValues(alpha: op.clamp(0.0, 1.0)),
          );
        } else {
          _drawDeclarativeShape(canvas, em.shape, sz, col, op);
        }
        canvas.restore();
      }
    }
  }

  void _drawDeclarativeShape(
    Canvas canvas,
    String shape,
    double sz,
    Color col,
    double op,
  ) {
    final c = col.withValues(alpha: op.clamp(0.0, 1.0));
    switch (shape) {
      case 'leaf':
        canvas.scale(sz / 7.0);
        _drawForestLeaf(canvas, Paint()..color = c);
      case 'petal':
        canvas.scale(sz / 6.5);
        _drawSakuraPetal(canvas, Paint()..color = c);
      case 'butterfly':
        _drawMiniButterfly(
          canvas,
          sz,
          c,
          Colors.white.withValues(alpha: (op * 0.75).clamp(0.0, 1.0)),
        );
      case 'star':
        _drawFourPointStar(canvas, Offset.zero, sz, Paint()..color = c);
      case 'bubble':
        canvas.drawCircle(
          Offset.zero,
          sz,
          Paint()..color = col.withValues(alpha: (op * 0.25).clamp(0.0, 1.0)),
        );
        canvas.drawCircle(
          Offset.zero,
          sz,
          Paint()
            ..color = c
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.15,
        );
        canvas.drawCircle(
          Offset(-sz * 0.32, -sz * 0.32),
          sz * 0.24,
          Paint()
            ..color = Colors.white.withValues(alpha: (op * 0.9).clamp(0.0, 1.0)),
        );
      case 'diamond':
        final d = Path()
          ..moveTo(0, -sz)
          ..lineTo(sz * 0.62, 0)
          ..lineTo(0, sz)
          ..lineTo(-sz * 0.62, 0)
          ..close();
        canvas.drawPath(d, Paint()..color = c);
      case 'snow':
        final sp = Paint()
          ..color = c
          ..strokeWidth = 1.2
          ..strokeCap = StrokeCap.round;
        for (int k = 0; k < 3; k++) {
          final a = k * math.pi / 3;
          canvas.drawLine(
            Offset(math.cos(a) * -sz, math.sin(a) * -sz),
            Offset(math.cos(a) * sz, math.sin(a) * sz),
            sp,
          );
        }
      case 'heart':
        final h = Path()
          ..moveTo(0, sz * 0.85)
          ..cubicTo(-sz * 1.1, sz * 0.15, -sz * 0.95, -sz * 0.75, 0, -sz * 0.25)
          ..cubicTo(sz * 0.95, -sz * 0.75, sz * 1.1, sz * 0.15, 0, sz * 0.85)
          ..close();
        canvas.drawPath(h, Paint()..color = c);
      default: // 'glow'
        canvas.drawCircle(
          Offset.zero,
          sz * 2.1,
          Paint()..color = col.withValues(alpha: (op * 0.24).clamp(0.0, 1.0)),
        );
        canvas.drawCircle(Offset.zero, sz * 0.75, Paint()..color = c);
    }
  }

  @override
  bool shouldRepaint(_AmbientMotifPainter old) =>
      old.suite != suite ||
      old.progress != progress ||
      old.motif != motif ||
      old.fx != fx ||
      old.intensity != intensity;
}

void _drawFourPointStar(Canvas canvas, Offset center, double r, Paint paint) {
  final inner = r * 0.28;
  final path = Path()
    ..moveTo(center.dx, center.dy - r)
    ..lineTo(center.dx + inner, center.dy - inner)
    ..lineTo(center.dx + r, center.dy)
    ..lineTo(center.dx + inner, center.dy + inner)
    ..lineTo(center.dx, center.dy + r)
    ..lineTo(center.dx - inner, center.dy + inner)
    ..lineTo(center.dx - r, center.dy)
    ..lineTo(center.dx - inner, center.dy - inner)
    ..close();
  canvas.drawPath(path, paint);
}

void _drawSakuraPetal(Canvas canvas, Paint paint) {
  final path = Path()
    ..moveTo(0, -6.8)
    ..cubicTo(5.6, -4.4, 6.2, 3.0, 0, 6.8)
    ..cubicTo(-6.2, 3.0, -5.6, -4.4, 0, -6.8)
    ..close();
  canvas.drawPath(path, paint);
  // Soft inner petal vein highlight.
  canvas.drawLine(
    const Offset(0, -3.5),
    const Offset(0, 3.5),
    Paint()
      ..color = Colors.white.withValues(alpha: 0.45 * paint.color.a)
      ..strokeWidth = 0.8
      ..strokeCap = StrokeCap.round,
  );
}

void _drawForestLeaf(Canvas canvas, Paint paint) {
  final path = Path()
    ..moveTo(0, -7.2)
    ..cubicTo(5.8, -3.0, 5.2, 4.0, 0, 7.2)
    ..cubicTo(-5.2, 4.0, -5.8, -3.0, 0, -7.2)
    ..close();
  canvas.drawPath(path, paint);
  canvas.drawLine(
    const Offset(0, -4.5),
    const Offset(0, 5.2),
    Paint()
      ..color = Colors.white.withValues(alpha: 0.5 * paint.color.a)
      ..strokeWidth = 0.85
      ..strokeCap = StrokeCap.round,
  );
}

void _drawMiniHeart(Canvas canvas, double r, Color color) {
  final h = Path()
    ..moveTo(0, r * 0.85)
    ..cubicTo(-r * 1.15, r * 0.15, -r * 0.98, -r * 0.78, 0, -r * 0.25)
    ..cubicTo(r * 0.98, -r * 0.78, r * 1.15, r * 0.15, 0, r * 0.85)
    ..close();
  canvas.drawPath(h, Paint()..color = color);
  canvas.drawPath(
    h,
    Paint()
      ..color = Colors.white.withValues(alpha: color.a * 0.72)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.75,
  );
}

void _drawMiniButterfly(Canvas canvas, double r, Color wingColor, Color rimColor) {
  final leftUpper = Path()
    ..moveTo(0, 0)
    ..cubicTo(-r * 0.4, -r * 1.05, -r * 1.25, -r * 0.7, -r * 0.95, 0.05)
    ..cubicTo(-r * 0.7, r * 0.3, -r * 0.2, r * 0.15, 0, 0);
  final rightUpper = Path()
    ..moveTo(0, 0)
    ..cubicTo(r * 0.4, -r * 1.05, r * 1.25, -r * 0.7, r * 0.95, 0.05)
    ..cubicTo(r * 0.7, r * 0.3, r * 0.2, r * 0.15, 0, 0);
  final leftLower = Path()
    ..moveTo(0, 0.2)
    ..cubicTo(-r * 0.8, r * 0.15, -r * 0.75, r * 0.85, -r * 0.15, r * 0.65)
    ..close();
  final rightLower = Path()
    ..moveTo(0, 0.2)
    ..cubicTo(r * 0.8, r * 0.15, r * 0.75, r * 0.85, r * 0.15, r * 0.65)
    ..close();
  final fill = Paint()..color = wingColor;
  final stroke = Paint()
    ..color = rimColor
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.85;
  for (final p in [leftUpper, rightUpper, leftLower, rightLower]) {
    canvas.drawPath(p, fill);
    canvas.drawPath(p, stroke);
  }
}

/// Bespoke vector ornament rendered on avatar frames and styled chat bubbles.
class Charm extends StatelessWidget {
  const Charm(this.style, {super.key, this.size = 20});
  final int style;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (style <= 0) {
      return const SizedBox.shrink();
    }
    final customCharm = ThemePackManager.instance.ornamentFile(style, 'charm');
    if (customCharm != null) {
      return IgnorePointer(
        child: SizedBox(
          width: size * 1.25,
          height: size * 1.25,
          child: Image.file(customCharm, fit: BoxFit.contain),
        ),
      );
    }
    final visual = ShopSkin.suiteSpec(style).iconPack;
    return IgnorePointer(
      child: SizedBox(
        width: size * 1.25,
        height: size * 1.25,
        child: CustomPaint(painter: _CharmPainter(visual)),
      ),
    );
  }
}

class _CharmPainter extends CustomPainter {
  const _CharmPainter(this.style);
  final int style;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.shortestSide * 0.44;
    if (style == 1) {
      // 浅海鲸歌：珍珠贝壳扇冠
      final shell = Path()
        ..moveTo(c.dx, c.dy + r * 0.65)
        ..cubicTo(
          c.dx - r * 1.1,
          c.dy + r * 0.2,
          c.dx - r * 0.95,
          c.dy - r * 0.9,
          c.dx,
          c.dy - r * 0.85,
        )
        ..cubicTo(
          c.dx + r * 0.95,
          c.dy - r * 0.9,
          c.dx + r * 1.1,
          c.dy + r * 0.2,
          c.dx,
          c.dy + r * 0.65,
        )
        ..close();
      canvas.drawPath(
        shell,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFFF8EC), Color(0xFF9DF5EE), Color(0xFF38BDF8)],
          ).createShader(Rect.fromCircle(center: c, radius: r)),
      );
      canvas.drawPath(
        shell,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.9)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1,
      );
      // Center luminous pearl.
      canvas.drawCircle(
        Offset(c.dx, c.dy + r * 0.14),
        r * 0.34,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(-0.3, -0.3),
            colors: [Colors.white, Color(0xFFFFE4E6), Color(0xFF99F6E4)],
          ).createShader(Rect.fromCircle(center: c, radius: r * 0.4)),
      );
    } else if (style == 2) {
      // 星环漫游：紫金土星与星芒
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(-0.36);
      final ringRect = Rect.fromCenter(
        center: Offset.zero,
        width: r * 2.35,
        height: r * 0.72,
      );
      canvas.drawArc(
        ringRect,
        math.pi,
        math.pi,
        false,
        Paint()
          ..color = const Color(0xFFFDE68A)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
      canvas.drawCircle(
        Offset.zero,
        r * 0.62,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(-0.35, -0.35),
            colors: [Color(0xFFFCE7F3), Color(0xFFB982F7), Color(0xFF4C2B99)],
          ).createShader(Rect.fromCircle(center: Offset.zero, radius: r * 0.65)),
      );
      canvas.drawArc(
        ringRect,
        0,
        math.pi,
        false,
        Paint()
          ..color = const Color(0xFFFFF7D6)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.round,
      );
      canvas.restore();
      _drawFourPointStar(
        canvas,
        Offset(c.dx + r * 0.68, c.dy - r * 0.62),
        r * 0.36,
        Paint()..color = const Color(0xFFFFF3B0),
      );
    } else if (style == 3) {
      // 樱糖云梦：丝带樱花蝴蝶结
      final leftWing = Path()
        ..moveTo(c.dx, c.dy)
        ..cubicTo(
          c.dx - r * 0.5,
          c.dy - r * 0.85,
          c.dx - r * 1.15,
          c.dy - r * 0.35,
          c.dx - r * 0.92,
          c.dy + r * 0.24,
        )
        ..cubicTo(
          c.dx - r * 0.7,
          c.dy + r * 0.58,
          c.dx - r * 0.22,
          c.dy + r * 0.3,
          c.dx,
          c.dy,
        );
      final rightWing = Path()
        ..moveTo(c.dx, c.dy)
        ..cubicTo(
          c.dx + r * 0.5,
          c.dy - r * 0.85,
          c.dx + r * 1.15,
          c.dy - r * 0.35,
          c.dx + r * 0.92,
          c.dy + r * 0.24,
        )
        ..cubicTo(
          c.dx + r * 0.7,
          c.dy + r * 0.58,
          c.dx + r * 0.22,
          c.dy + r * 0.3,
          c.dx,
          c.dy,
        );
      final bowPaint = Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFC2DC), Color(0xFFEC4899)],
        ).createShader(Rect.fromCircle(center: c, radius: r));
      canvas.drawPath(leftWing, bowPaint);
      canvas.drawPath(rightWing, bowPaint);
      final stroke = Paint()
        ..color = Colors.white.withValues(alpha: 0.9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0;
      canvas.drawPath(leftWing, stroke);
      canvas.drawPath(rightWing, stroke);
      canvas.drawCircle(
        c,
        r * 0.28,
        Paint()..color = const Color(0xFFFFF0F6),
      );
      canvas.drawCircle(
        c,
        r * 0.16,
        Paint()..color = const Color(0xFFDB2777),
      );
    } else if (style == 4) {
      // 苍穹跃迁：全息量子轨道环徽标
      canvas.drawCircle(
        c,
        r * 0.56,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(-0.3, -0.3),
            colors: [Color(0xFFC2FAFF), Color(0xFF06B6D4), Color(0xFF0C4A6E)],
          ).createShader(Rect.fromCircle(center: c, radius: r * 0.6)),
      );
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(-0.42);
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: r * 2.15, height: r * 0.78),
        Paint()
          ..color = const Color(0xFF38E8FF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
      canvas.restore();
      canvas.drawCircle(
        Offset(c.dx + r * 0.72, c.dy - r * 0.42),
        r * 0.22,
        Paint()..color = Colors.white,
      );
    } else if (style == 6) {
      // 夏森幽语：双叶嫩芽 + 晨露水珠
      final leftLeaf = Path()
        ..moveTo(c.dx, c.dy + r * 0.55)
        ..cubicTo(
          c.dx - r * 1.05,
          c.dy + r * 0.18,
          c.dx - r * 0.95,
          c.dy - r * 0.72,
          c.dx - r * 0.12,
          c.dy - r * 0.68,
        )
        ..cubicTo(
          c.dx + r * 0.18,
          c.dy - r * 0.25,
          c.dx + r * 0.10,
          c.dy + r * 0.28,
          c.dx,
          c.dy + r * 0.55,
        )
        ..close();
      final rightLeaf = Path()
        ..moveTo(c.dx, c.dy + r * 0.55)
        ..cubicTo(
          c.dx + r * 0.95,
          c.dy + r * 0.22,
          c.dx + r * 1.0,
          c.dy - r * 0.55,
          c.dx + r * 0.22,
          c.dy - r * 0.42,
        )
        ..cubicTo(
          c.dx - r * 0.05,
          c.dy - r * 0.10,
          c.dx - r * 0.05,
          c.dy + r * 0.25,
          c.dx,
          c.dy + r * 0.55,
        )
        ..close();
      final grad = Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFBEF264), Color(0xFF22C55E), Color(0xFF15803D)],
        ).createShader(Rect.fromCircle(center: c, radius: r));
      canvas.drawPath(leftLeaf, grad);
      canvas.drawPath(rightLeaf, grad);
      final rim = Paint()
        ..color = Colors.white.withValues(alpha: 0.9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0;
      canvas.drawPath(leftLeaf, rim);
      canvas.drawPath(rightLeaf, rim);
      canvas.drawCircle(
        Offset(c.dx + r * 0.34, c.dy - r * 0.46),
        r * 0.22,
        Paint()..color = const Color(0xFFFEF9C3),
      );
    } else if (style == 7) {
      // 初夏绮梦：少女星光王冠 + 蔷薇心形宝石 + 晨金星芒
      final crown = Path()
        ..moveTo(c.dx - r * 0.72, c.dy + r * 0.48)
        ..lineTo(c.dx - r * 0.84, c.dy - r * 0.30)
        ..lineTo(c.dx - r * 0.34, c.dy + r * 0.05)
        ..lineTo(c.dx, c.dy - r * 0.72)
        ..lineTo(c.dx + r * 0.34, c.dy + r * 0.05)
        ..lineTo(c.dx + r * 0.84, c.dy - r * 0.30)
        ..lineTo(c.dx + r * 0.72, c.dy + r * 0.48)
        ..close();
      canvas.drawPath(
        crown,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFFEF08A), Color(0xFFF9A8D4), Color(0xFFC084FC)],
          ).createShader(Rect.fromCircle(center: c, radius: r)),
      );
      canvas.drawPath(
        crown,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.92)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0,
      );
      // Pearl tips on the 3 tiara peaks.
      for (final tip in [
        Offset(c.dx, c.dy - r * 0.74),
        Offset(c.dx - r * 0.82, c.dy - r * 0.32),
        Offset(c.dx + r * 0.82, c.dy - r * 0.32),
      ]) {
        canvas.drawCircle(tip, r * 0.14, Paint()..color = Colors.white);
      }
      // Rose-pink heart gem at crown center.
      canvas.save();
      canvas.translate(c.dx, c.dy + r * 0.16);
      _drawMiniHeart(canvas, r * 0.28, const Color(0xFFEC4899));
      canvas.restore();
      _drawFourPointStar(
        canvas,
        Offset(c.dx + r * 0.62, c.dy - r * 0.68),
        r * 0.30,
        Paint()..color = const Color(0xFFFEF08A),
      );
    } else {
      // 星海晨曦：太阳帆鎏金星翼徽标
      final wing = Path()
        ..moveTo(c.dx, c.dy - r * 0.85)
        ..lineTo(c.dx + r * 0.82, c.dy)
        ..lineTo(c.dx, c.dy + r * 0.85)
        ..lineTo(c.dx - r * 0.82, c.dy)
        ..close();
      canvas.drawPath(
        wing,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFFEF08A), Color(0xFFF59E0B), Color(0xFF38BDF8)],
          ).createShader(Rect.fromCircle(center: c, radius: r)),
      );
      canvas.drawPath(
        wing,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.92)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1,
      );
      canvas.drawCircle(
        c,
        r * 0.24,
        Paint()..color = Colors.white,
      );
    }
  }

  @override
  bool shouldRepaint(_CharmPainter old) => old.style != style;
}

/// Multi-layered bespoke avatar frame with metallic/pearlescent sweep ring,
/// soft halo, orbital gleam, and themed vector charm.
class DressedAvatar extends StatelessWidget {
  const DressedAvatar({super.key, required this.style, required this.child});
  final Widget child;
  final int style;

  @override
  Widget build(BuildContext context) {
    if (style <= 0) return child;
    final customFrame = ThemePackManager.instance.ornamentFile(style, 'frame');
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned.fill(
          child: IgnorePointer(
            child: customFrame != null
                ? Transform.scale(
                    scale: 1.24,
                    child: Image.file(customFrame, fit: BoxFit.contain),
                  )
                : CustomPaint(painter: _AvatarFramePainter(style)),
          ),
        ),
        Positioned(right: -5, bottom: -5, child: Charm(style, size: 18)),
      ],
    );
  }
}

class _AvatarFramePainter extends CustomPainter {
  const _AvatarFramePainter(this.style);
  final int style;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.shortestSide / 2;
    final rect = Rect.fromCircle(center: c, radius: r);
    final spec = ShopSkin.suiteSpec(style);

    // Outer luminous aura ring.
    canvas.drawCircle(
      c,
      r + 1.4,
      Paint()
        ..color = spec.accentLight.withValues(alpha: 0.24)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.2
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.0),
    );

    // Metallic / pearlescent sweep border.
    final sweepColors = style == 1
        ? const [
            Color(0xFF67E8F9),
            Color(0xFFFFFFFF),
            Color(0xFF2DD4BF),
            Color(0xFFFEF08A),
            Color(0xFF67E8F9),
          ]
        : style == 2
        ? const [
            Color(0xFFA78BFA),
            Color(0xFFFDE68A),
            Color(0xFF7C3AED),
            Color(0xFFE9D5FF),
            Color(0xFFA78BFA),
          ]
        : style == 3
        ? const [
            Color(0xFFFFB6D1),
            Color(0xFFFFFFFF),
            Color(0xFFF472B6),
            Color(0xFFFFE4E6),
            Color(0xFFFFB6D1),
          ]
        : style == 4
        ? const [
            Color(0xFF38E8FF),
            Color(0xFFE0F2FE),
            Color(0xFF2563EB),
            Color(0xFF67E8F9),
            Color(0xFF38E8FF),
          ]
        : style == 5
        ? const [
            Color(0xFFF8FAFC),
            Color(0xFFF59E0B),
            Color(0xFF38BDF8),
            Color(0xFFFEF3C7),
            Color(0xFFF8FAFC),
          ]
        : style == 6
        ? const [
            Color(0xFF86EFAC),
            Color(0xFFFEF9C3),
            Color(0xFF16A34A),
            Color(0xFFBEF264),
            Color(0xFF86EFAC),
          ]
        : style == 7
        ? const [
            Color(0xFF7DD3FC),
            Color(0xFFF9A8D4),
            Color(0xFFC084FC),
            Color(0xFFFDE68A),
            Color(0xFF7DD3FC),
          ]
        : [
            spec.highlight,
            Colors.white,
            spec.accentLight,
            spec.accentEndLight,
            spec.highlight,
          ];

    canvas.drawCircle(
      c,
      r - 0.5,
      Paint()
        ..shader = SweepGradient(colors: sweepColors).createShader(rect)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6,
    );

    // Inner hairline highlight.
    canvas.drawCircle(
      c,
      r - 2.3,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.72)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.75,
    );

    // Suite-specific top-left orbital / maiden lace-tiara detail.
    if (style == 2 || style == 4 || style == 5) {
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(style == 4 ? -0.35 : -0.55);
      canvas.drawArc(
        Rect.fromCenter(center: Offset.zero, width: r * 2.38, height: r * 0.88),
        math.pi * 1.05,
        math.pi * 0.88,
        false,
        Paint()
          ..color = (style == 4
                  ? const Color(0xFF38E8FF)
                  : style == 5
                  ? const Color(0xFFF59E0B)
                  : const Color(0xFFFDE68A))
              .withValues(alpha: 0.85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..strokeCap = StrokeCap.round,
      );
      canvas.restore();
    } else if (style == 7) {
      // Delicate pearl-lace dots curving along the rim + tiny tilted maiden tiara!
      for (int i = 0; i < 6; i++) {
        final ang = math.pi * (0.58 + i * 0.14);
        final dot = Offset(
          c.dx + math.cos(ang) * (r + 1.4),
          c.dy + math.sin(ang) * (r + 1.4),
        );
        canvas.drawCircle(
          dot,
          i.isEven ? 1.5 : 1.1,
          Paint()
            ..color = (i.isEven
                    ? Colors.white
                    : const Color(0xFFFDE68A))
                .withValues(alpha: 0.92),
        );
      }
      // Mini golden tiara crest perched on top-left of the avatar.
      canvas.save();
      canvas.translate(c.dx - r * 0.62, c.dy - r * 0.78);
      canvas.rotate(-0.42);
      final tiara = Path()
        ..moveTo(-4.8, 2.2)
        ..lineTo(-5.5, -2.0)
        ..lineTo(-2.0, 0.2)
        ..lineTo(0, -4.4)
        ..lineTo(2.0, 0.2)
        ..lineTo(5.5, -2.0)
        ..lineTo(4.8, 2.2)
        ..close();
      canvas.drawPath(
        tiara,
        Paint()..color = const Color(0xFFFDE68A),
      );
      canvas.drawPath(
        tiara,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.92)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.7,
      );
      canvas.drawCircle(
        const Offset(0, 0.4),
        1.25,
        Paint()..color = const Color(0xFFEC4899),
      );
      canvas.restore();
    }

    // Sparkling star gleam at top-left.
    _drawFourPointStar(
      canvas,
      Offset(c.dx - r * 0.74, c.dy - r * 0.72),
      4.8,
      Paint()..color = style == 3 ? const Color(0xFFFFE4EC) : const Color(0xFFFFF3B0),
    );
    canvas.drawCircle(
      Offset(c.dx - r * 0.44, c.dy - r * 0.90),
      1.7,
      Paint()..color = Colors.white.withValues(alpha: 0.92),
    );
  }

  @override
  bool shouldRepaint(_AvatarFramePainter old) => old.style != style;
}

/// Finely crafted themed chat bubble with internal motif watermark, specular
/// top highlight, double-tone border, and vector corner charm.
class StyledBubble extends StatelessWidget {
  const StyledBubble({
    super.key,
    required this.style,
    required this.child,
    this.mine = true,
    this.maxWidth = double.infinity,
    this.padding,
  });

  final int style;
  final Widget child;
  final bool mine;
  final double maxWidth;
  final EdgeInsetsGeometry? padding;

  static const gradients = [
    [Color(0xFF07C160), Color(0xFF10B981)],
    [Color(0xFFE7FFFC), Color(0xFF9AF0EA), Color(0xFF63D9DB)],
    [Color(0xFF7B56CE), Color(0xFF5639A3), Color(0xFF392373)],
    [Color(0xFFFFF2F8), Color(0xFFFFC9DD), Color(0xFFFFA8C8)],
    [Color(0xFF0B3C5D), Color(0xFF0369A1), Color(0xFF06B6D4)],
    [Color(0xFFF0F8FF), Color(0xFFC9E5FF), Color(0xFF9AD0FF)],
    [Color(0xFFF1FDF5), Color(0xFFC8F7D6), Color(0xFF8EEAB3)],
    [Color(0xFFFFF5FC), Color(0xFFF2DCFF), Color(0xFFD8EEFF)],
  ];

  static Color ink(int s) {
    if (s == 0) return Colors.white;
    final spec = ShopSkin.suiteSpec(s);
    if (spec.darkLocked) return Colors.white;
    return spec.deep;
  }

  static List<Color> colorsFor(int s) {
    final fx = ThemePackManager.instance.fxOf(s);
    if (fx != null) {
      final spec = ShopSkin.suiteSpec(s);
      if (spec.darkLocked && fx.bubbleGradientDark != null) {
        return fx.bubbleGradientDark!;
      }
      if (fx.bubbleGradient != null) {
        return fx.bubbleGradient!;
      }
    }
    if (s >= 0 && s < gradients.length) return gradients[s];
    final spec = ShopSkin.suiteSpec(s);
    if (spec.darkLocked) {
      return [
        Color.lerp(spec.darkBg, spec.accentLight, 0.35)!,
        spec.accentLight,
        spec.accentEndLight,
      ];
    }
    return [
      Color.lerp(Colors.white, spec.lightBg, 0.7)!,
      Color.lerp(spec.lightBg, spec.highlight, 0.45)!,
      Color.lerp(spec.highlight, spec.accentEndLight, 0.25)!,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final s = style < 0 ? 0 : style;
    final spec = ShopSkin.suiteSpec(s);
    final visual = s == 0 ? 0 : spec.iconPack;
    final radius = BorderRadius.only(
      topLeft: const Radius.circular(18),
      topRight: const Radius.circular(18),
      bottomLeft: Radius.circular(mine ? 18 : 6),
      bottomRight: Radius.circular(mine ? 6 : 18),
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          constraints: BoxConstraints(maxWidth: maxWidth),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: colorsFor(s),
            ),
            border: Border.all(
              color: spec.darkLocked
                  ? spec.highlight.withValues(alpha: 0.72)
                  : Colors.white.withValues(alpha: 0.88),
              width: 1.15,
            ),
            borderRadius: radius,
            boxShadow: [
              BoxShadow(
                color: spec.accentLight.withValues(
                  alpha: spec.darkLocked ? 0.34 : 0.22,
                ),
                offset: const Offset(0, 4),
                blurRadius: 12,
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: CustomPaint(
              painter: s > 0 ? _BubbleMotifPainter(visual) : null,
              child: Padding(
                padding:
                    padding ??
                    const EdgeInsets.symmetric(
                      horizontal: 15,
                      vertical: 11,
                    ),
                child: DefaultTextStyle.merge(
                  style: TextStyle(
                    color: ink(s),
                    fontSize: 15.5,
                    height: 1.38,
                    fontWeight: s > 0 ? FontWeight.w500 : null,
                  ),
                  child: child,
                ),
              ),
            ),
          ),
        ),
        if (s > 0)
          Positioned(
            right: mine ? -6 : null,
            left: mine ? null : -6,
            top: -8,
            child: Charm(s, size: 18),
          ),
      ],
    );
  }
}

class _BubbleMotifPainter extends CustomPainter {
  const _BubbleMotifPainter(this.style);
  final int style;

  @override
  void paint(Canvas canvas, Size size) {
    // Subtle glassy specular sheen along top edge.
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, size.height * 0.44),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: style == 2 ? 0.16 : 0.36),
            Colors.transparent,
          ],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height * 0.44)),
    );

    if (style == 1) {
      // Soft sea-wave & bubble watermark on bottom-right.
      final wave = Path()
        ..moveTo(0, size.height * 0.82)
        ..quadraticBezierTo(
          size.width * 0.35,
          size.height * 0.65,
          size.width * 0.72,
          size.height * 0.86,
        )
        ..quadraticBezierTo(
          size.width * 0.88,
          size.height * 0.94,
          size.width,
          size.height * 0.76,
        );
      canvas.drawPath(
        wave,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.35)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
      canvas.drawCircle(
        Offset(size.width - 14, size.height - 10),
        4.2,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.42)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1,
      );
      canvas.drawCircle(
        Offset(size.width - 24, size.height - 17),
        2.2,
        Paint()..color = Colors.white.withValues(alpha: 0.45),
      );
    } else if (style == 2) {
      // Subtle diagonal cosmic orbit & golden sparkles.
      final arc = Path()
        ..moveTo(size.width * 0.08, size.height * 0.92)
        ..quadraticBezierTo(
          size.width * 0.52,
          size.height * 0.25,
          size.width * 0.95,
          size.height * 0.12,
        );
      canvas.drawPath(
        arc,
        Paint()
          ..color = const Color(0xFFFDE68A).withValues(alpha: 0.24)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
      _drawFourPointStar(
        canvas,
        Offset(size.width - 14, size.height * 0.28),
        3.6,
        Paint()..color = const Color(0xFFFDE68A).withValues(alpha: 0.58),
      );
      _drawFourPointStar(
        canvas,
        Offset(14, size.height - 10),
        2.6,
        Paint()..color = Colors.white.withValues(alpha: 0.45),
      );
    } else if (style == 3) {
      // Delicate drifting sakura petals at bottom edge.
      canvas.save();
      canvas.translate(size.width - 16, size.height - 10);
      canvas.rotate(0.5);
      canvas.scale(0.65);
      _drawSakuraPetal(
        canvas,
        Paint()..color = Colors.white.withValues(alpha: 0.55),
      );
      canvas.restore();
      canvas.save();
      canvas.translate(16, size.height - 9);
      canvas.rotate(-0.4);
      canvas.scale(0.5);
      _drawSakuraPetal(
        canvas,
        Paint()..color = const Color(0xFFEC4899).withValues(alpha: 0.22),
      );
      canvas.restore();
    } else if (style == 4) {
      // Holographic tech corner brackets & scanline accent.
      final techPaint = Paint()
        ..color = const Color(0xFF7DF9FF).withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(10, size.height - 7),
        Offset(28, size.height - 7),
        techPaint,
      );
      canvas.drawCircle(
        Offset(size.width - 14, size.height - 10),
        3.2,
        techPaint,
      );
      canvas.drawLine(
        Offset(size.width - 28, 7),
        Offset(size.width - 12, 7),
        techPaint,
      );
    } else if (style == 5) {
      // Silver-gold orbital arc and solar sail glint.
      final arc = Path()
        ..moveTo(8, size.height * 0.84)
        ..quadraticBezierTo(
          size.width * 0.55,
          size.height * 0.54,
          size.width - 8,
          size.height * 0.72,
        );
      canvas.drawPath(
        arc,
        Paint()
          ..color = const Color(0xFFF59E0B).withValues(alpha: 0.30)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.25,
      );
      _drawFourPointStar(
        canvas,
        Offset(size.width - 15, size.height - 10),
        3.2,
        Paint()..color = const Color(0xFFF59E0B).withValues(alpha: 0.65),
      );
    } else if (style == 6) {
      // Summer forest leaf & warm firefly glow watermark.
      canvas.save();
      canvas.translate(size.width - 15, size.height - 10);
      canvas.rotate(0.45);
      canvas.scale(0.65);
      _drawForestLeaf(
        canvas,
        Paint()..color = const Color(0xFF15803D).withValues(alpha: 0.22),
      );
      canvas.restore();
      canvas.drawCircle(
        Offset(16, size.height - 9),
        2.4,
        Paint()..color = const Color(0xFFFEF08A).withValues(alpha: 0.72),
      );
    } else if (style == 7) {
      // Youthful maiden lace wave, pastel heart, crystal butterfly & starlight glint.
      final lace = Path()..moveTo(6, size.height - 4);
      for (double x = 6; x < size.width - 10; x += 12) {
        lace.quadraticBezierTo(
          x + 6,
          size.height - 9,
          (x + 12).clamp(6.0, size.width - 6),
          size.height - 4,
        );
      }
      canvas.drawPath(
        lace,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.56)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1,
      );
      canvas.save();
      canvas.translate(size.width - 16, size.height - 12);
      canvas.rotate(-0.22);
      _drawMiniButterfly(
        canvas,
        5.2,
        const Color(0xFF7C3AED).withValues(alpha: 0.26),
        Colors.white.withValues(alpha: 0.65),
      );
      canvas.restore();
      canvas.save();
      canvas.translate(15, size.height - 11);
      canvas.rotate(-0.18);
      _drawMiniHeart(
        canvas,
        3.6,
        const Color(0xFFD9468F).withValues(alpha: 0.28),
      );
      canvas.restore();
      _drawFourPointStar(
        canvas,
        Offset(size.width - 28, 9),
        2.8,
        Paint()..color = const Color(0xFFF59E0B).withValues(alpha: 0.48),
      );
    }
  }

  @override
  bool shouldRepaint(_BubbleMotifPainter old) => old.style != style;
}

// Fetch only the two public slots, once per conversation, never per message.
class PeerLooks extends StatefulWidget {
  const PeerLooks({super.key, this.peer, this.group, required this.child});
  final String? peer;
  final int? group;
  final Widget child;
  @override
  State<PeerLooks> createState() => _PeerLooksState();
  static int slot(
    BuildContext c,
    String? account,
    int index, {
    bool mine = false,
  }) {
    if (mine) return ShopSkin.of(c).look[index];
    final pair = c.dependOnInheritedWidgetOfExactType<_Peers>()?.rows[account];
    return pair == null ? 0 : pair[index - 2];
  }
}

class _PeerLooksState extends State<PeerLooks> {
  Map<String, List<int>> rows = {};
  int ticket = 0;

  void _hydrateFromCache() {
    if (widget.group != null) {
      final snap = PeerOutfitCache.snapshotAll();
      if (snap.isNotEmpty) {
        rows = {
          for (final e in snap.entries) e.key: [e.value[2], e.value[3]],
        };
      }
      return;
    }
    final peer = widget.peer?.trim() ?? '';
    if (peer.isNotEmpty) {
      final cached = PeerOutfitCache.peek(peer);
      if (cached != null && cached.length == 5) {
        rows = {
          peer: [cached[2], cached[3]],
        };
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _hydrateFromCache();
    load();
  }

  @override
  void didUpdateWidget(PeerLooks old) {
    super.didUpdateWidget(old);
    if (old.group != widget.group || old.peer != widget.peer) {
      rows = {};
      _hydrateFromCache();
      load();
    }
  }

  Future<void> load() async {
    final id = ++ticket;
    if ((GlobalUtil().token ?? '').isEmpty) return;
    if (widget.group == null && (widget.peer ?? '').isEmpty) return;
    try {
      final data = await requestPoints({
        'op': 'peerStyles',
        if (widget.group != null)
          'group': widget.group.toString()
        else
          'target': widget.peer,
      });
      final next = <String, List<int>>{};
      for (final raw in data['rows'] as List) {
        final row = Map<String, dynamic>.from(raw as Map);
        final account = (row['account'] ?? '').toString().trim();
        if (account.isEmpty) continue;
        final fullLook = PeerOutfitCache.parseRow(row);
        PeerOutfitCache.remember(account, fullLook);
        final pair = [fullLook[2], fullLook[3]];
        if (pair.every((s) => s >= 0 && s <= maxDynamicSuiteId)) {
          next[account] = pair;
        }
      }
      if (mounted && ticket == id) setState(() => rows = next);
    } catch (_) {
      /* A decoration must never block chat. */
    }
  }

  @override
  Widget build(BuildContext c) => _Peers(rows: rows, child: widget.child);
}

class _Peers extends InheritedWidget {
  const _Peers({required this.rows, required super.child});
  final Map<String, List<int>> rows;
  @override
  bool updateShouldNotify(_Peers old) => !identical(rows, old.rows);
}

/// Tactile full-app tap sparkle burst upgraded with dual expanding ripple rings
/// and 14 multi-scale theme particles (bubbles, comet stars, spinning petals).
class TapSparkles extends StatefulWidget {
  const TapSparkles({super.key, required this.child, this.preview});
  final Widget child;
  final int? preview;

  static int _suppressDepth = 0;

  /// Suppresses global suite tap sparkles while any built-in game screen is active.
  static bool get isSuppressed =>
      _suppressDepth > 0 || GameSession.current.visible;

  static void pushSuppress() {
    _suppressDepth++;
  }

  static void popSuppress() {
    if (_suppressDepth > 0) _suppressDepth--;
  }

  @override
  State<TapSparkles> createState() => _TapSparklesState();
}

class _TapSparklesState extends State<TapSparkles>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 760),
  );
  Offset? start;
  Offset origin = Offset.zero;
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) {
    final effect = widget.preview ?? ShopSkin.of(c).look[4];
    final suppressed = widget.preview == null && TapSparkles.isSuppressed;
    return Listener(
      onPointerDown: (e) {
        if (widget.preview == null && TapSparkles.isSuppressed) {
          start = null;
          return;
        }
        start = e.localPosition;
      },
      onPointerCancel: (_) => start = null,
      onPointerMove: (e) {
        if (start != null && (e.localPosition - start!).distance > 10) {
          start = null;
        }
      },
      onPointerUp: (e) {
        if (widget.preview != null) {
          c.findAncestorStateOfType<_TapSparklesState>()?.start = null;
        }
        if (widget.preview == null && TapSparkles.isSuppressed) {
          start = null;
          return;
        }
        if (effect == 0 ||
            start == null ||
            !AppEffectsController.instance.enabled ||
            MediaQuery.disableAnimationsOf(c)) {
          return;
        }
        origin = e.localPosition;
        controller.forward(from: 0);
      },
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          widget.child,
          if (!suppressed)
            Positioned.fill(
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: AnimatedBuilder(
                    animation: controller,
                    builder: (_, _) =>
                        (widget.preview == null && TapSparkles.isSuppressed)
                        ? const SizedBox.shrink()
                        : CustomPaint(
                            painter: _Particles(
                              effect,
                              origin,
                              controller.value,
                            ),
                          ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Particles extends CustomPainter {
  const _Particles(this.kind, this.origin, this.t);
  final int kind;
  final Offset origin;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0 || t >= 1 || kind <= 0) return;
    final ease = Curves.easeOutCubic.transform(t);
    final fade = (1.0 - Curves.easeIn.transform(t)).clamp(0.0, 1.0);
    final spec = ShopSkin.suiteSpec(kind);

    // Dual expanding glow ripple rings at tap point.
    canvas.drawCircle(
      origin,
      8 + 44 * ease,
      Paint()
        ..color = spec.highlight.withValues(alpha: 0.45 * fade)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0 * (1 - t * 0.7),
    );
    if (t > 0.08) {
      final innerT = ((t - 0.08) / 0.92).clamp(0.0, 1.0);
      canvas.drawCircle(
        origin,
        4 + 28 * Curves.easeOut.transform(innerT),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.40 * (1 - innerT))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    }

    final motif = spec.ambientMotif;
    final tapBurst = ThemePackManager.instance.fxOf(kind)?.tapBurst;
    final burstSprite = (tapBurst != null && tapBurst.sprite.isNotEmpty)
        ? ThemePackManager.instance.spriteImage(kind, tapBurst.sprite)
        : null;
    final count = tapBurst?.count ?? 14;
    for (int j = 0; j < count; j++) {
      final angle = (math.pi * 2 * j / count) + (j.isOdd ? 0.14 : -0.09);
      final reach = j % 3 == 0 ? 64.0 : (j.isEven ? 48.0 : 34.0);
      final lift = motif == ShopAmbientMotif.oceanBubbles
          ? -30 * t
          : motif == ShopAmbientMotif.sakuraPetals
          ? 24 * t * t - 18 * t
          : -16 * t;
      final p =
          origin +
          Offset.fromDirection(angle, 8 + reach * ease) +
          Offset(0, lift);
      final scale = (1.15 - t * 0.55) * (j % 3 == 0 ? 1.1 : 0.8);

      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.rotate(angle + t * (j.isEven ? 2.4 : -2.1));
      canvas.scale(scale);

      if (burstSprite != null) {
        final dst = Rect.fromCenter(center: Offset.zero, width: 15, height: 15);
        final src = Rect.fromLTWH(
          0,
          0,
          burstSprite.width.toDouble(),
          burstSprite.height.toDouble(),
        );
        canvas.drawImageRect(
          burstSprite,
          src,
          dst,
          Paint()..color = Colors.white.withValues(alpha: fade),
        );
        canvas.restore();
        continue;
      }
      if (tapBurst != null) {
        final col = tapBurst.colors[j % tapBurst.colors.length].withValues(
          alpha: 0.92 * fade,
        );
        switch (tapBurst.shape) {
          case 'leaf':
            _drawForestLeaf(canvas, Paint()..color = col);
          case 'petal':
            _drawSakuraPetal(canvas, Paint()..color = col);
          case 'butterfly':
            _drawMiniButterfly(
              canvas,
              6.2,
              col,
              Colors.white.withValues(alpha: 0.9 * fade),
            );
          case 'heart':
            final hp = Path()
              ..moveTo(0, 5.2)
              ..cubicTo(-6.4, 1.0, -5.6, -4.8, 0, -1.6)
              ..cubicTo(5.6, -4.8, 6.4, 1.0, 0, 5.2)
              ..close();
            canvas.drawPath(hp, Paint()..color = col);
          case 'diamond':
            final dp = Path()
              ..moveTo(0, -6.2)
              ..lineTo(3.8, 0)
              ..lineTo(0, 6.2)
              ..lineTo(-3.8, 0)
              ..close();
            canvas.drawPath(dp, Paint()..color = col);
          default:
            _drawFourPointStar(canvas, Offset.zero, 6.0, Paint()..color = col);
        }
        canvas.restore();
        continue;
      }

      if (motif == ShopAmbientMotif.oceanBubbles) {
        final col = j.isEven ? spec.accentEndLight : spec.highlight;
        canvas.drawCircle(
          Offset.zero,
          4.6,
          Paint()
            ..color = col.withValues(alpha: 0.25 * fade)
            ..style = PaintingStyle.fill,
        );
        canvas.drawCircle(
          Offset.zero,
          4.6,
          Paint()
            ..color = const Color(0xFFCCFBF1).withValues(alpha: 0.92 * fade)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
        canvas.drawCircle(
          const Offset(-1.5, -1.5),
          1.2,
          Paint()..color = Colors.white.withValues(alpha: 0.95 * fade),
        );
      } else if (motif == ShopAmbientMotif.cosmicStars) {
        final col = j % 3 == 0
            ? const Color(0xFFFDE68A)
            : j % 3 == 1
            ? spec.highlight
            : Colors.white;
        _drawFourPointStar(
          canvas,
          Offset.zero,
          6.8,
          Paint()..color = col.withValues(alpha: 0.95 * fade),
        );
      } else if (motif == ShopAmbientMotif.sakuraPetals) {
        final col = j % 2 == 0 ? spec.accentEndLight : spec.highlight;
        _drawSakuraPetal(
          canvas,
          Paint()..color = col.withValues(alpha: 0.92 * fade),
        );
      } else if (motif == ShopAmbientMotif.quantumOrbit) {
        final col = j % 2 == 0 ? spec.accentDark : spec.highlight;
        final shard = Path()
          ..moveTo(0, -6.2)
          ..lineTo(3.6, 0)
          ..lineTo(0, 6.2)
          ..lineTo(-3.6, 0)
          ..close();
        canvas.drawPath(shard, Paint()..color = col.withValues(alpha: 0.92 * fade));
      } else if (motif == ShopAmbientMotif.summerForest) {
        if (j % 3 == 0) {
          canvas.drawCircle(
            Offset.zero,
            3.6,
            Paint()..color = const Color(0xFFFEF08A).withValues(alpha: 0.92 * fade),
          );
        } else {
          _drawForestLeaf(
            canvas,
            Paint()
              ..color = (j.isEven
                      ? const Color(0xFF22C55E)
                      : const Color(0xFFBEF264))
                  .withValues(alpha: 0.90 * fade),
          );
        }
      } else if (motif == ShopAmbientMotif.youthfulPrism) {
        if (j % 3 == 0) {
          _drawMiniButterfly(
            canvas,
            6.2,
            (j.isEven ? const Color(0xFFF472B6) : const Color(0xFFC084FC))
                .withValues(alpha: 0.92 * fade),
            const Color(0xFFFDE68A).withValues(alpha: 0.92 * fade),
          );
        } else {
          _drawFourPointStar(
            canvas,
            Offset.zero,
            5.8,
            Paint()
              ..color = (j.isEven
                      ? const Color(0xFFFDE68A)
                      : const Color(0xFFF9A8D4))
                  .withValues(alpha: 0.92 * fade),
          );
        }
      } else {
        final col = j % 2 == 0 ? spec.highlight : spec.accentEndLight;
        _drawFourPointStar(
          canvas,
          Offset.zero,
          6.0,
          Paint()..color = col.withValues(alpha: 0.92 * fade),
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Particles old) =>
      old.t != t || old.kind != kind || old.origin != origin;
}

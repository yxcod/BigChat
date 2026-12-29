import 'package:flutter/material.dart';

import '../star_shop/skin.dart';

/// Progression thresholds matching `chatServer/SparkService.h`:
/// Day 1 -> Lv.1, 3d -> Lv.2, 7d -> Lv.3, 18d -> Lv.4, 45d -> Lv.5, 100d -> Lv.6.
const List<int> sparkLevelThresholds = <int>[0, 1, 3, 7, 18, 45, 100];
const int sparkMaxLevel = 6;

const List<String> sparkLevelTitles = <String>[
  '未点亮',
  '初燃星火',
  '炽热火花',
  '璀璨烈焰',
  '曜金极焰',
  '永恒星辉',
  '神话羁绊',
];

enum SparkMotifKind {
  jade,
  ocean,
  nebula,
  sakura,
  quantum,
  silver,
  forest,
  youth,
}

class SparkVisualTheme {
  const SparkVisualTheme({
    required this.motif,
    required this.title,
    required this.dualEntranceTitle,
    required this.primary,
    required this.secondary,
    required this.highlight,
  });

  final SparkMotifKind motif;
  final String title;
  final String dualEntranceTitle;
  final Color primary;
  final Color secondary;
  final Color highlight;

  static SparkVisualTheme fromSkin(ShopSkin skin, {required bool dark}) {
    final spec = skin.spec;
    switch (skin.suite) {
      case 1:
        return const SparkVisualTheme(
          motif: SparkMotifKind.ocean,
          title: '深海荧光磷火',
          dualEntranceTitle: '双鲸伴游跃海 · 荧光心形气泡',
          primary: Color(0xFF06B6D4),
          secondary: Color(0xFF38BDF8),
          highlight: Color(0xFFBAE6FD),
        );
      case 2:
        return const SparkVisualTheme(
          motif: SparkMotifKind.nebula,
          title: '紫晶脉冲星',
          dualEntranceTitle: '双子紫晶星环交汇 · 星雨坠落',
          primary: Color(0xFFA855F7),
          secondary: Color(0xFFF472B6),
          highlight: Color(0xFFF5D0FE),
        );
      case 3:
        return const SparkVisualTheme(
          motif: SparkMotifKind.sakura,
          title: '樱花蜜桃心焰',
          dualEntranceTitle: '粉金樱瓣龙卷 · 心形花环绽放',
          primary: Color(0xFFF43F5E),
          secondary: Color(0xFFFDA4AF),
          highlight: Color(0xFFFEF08A),
        );
      case 4:
        return const SparkVisualTheme(
          motif: SparkMotifKind.quantum,
          title: '量子等离子核',
          dualEntranceTitle: '双曲率飞船编队跃迁 · 轨道电弧',
          primary: Color(0xFF38BDF8),
          secondary: Color(0xFF6366F1),
          highlight: Color(0xFFA5F3FC),
        );
      case 5:
        return const SparkVisualTheme(
          motif: SparkMotifKind.silver,
          title: '太阳帆金辉火',
          dualEntranceTitle: '双银翼太阳帆掠过 · 鎏金星尘',
          primary: Color(0xFFF59E0B),
          secondary: Color(0xFFFDE047),
          highlight: Color(0xFFFFFBEB),
        );
      case 6:
        return const SparkVisualTheme(
          motif: SparkMotifKind.forest,
          title: '林间萤火琉璃',
          dualEntranceTitle: '漫天萤火虫汇成双环 · 绿叶飘落',
          primary: Color(0xFF22C55E),
          secondary: Color(0xFFEAB308),
          highlight: Color(0xFFFEF9C3),
        );
      case 7:
        return const SparkVisualTheme(
          motif: SparkMotifKind.youth,
          title: '幻彩蝶翼星火',
          dualEntranceTitle: '幻彩双蝶振翅交织 · 霓虹星光',
          primary: Color(0xFFEC4899),
          secondary: Color(0xFF8B5CF6),
          highlight: Color(0xFF67E8F9),
        );
      default:
        if (skin.suite == 0) {
          return const SparkVisualTheme(
            motif: SparkMotifKind.jade,
            title: '翡翠流光焰',
            dualEntranceTitle: '双玉萤光环 · 翡翠流星雨',
            primary: Color(0xFF10B981),
            secondary: Color(0xFFFBBF24),
            highlight: Color(0xFFA7F3D0),
          );
        }
        // Dynamic cloud `theme_packs/` suites (8+): inherit suite palette automatically!
        return SparkVisualTheme(
          motif: SparkMotifKind.jade,
          title: '${spec.tagline.isNotEmpty ? spec.tagline : "星语"}流光焰',
          dualEntranceTitle: '双人羁绊星轨入场',
          primary: spec.accent(dark),
          secondary: dark ? spec.accentEndDark : spec.accentEndLight,
          highlight: spec.highlight,
        );
    }
  }
}

class FriendSpark {
  const FriendSpark({
    required this.peer,
    required this.level,
    required this.days,
    required this.bestDays,
    required this.state,
    this.missedDays = 0,
    this.decayedFrom = 0,
    this.nextDrop = 1,
    this.nextLevelDays = 1,
    this.renewedToday = false,
    this.iSpokeToday = false,
    this.peerSpokeToday = false,
    this.iStokedToday = false,
    this.stokeTotal = 0,
  });

  final String peer;
  final int level;
  final int days;
  final int bestDays;
  /// `none` | `pending` | `active` | `warn` | `decayed` | `extinguished`
  final String state;
  final int missedDays;
  final int decayedFrom;
  final int nextDrop;
  final int nextLevelDays;
  final bool renewedToday;
  final bool iSpokeToday;
  final bool peerSpokeToday;
  final bool iStokedToday;
  final int stokeTotal;

  bool get isActive => level > 0;
  bool get isWarn => state == 'warn';
  bool get isDecayed => state == 'decayed';
  bool get isPending => state == 'pending';
  bool get isExtinguished => state == 'extinguished';
  bool get isVisibleInList => level > 0 || isPending;

  bool get unlocksComboGlow => level >= 3 && !isWarn && !isDecayed;
  bool get unlocksSpaceBadge => level >= 1;
  bool get unlocksDualSpaceEntrance => level >= 4;
  bool get unlocksMythicAura => level >= 6;

  String get levelTitle =>
      sparkLevelTitles[level.clamp(0, sparkMaxLevel)];

  int get nextLevel => (level + 1).clamp(1, sparkMaxLevel);

  double get progressToNext {
    if (level >= sparkMaxLevel) return 1.0;
    final target = nextLevelDays > 0 ? nextLevelDays : 1;
    return (days / target).clamp(0.0, 1.0);
  }

  static int levelForDays(int days) {
    for (int lv = sparkMaxLevel; lv >= 1; lv--) {
      if (days >= sparkLevelThresholds[lv]) return lv;
    }
    return 0;
  }

  static int decayDropForMissedDays(int missed) {
    if (missed <= 0) return 0;
    if (missed >= 3) return sparkMaxLevel;
    return missed * (missed + 1) ~/ 2;
  }

  factory FriendSpark.fromJson(Map<String, dynamic> m) {
    final lv = ((m['level'] as num?)?.toInt() ?? 0).clamp(0, sparkMaxLevel);
    final days = ((m['days'] as num?)?.toInt() ?? 0).clamp(0, 999999);
    final best = ((m['bestDays'] as num?)?.toInt() ?? days).clamp(0, 999999);
    final defaultNext = lv >= sparkMaxLevel
        ? sparkLevelThresholds[sparkMaxLevel]
        : sparkLevelThresholds[lv + 1];
    return FriendSpark(
      peer: (m['peer'] ?? '').toString().trim(),
      level: lv,
      days: days,
      bestDays: best,
      state: (m['state'] ?? 'none').toString(),
      missedDays: ((m['missedDays'] as num?)?.toInt() ?? 0).clamp(0, 9999),
      decayedFrom: ((m['decayedFrom'] as num?)?.toInt() ?? 0).clamp(0, sparkMaxLevel),
      nextDrop: ((m['nextDrop'] as num?)?.toInt() ?? 1).clamp(0, sparkMaxLevel),
      nextLevelDays: (m['nextLevelDays'] as num?)?.toInt() ?? defaultNext,
      renewedToday: m['renewedToday'] == true,
      iSpokeToday: m['iSpokeToday'] == true,
      peerSpokeToday: m['peerSpokeToday'] == true,
      iStokedToday: m['iStokedToday'] == true,
      stokeTotal: ((m['stokeTotal'] as num?)?.toInt() ?? 0).clamp(0, 9999999),
    );
  }

  Map<String, dynamic> toJson() => {
    'peer': peer,
    'level': level,
    'days': days,
    'bestDays': bestDays,
    'state': state,
    'missedDays': missedDays,
    'decayedFrom': decayedFrom,
    'nextDrop': nextDrop,
    'nextLevelDays': nextLevelDays,
    'renewedToday': renewedToday,
    'iSpokeToday': iSpokeToday,
    'peerSpokeToday': peerSpokeToday,
    'iStokedToday': iStokedToday,
    'stokeTotal': stokeTotal,
  };
}

class SparkRealtimeEvent {
  const SparkRealtimeEvent({
    required this.kind,
    required this.peer,
    required this.spark,
    this.prevLevel = 0,
  });

  /// `pending` | `ignited` | `renewed` | `levelUp` | `stoke`
  final String kind;
  final String peer;
  final FriendSpark spark;
  final int prevLevel;
}

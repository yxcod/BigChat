import 'package:flutter/material.dart';

/// Extensible registry of full-screen chat effect expressions.
///
/// Each sticker travels over standard text messages (`msgType: 1`) using a
/// readable `[特效表情:<token>]` wire format so no message-protocol migration is
/// required and recipients always see the full-screen animation regardless of
/// whether they purchased it.
enum ChatEffectKind {
  fireworks,
  hearts,
  jadeMeteor,
  dragon,
  coins,
  butterfly,
  thunder,
  aurora,
  tomato,
  poop,
  hammer,
  kiss,
  dynamicPack,
}

class ChatEffectSticker {
  const ChatEffectSticker({
    required this.kind,
    required this.id,
    required this.tokenName,
    required this.title,
    required this.subtitle,
    required this.emoji,
    required this.primaryColor,
    required this.secondaryColor,
    required this.duration,
    this.isFree = false,
    this.category = 'epic',
    this.badge = '',
    this.scene = '',
    this.defaultPrice = 0,
    this.assetPath,
    this.dynamicPackId,
    this.shakeMarks = const <double>[],
  });

  final ChatEffectKind kind;

  /// Durable server catalog ID (empty for built-in free stickers).
  final String id;
  final String tokenName;
  final String title;
  final String subtitle;
  final String emoji;
  final Color primaryColor;
  final Color secondaryColor;
  final Duration duration;
  final bool isFree;

  /// `'free'`, `'epic'`, or `'funny'`.
  final String category;
  final String badge;
  final String scene;
  final int defaultPrice;
  final String? assetPath;

  /// Non-null when this sticker is powered by a hot-installed `effect_packs/` bundle.
  final String? dynamicPackId;

  /// Normalized progress marks (0..1) where a screen-shake + heavy haptic pulse fires.
  final List<double> shakeMarks;

  /// Canonical wire content stored in `msgContent`.
  String get wireToken => '[特效表情:$tokenName]';

  /// Short label for conversation previews and quote snippets.
  String get previewLabel => '$emoji [$title]';

  // ---- Original 3 Free Built-in Effects ----

  static const fireworks = ChatEffectSticker(
    kind: ChatEffectKind.fireworks,
    id: '',
    tokenName: '烟花盛放',
    title: '璀璨烟花',
    subtitle: '绚烂礼花 · 全屏绽放',
    emoji: '🎆',
    primaryColor: Color(0xFFF59E0B),
    secondaryColor: Color(0xFFFF5B79),
    duration: Duration(milliseconds: 2800),
    isFree: true,
    category: 'free',
    badge: '免费赠送',
  );

  static const hearts = ChatEffectSticker(
    kind: ChatEffectKind.hearts,
    id: '',
    tokenName: '漫天爱心',
    title: '漫天爱心',
    subtitle: '心动满屏 · 浪漫飘浮',
    emoji: '💖',
    primaryColor: Color(0xFFFF4D6D),
    secondaryColor: Color(0xFFFF8FA3),
    duration: Duration(milliseconds: 2900),
    isFree: true,
    category: 'free',
    badge: '免费赠送',
  );

  static const jadeMeteor = ChatEffectSticker(
    kind: ChatEffectKind.jadeMeteor,
    id: '',
    tokenName: '玉璃流星',
    title: '玉璃流星',
    subtitle: '青翠流光 · 星雨划夜',
    emoji: '🌠',
    primaryColor: Color(0xFF07C160),
    secondaryColor: Color(0xFF0EA5E9),
    duration: Duration(milliseconds: 2700),
    isFree: true,
    category: 'free',
    badge: '免费赠送',
  );

  // ---- 5 Epic / Romantic Star Shop Effects ----

  static const dragon = ChatEffectSticker(
    kind: ChatEffectKind.dragon,
    id: 'dragon',
    tokenName: '金龙腾云',
    title: '金龙腾云',
    subtitle: '鎏金神龙 · 盘空贺喜',
    emoji: '🐉',
    primaryColor: Color(0xFFF59E0B),
    secondaryColor: Color(0xFF10B981),
    duration: Duration(milliseconds: 3400),
    category: 'epic',
    badge: '传说限定',
    scene: '庆功高光 / 发大红包 / 游戏大胜',
    defaultPrice: 168,
    assetPath: 'assets/images/chat_effects/golden_dragon.webp',
  );

  static const coins = ChatEffectSticker(
    kind: ChatEffectKind.coins,
    id: 'coins',
    tokenName: '暴富金币雨',
    title: '暴富金币雨',
    subtitle: '星贝满仓 · 财源滚滚',
    emoji: '💰',
    primaryColor: Color(0xFFFBBF24),
    secondaryColor: Color(0xFFEA580C),
    duration: Duration(milliseconds: 3000),
    category: 'epic',
    badge: '人气爆款',
    scene: '恭喜发财 / 讨红包 / 群聊整活',
    defaultPrice: 128,
  );

  static const butterfly = ChatEffectSticker(
    kind: ChatEffectKind.butterfly,
    id: 'butterfly',
    tokenName: '蝶梦花舞',
    title: '蝶梦花舞',
    subtitle: '琉璃彩蝶 · 星纱翩跹',
    emoji: '🦋',
    primaryColor: Color(0xFFD9468F),
    secondaryColor: Color(0xFF7C3AED),
    duration: Duration(milliseconds: 3100),
    category: 'epic',
    badge: '浪漫唯美',
    scene: '唯美告白 / 少女心互动 / 治愈问候',
    defaultPrice: 128,
  );

  static const thunder = ChatEffectSticker(
    kind: ChatEffectKind.thunder,
    id: 'thunder',
    tokenName: '雷霆一击',
    title: '雷霆一击',
    subtitle: '量子惊雷 · 碎屏炸场',
    emoji: '⚡',
    primaryColor: Color(0xFF06B6D4),
    secondaryColor: Color(0xFF6366F1),
    duration: Duration(milliseconds: 3100),
    category: 'epic',
    badge: '科幻高能',
    scene: '催回消息 / 傲娇吐槽 / 游戏约战',
    defaultPrice: 118,
    shakeMarks: <double>[0.072, 0.185],
  );

  static const aurora = ChatEffectSticker(
    kind: ChatEffectKind.aurora,
    id: 'aurora',
    tokenName: '极光初雪',
    title: '极光初雪',
    subtitle: '极夜流光 · 漫雪温柔',
    emoji: '❄️',
    primaryColor: Color(0xFF38BDF8),
    secondaryColor: Color(0xFF8B5CF6),
    duration: Duration(milliseconds: 3200),
    category: 'epic',
    badge: '治愈清冷',
    scene: '温柔晚安 / 情绪安抚 / 冬日浪漫',
    defaultPrice: 98,
  );

  // ---- 4 Funny / Prank Star Shop Effects ----

  static const tomato = ChatEffectSticker(
    kind: ChatEffectKind.tomato,
    id: 'tomato',
    tokenName: '满屏烂番茄',
    title: '满屏烂番茄',
    subtitle: '吐槽必杀 · 糊你一脸',
    emoji: '🍅',
    primaryColor: Color(0xFFEF4444),
    secondaryColor: Color(0xFFB91C1C),
    duration: Duration(milliseconds: 3200),
    category: 'funny',
    badge: '恶搞整蛊',
    scene: '朋友吹牛 / 放鸽子 / 群聊起哄吐槽',
    defaultPrice: 88,
    shakeMarks: <double>[0.07, 0.13, 0.195, 0.255, 0.32, 0.38],
  );

  static const poop = ChatEffectSticker(
    kind: ChatEffectKind.poop,
    id: 'poop',
    tokenName: '黄金便便雨',
    title: '黄金便便雨',
    subtitle: '尊贵空投 · 友谊考验',
    emoji: '💩',
    primaryColor: Color(0xFFD97706),
    secondaryColor: Color(0xFF78350F),
    duration: Duration(milliseconds: 3300),
    category: 'funny',
    badge: '沙雕整蛊',
    scene: '损友互怼 / 游戏坑队友 / 欢乐破冰',
    defaultPrice: 88,
  );

  static const hammer = ChatEffectSticker(
    kind: ChatEffectKind.hammer,
    id: 'hammer',
    tokenName: '千吨大锤暴击',
    title: '千吨大锤暴击',
    subtitle: '已读不回 · 物理唤醒',
    emoji: '🔨',
    primaryColor: Color(0xFFF97316),
    secondaryColor: Color(0xFFDC2626),
    duration: Duration(milliseconds: 3000),
    category: 'funny',
    badge: '催命神器',
    scene: '催回消息 / 叫起床 / 敲醒恋爱脑',
    defaultPrice: 98,
    shakeMarks: <double>[0.14, 0.395],
  );

  static const kiss = ChatEffectSticker(
    kind: ChatEffectKind.kiss,
    id: 'kiss',
    tokenName: '狂风大红唇',
    title: '狂风大红唇',
    subtitle: 'MUA爆全屏 · 强制贴贴',
    emoji: '💋',
    primaryColor: Color(0xFFEC4899),
    secondaryColor: Color(0xFFBE123C),
    duration: Duration(milliseconds: 3100),
    category: 'funny',
    badge: '社死恶搞',
    scene: '捉弄死党 / 狂喜感谢 / 社死表白',
    defaultPrice: 98,
    shakeMarks: <double>[0.06, 0.18, 0.30],
  );

  /// All registered effect stickers in display order.
  static const List<ChatEffectSticker> all = <ChatEffectSticker>[
    fireworks,
    hearts,
    jadeMeteor,
    dragon,
    coins,
    butterfly,
    thunder,
    aurora,
    tomato,
    poop,
    hammer,
    kiss,
  ];

  static const List<ChatEffectSticker> freeStickers = <ChatEffectSticker>[
    fireworks,
    hearts,
    jadeMeteor,
  ];

  static const List<ChatEffectSticker> epicStickers = <ChatEffectSticker>[
    dragon,
    coins,
    butterfly,
    thunder,
    aurora,
  ];

  static const List<ChatEffectSticker> funnyStickers = <ChatEffectSticker>[
    tomato,
    poop,
    hammer,
    kiss,
  ];

  static const List<ChatEffectSticker> mallStickers = <ChatEffectSticker>[
    dragon,
    coins,
    butterfly,
    thunder,
    aurora,
    tomato,
    poop,
    hammer,
    kiss,
  ];

  static final Map<String, ChatEffectSticker> _byWireToken = {
    for (final sticker in all) sticker.wireToken: sticker,
  };

  static final Map<String, ChatEffectSticker> _byId = {
    for (final sticker in all)
      if (sticker.id.isNotEmpty) sticker.id: sticker,
  };

  static final Map<String, ChatEffectSticker> _dynamicById = {};
  static final Map<String, ChatEffectSticker> _dynamicByWireToken = {};

  static ChatEffectSticker? builtInById(String id) => _byId[id];

  static bool registerDynamic(ChatEffectSticker sticker) {
    if (sticker.id.isEmpty) return false;
    final prev = _dynamicById[sticker.id];
    if (prev != null &&
        prev.title == sticker.title &&
        prev.tokenName == sticker.tokenName &&
        prev.subtitle == sticker.subtitle &&
        prev.dynamicPackId == sticker.dynamicPackId &&
        prev.defaultPrice == sticker.defaultPrice) {
      return false;
    }
    _dynamicById[sticker.id] = sticker;
    _dynamicByWireToken[sticker.wireToken] = sticker;
    return true;
  }

  static void clearDynamic() {
    _dynamicById.clear();
    _dynamicByWireToken.clear();
  }

  /// All mall stickers including newly hot-published server effect packs.
  static List<ChatEffectSticker> get mallRegistered {
    final out = <ChatEffectSticker>[];
    final seen = <String>{};
    for (final s in mallStickers) {
      out.add(_dynamicById[s.id] ?? s);
      seen.add(s.id);
    }
    for (final entry in _dynamicById.entries) {
      if (seen.add(entry.key)) out.add(entry.value);
    }
    return out;
  }

  static ChatEffectSticker? byId(String id) => _dynamicById[id] ?? _byId[id];

  /// Parses [content] into a [ChatEffectSticker] if it is an exact effect
  /// sticker token (built-in or hot-installed from `effect_packs/`).
  static ChatEffectSticker? parse(String content) {
    final trimmed = content.trim();
    if (!trimmed.startsWith('[特效表情:') || !trimmed.endsWith(']')) {
      return null;
    }
    return _dynamicByWireToken[trimmed] ?? _byWireToken[trimmed];
  }

  /// Replaces an effect sticker wire token with a friendly preview label while
  /// leaving normal chat messages untouched.
  static String formatPreview(String content) {
    final parsed = parse(content);
    return parsed?.previewLabel ?? content;
  }
}

/// Curated everyday emojis for quick insertion into chat text fields.
class ChatEmojiCatalog {
  const ChatEmojiCatalog._();

  static const List<String> common = <String>[
    // 微笑与情绪
    '😀', '😄', '😁', '😆', '😅', '😂', '🤣', '😊',
    '😇', '🙂', '😉', '😌', '😍', '🥰', '😘', '😋',
    '😜', '🤪', '🤩', '🥳', '😎', '🤓', '🤔', '🤭',
    '🤫', '😶', '😏', '😒', '🙄', '😬', '😮', '😲',
    '😳', '🥺', '😢', '😭', '😤', '😠', '🤯', '😴',
    // 比心与互动
    '❤️', '🧡', '💛', '💚', '🩵', '💖', '💘', '💕',
    '👍', '👎', '👏', '🙌', '🤝', '🙏', '💪', '👌',
    '✌️', '🤟', '🫶', '👋', '🫡', '🤗', '🎉', '🎊',
    // 生活与氛围
    '🔥', '✨', '🌟', '💫', '🌈', '☀️', '🌙', '🌸',
    '🌹', '🍀', '🎂', '🍰', '☕️', '🧋', '🍻', '🎁',
  ];
}

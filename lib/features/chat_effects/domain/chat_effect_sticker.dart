import 'package:flutter/material.dart';

/// Extensible registry of full-screen chat effect expressions.
///
/// Each sticker travels over standard text messages (`msgType: 1`) using a
/// readable `[特效表情:<token>]` wire format so no backend or SQL migration is
/// required and older clients still display meaningful text.
enum ChatEffectKind { fireworks, hearts, jadeMeteor }

class ChatEffectSticker {
  const ChatEffectSticker({
    required this.kind,
    required this.tokenName,
    required this.title,
    required this.subtitle,
    required this.emoji,
    required this.primaryColor,
    required this.secondaryColor,
    required this.duration,
  });

  final ChatEffectKind kind;
  final String tokenName;
  final String title;
  final String subtitle;
  final String emoji;
  final Color primaryColor;
  final Color secondaryColor;
  final Duration duration;

  /// Canonical wire content stored in `msgContent`.
  String get wireToken => '[特效表情:$tokenName]';

  /// Short label for conversation previews and quote snippets.
  String get previewLabel => '$emoji [$title]';

  static const fireworks = ChatEffectSticker(
    kind: ChatEffectKind.fireworks,
    tokenName: '烟花盛放',
    title: '璀璨烟花',
    subtitle: '绚烂礼花 · 全屏绽放',
    emoji: '🎆',
    primaryColor: Color(0xFFF59E0B),
    secondaryColor: Color(0xFFFF5B79),
    duration: Duration(milliseconds: 2800),
  );

  static const hearts = ChatEffectSticker(
    kind: ChatEffectKind.hearts,
    tokenName: '漫天爱心',
    title: '漫天爱心',
    subtitle: '心动满屏 · 浪漫飘浮',
    emoji: '💖',
    primaryColor: Color(0xFFFF4D6D),
    secondaryColor: Color(0xFFFF8FA3),
    duration: Duration(milliseconds: 2900),
  );

  static const jadeMeteor = ChatEffectSticker(
    kind: ChatEffectKind.jadeMeteor,
    tokenName: '玉璃流星',
    title: '玉璃流星',
    subtitle: '青翠流光 · 星雨划夜',
    emoji: '🌠',
    primaryColor: Color(0xFF07C160),
    secondaryColor: Color(0xFF0EA5E9),
    duration: Duration(milliseconds: 2700),
  );

  /// All registered effect stickers in display order. Add future effect
  /// expressions here to automatically surface them in the panel and parser.
  static const List<ChatEffectSticker> all = <ChatEffectSticker>[
    fireworks,
    hearts,
    jadeMeteor,
  ];

  static final Map<String, ChatEffectSticker> _byWireToken = {
    for (final sticker in all) sticker.wireToken: sticker,
  };

  /// Parses [content] into a [ChatEffectSticker] if it is an exact effect
  /// sticker token.
  static ChatEffectSticker? parse(String content) {
    final trimmed = content.trim();
    if (!trimmed.startsWith('[特效表情:') || !trimmed.endsWith(']')) {
      return null;
    }
    return _byWireToken[trimmed];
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

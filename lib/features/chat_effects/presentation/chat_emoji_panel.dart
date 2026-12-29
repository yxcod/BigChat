import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../shared/widgets/jade_glass_scaffold.dart';
import '../../star_shop/skin.dart';
import '../domain/chat_effect_sticker.dart';

/// Jade Glass bottom emoji & full-screen effect sticker picker panel.
class ChatEmojiPanel extends StatefulWidget {
  const ChatEmojiPanel({
    super.key,
    required this.onEmojiSelected,
    required this.onBackspace,
    required this.onEffectSelected,
  });

  final ValueChanged<String> onEmojiSelected;
  final VoidCallback onBackspace;
  final ValueChanged<ChatEffectSticker> onEffectSelected;

  @override
  State<ChatEmojiPanel> createState() => _ChatEmojiPanelState();
}

class _ChatEmojiPanelState extends State<ChatEmojiPanel> {
  static final List<String> _recentEmojis = <String>[];
  int _tabIndex = 0; // 0 = 常用表情, 1 = 特效表情

  void _pickEmoji(String emoji) {
    HapticFeedback.selectionClick();
    _recentEmojis.remove(emoji);
    _recentEmojis.insert(0, emoji);
    if (_recentEmojis.length > 8) _recentEmojis.removeLast();
    widget.onEmojiSelected(emoji);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return SafeArea(
      top: false,
      child: Container(
        key: const ValueKey('chat_emoji_panel'),
        height: 274,
        margin: const EdgeInsets.fromLTRB(12, 4, 12, 10),
        decoration: BoxDecoration(
          color: palette.glassCardBg,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: palette.glassCardBorder, width: 1),
          boxShadow: [
            BoxShadow(
              color: palette.glassShadow,
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
              child: Row(
                children: [
                  _TabPill(
                    key: const ValueKey('emoji_tab_common'),
                    label: '常用表情',
                    icon: Icons.sentiment_satisfied_alt_rounded,
                    selected: _tabIndex == 0,
                    onTap: () {
                      if (_tabIndex != 0) {
                        HapticFeedback.selectionClick();
                        setState(() => _tabIndex = 0);
                      }
                    },
                  ),
                  const SizedBox(width: 8),
                  _TabPill(
                    key: const ValueKey('emoji_tab_effects'),
                    label: '特效表情',
                    icon: Icons.auto_awesome_rounded,
                    selected: _tabIndex == 1,
                    highlight: true,
                    onTap: () {
                      if (_tabIndex != 1) {
                        HapticFeedback.selectionClick();
                        setState(() => _tabIndex = 1);
                      }
                    },
                  ),
                  const Spacer(),
                  if (_tabIndex == 0)
                    Tooltip(
                      message: '删除',
                      child: Material(
                        color: palette.softChipBg,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          key: const ValueKey('emoji_backspace_button'),
                          borderRadius: BorderRadius.circular(14),
                          onTap: () {
                            HapticFeedback.selectionClick();
                            widget.onBackspace();
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 6,
                            ),
                            child: Icon(
                              Icons.backspace_outlined,
                              size: 18,
                              color: palette.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Divider(
              height: 1,
              indent: 12,
              endIndent: 12,
              color: palette.divider,
            ),
            Expanded(
              child: _tabIndex == 0
                  ? _buildCommonGrid(palette)
                  : _buildEffectGrid(palette),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCommonGrid(JadeGlassPalette palette) {
    return CustomScrollView(
      slivers: [
        if (_recentEmojis.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
              child: Text(
                '最近使用',
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            sliver: SliverGrid(
              delegate: SliverChildBuilderDelegate(
                (context, index) => _EmojiCell(
                  emoji: _recentEmojis[index],
                  onTap: () => _pickEmoji(_recentEmojis[index]),
                ),
                childCount: _recentEmojis.length,
              ),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 8,
                mainAxisSpacing: 2,
                crossAxisSpacing: 2,
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
              child: Text(
                '全部表情',
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 12),
          sliver: SliverGrid(
            delegate: SliverChildBuilderDelegate(
              (context, index) => _EmojiCell(
                emoji: ChatEmojiCatalog.common[index],
                onTap: () => _pickEmoji(ChatEmojiCatalog.common[index]),
              ),
              childCount: ChatEmojiCatalog.common.length,
            ),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 8,
              mainAxisSpacing: 2,
              crossAxisSpacing: 2,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEffectGrid(JadeGlassPalette palette) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.auto_awesome_rounded,
                size: 14,
                color: palette.accentIcon,
              ),
              const SizedBox(width: 5),
              Text(
                '点击即发 · 对方屏幕自动绽放全屏动画',
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: Row(
              children: [
                for (var i = 0; i < ChatEffectSticker.all.length; i++) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Expanded(
                    child: _EffectStickerTile(
                      sticker: ChatEffectSticker.all[i],
                      onTap: () {
                        HapticFeedback.mediumImpact();
                        widget.onEffectSelected(ChatEffectSticker.all[i]);
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '更多创意全屏特效持续上新中',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: palette.textSecondary.withValues(alpha: 0.72),
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}

class _TabPill extends StatelessWidget {
  const _TabPill({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.highlight = false,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final bool highlight;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final skin = ShopSkin.of(context);
    final grad = skin.suite != 0
        ? [skin.spec.accentLight, skin.spec.accentEndLight]
        : const [Color(0xFF07C160), Color(0xFF10B981)];
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: selected
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: grad,
              )
            : null,
        color: selected ? null : palette.softChipBg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6.5),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 16,
                  color: selected
                      ? Colors.white
                      : (highlight ? palette.accentIcon : palette.textSecondary),
                ),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: TextStyle(
                    color: selected ? Colors.white : palette.textPrimary,
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmojiCell extends StatelessWidget {
  const _EmojiCell({required this.emoji, required this.onTap});

  final String emoji;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Center(
          child: Text(emoji, style: const TextStyle(fontSize: 25)),
        ),
      ),
    );
  }
}

class _EffectStickerTile extends StatelessWidget {
  const _EffectStickerTile({required this.sticker, required this.onTap});

  final ChatEffectSticker sticker;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            sticker.primaryColor.withValues(alpha: palette.isDark ? 0.25 : 0.14),
            sticker.secondaryColor.withValues(alpha: palette.isDark ? 0.16 : 0.08),
          ],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: sticker.primaryColor.withValues(
            alpha: palette.isDark ? 0.40 : 0.28,
          ),
          width: 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey('effect_sticker_${sticker.kind.name}'),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: palette.glassCardBg,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: sticker.primaryColor.withValues(alpha: 0.22),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    sticker.emoji,
                    style: const TextStyle(fontSize: 26),
                  ),
                ),
                const SizedBox(height: 9),
                Text(
                  sticker.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  sticker.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 10.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

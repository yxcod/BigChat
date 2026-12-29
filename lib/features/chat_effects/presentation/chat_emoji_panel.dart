import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../shared/widgets/app_modal.dart';
import '../../../shared/widgets/jade_glass_scaffold.dart';
import '../../star_shop/shop.dart';
import '../../star_shop/shop_page.dart';
import '../../star_shop/skin.dart';
import '../data/effect_pack_manager.dart';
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

  Future<void> _promptUnlockEffect(ChatEffectSticker sticker) async {
    final goShop = await showAppSheet<bool>(
          context: context,
          builder: (ctx) => AppSheet(
            title: Text('解锁「${sticker.title}」'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${sticker.subtitle} · 商城售价 ${sticker.defaultPrice} 枚星贝（永久拥有，发送后对方无需购买即可观看完整全屏特效）。',
                  style: const TextStyle(height: 1.5),
                ),
                if (sticker.scene.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    '适用场景：${sticker.scene}',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: JadeGlassPalette.of(ctx).textSecondary,
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              AppModalAction(
                onPressed: () => Navigator.pop(ctx, false),
                secondary: true,
                child: const Text('暂不解锁'),
              ),
              AppModalAction(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('去星贝商城试看/解锁'),
              ),
            ],
          ),
        ) ??
        false;
    if (goShop && mounted) {
      await openStarShop(
        context,
        settings: false,
        initialChannel: StarShopChannel.effects,
      );
    }
  }

  Widget _buildEffectGrid(JadeGlassPalette palette) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        Wardrobe.ownedEffects,
        EffectPackManager.instance.revision,
      ]),
      builder: (context, _) {
        final ownedIds = Wardrobe.ownedEffects.value;
        final mallAll = ChatEffectSticker.mallRegistered;
        final ordered = <ChatEffectSticker>[
          ...ChatEffectSticker.freeStickers,
          ...mallAll.where((s) => ownedIds.contains(s.id)),
          ...mallAll.where((s) => !ownedIds.contains(s.id)),
        ];
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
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
                  Expanded(
                    child: Text(
                      '点击即发 · 对方屏幕自动绽放全屏动画',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => openStarShop(
                      context,
                      settings: false,
                      initialChannel: StarShopChannel.effects,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      child: Text(
                        '商城更多 ›',
                        style: TextStyle(
                          color: palette.accentIcon,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: GridView.builder(
                  padding: const EdgeInsets.only(bottom: 4),
                  itemCount: ordered.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 0.96,
                  ),
                  itemBuilder: (context, index) {
                    final sticker = ordered[index];
                    final unlocked =
                        sticker.isFree || ownedIds.contains(sticker.id);
                    return _EffectStickerTile(
                      sticker: sticker,
                      unlocked: unlocked,
                      onTap: () {
                        if (unlocked) {
                          HapticFeedback.mediumImpact();
                          widget.onEffectSelected(sticker);
                        } else {
                          HapticFeedback.selectionClick();
                          _promptUnlockEffect(sticker);
                        }
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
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
  const _EffectStickerTile({
    required this.sticker,
    required this.unlocked,
    required this.onTap,
  });

  final ChatEffectSticker sticker;
  final bool unlocked;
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
            sticker.primaryColor.withValues(
              alpha: palette.isDark
                  ? (unlocked ? 0.25 : 0.14)
                  : (unlocked ? 0.14 : 0.08),
            ),
            sticker.secondaryColor.withValues(
              alpha: palette.isDark
                  ? (unlocked ? 0.16 : 0.08)
                  : (unlocked ? 0.08 : 0.04),
            ),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: sticker.primaryColor.withValues(
            alpha: palette.isDark
                ? (unlocked ? 0.42 : 0.22)
                : (unlocked ? 0.30 : 0.16),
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
          child: Stack(
            children: [
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 7,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: palette.glassCardBg,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: sticker.primaryColor.withValues(
                                alpha: unlocked ? 0.22 : 0.10,
                              ),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        alignment: Alignment.center,
                        child: Opacity(
                          opacity: unlocked ? 1.0 : 0.72,
                          child: Builder(
                            builder: (_) {
                              final packThumb = EffectPackManager.instance
                                  .thumbFile(sticker.id);
                              if (packThumb != null) {
                                return Padding(
                                  padding: const EdgeInsets.all(3),
                                  child: Image.file(
                                    packThumb,
                                    fit: BoxFit.contain,
                                    errorBuilder: (_, _, _) => Text(
                                      sticker.emoji,
                                      style: const TextStyle(fontSize: 22),
                                    ),
                                  ),
                                );
                              }
                              if (sticker.assetPath != null) {
                                return Padding(
                                  padding: const EdgeInsets.all(3),
                                  child: Image.asset(
                                    sticker.assetPath!,
                                    fit: BoxFit.contain,
                                    errorBuilder: (_, _, _) => Text(
                                      sticker.emoji,
                                      style: const TextStyle(fontSize: 22),
                                    ),
                                  ),
                                );
                              }
                              return Text(
                                sticker.emoji,
                                style: const TextStyle(fontSize: 22),
                              );
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        sticker.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        unlocked
                            ? (sticker.isFree ? '免费' : '已解锁')
                            : '${sticker.defaultPrice} 星贝',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: unlocked
                              ? palette.accentIcon
                              : palette.textSecondary,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (!unlocked)
                Positioned(
                  top: 5,
                  right: 5,
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.48),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.lock_rounded,
                      size: 11,
                      color: Colors.white,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

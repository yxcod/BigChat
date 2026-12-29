import 'package:flutter/material.dart';

import '../../shared/widgets/jade_glass_scaffold.dart';
import '../star_shop/skin.dart';
import 'game_icon.dart';
import 'game_room.dart';
import 'game_session.dart';

class GameCatalogView extends StatelessWidget {
  const GameCatalogView({super.key, required this.onSelect});

  final ValueChanged<BuiltInGame> onSelect;

  @override
  Widget build(BuildContext context) {
    final session = GameSession.current;
    final palette = JadeGlassPalette.of(context);
    return SafeArea(
      top: false,
      child: LayoutBuilder(
        builder: (context, bounds) {
          final compact = bounds.maxHeight < 420;
          final narrow = bounds.maxWidth < 360;
          final inset = narrow ? 10.0 : 12.0;
          final iconSize = compact
              ? 44.0
              : narrow
              ? 48.0
              : 54.0;
          final games = BuiltInGame.catalog.values.toList(growable: false);
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListenableBuilder(
                listenable: session,
                builder: (context, _) => SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    inset,
                    compact ? 6 : 6,
                    inset,
                    24,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!compact) ...[
                        _CatalogHeader(palette: palette),
                        const SizedBox(height: 12),
                      ],
                      for (var i = 0; i < games.length; i++) ...[
                        if (i > 0) const SizedBox(height: 10),
                        _GameEntry(
                          game: games[i],
                          active: session.game?.id == games[i].id,
                          room: session.room,
                          palette: palette,
                          iconSize: iconSize,
                          compact: compact,
                          onTap: () => onSelect(games[i]),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _CatalogHeader extends StatelessWidget {
  const _CatalogHeader({required this.palette});

  final JadeGlassPalette palette;

  @override
  Widget build(BuildContext context) {
    final skin = ShopSkin.of(context);
    final suite = skin.suite;
    final spec = skin.spec;
    final headerGrad = suite != 0
        ? spec.balanceGradient
        : (palette.isDark
              ? const [Color(0xFF0A3D2C), Color(0xFF0D5940), Color(0xFF0F766E)]
              : const [Color(0xFF059669), Color(0xFF10B981), Color(0xFF2DD4BF)]);
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: const [0, 0.56, 1],
          colors: headerGrad,
        ),
        border: suite != 0
            ? Border.all(
                color: spec.highlight.withValues(alpha: 0.45),
                width: 1,
              )
            : null,
        boxShadow: [
          BoxShadow(
            color: headerGrad.first.withValues(
              alpha: palette.isDark ? 0.34 : 0.24,
            ),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          if (suite != 0)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    image: DecorationImage(
                      image: wallImageProvider(suite),
                      fit: BoxFit.cover,
                      opacity: 0.34,
                    ),
                  ),
                ),
              ),
            ),
          if (suite != 0)
            Positioned.fill(
              child: IgnorePointer(
                child: ShopSuiteAmbientLayer(suite: suite, intensity: 0.75),
              ),
            ),
          Positioned(
            right: -18,
            top: -24,
            child: IgnorePointer(
              child: Container(
                width: 136,
                height: 136,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      Colors.white.withValues(alpha: 0.26),
                      Colors.white.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            right: 20,
            bottom: -30,
            child: IgnorePointer(
              child: Container(
                width: 102,
                height: 102,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      const Color(0xFFA7F3D0).withValues(alpha: 0.28),
                      const Color(0xFFA7F3D0).withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text(
                          '✦ 内置休闲对战',
                          style: TextStyle(
                            color: Color(0xFFECFDF5),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        '全信游戏',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                          color: Colors.white,
                          height: 1.15,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '单人练习 · 随时邀友开房对战',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: const Color(0xFFECFDF5).withValues(alpha: 0.9),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(17),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.25),
                      width: 1,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.auto_awesome_rounded,
                    color: Colors.white,
                    size: 26,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GameEntry extends StatelessWidget {
  const _GameEntry({
    required this.game,
    required this.active,
    required this.room,
    required this.palette,
    required this.iconSize,
    required this.compact,
    required this.onTap,
  });

  final BuiltInGame game;
  final bool active, compact;
  final GameRoom? room;
  final JadeGlassPalette palette;
  final double iconSize;
  final VoidCallback onTap;

  String get subtitle {
    if (!active) return game.description;
    final current = room;
    if (current == null) return '单人对局中';
    if (current.readOnly) return '对局已结束';
    if (current.phase == 'waiting') {
      final invite = current.invite;
      final status = invite.count < invite.capacity ? '等待好友' : '等待准备';
      return '$status · ${invite.count}/${invite.capacity} 人';
    }
    return '好友对局中';
  }

  @override
  Widget build(BuildContext context) {
    return JadeGlassCard(
      radius: 18,
      child: Material(
        color: Colors.transparent,
        child: Semantics(
          button: true,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 13,
                vertical: compact ? 10 : 13,
              ),
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(iconSize * .24),
                        boxShadow: [
                          BoxShadow(
                            color: palette.glassShadow,
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: GameIcon(game, size: iconSize),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                game.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: palette.textPrimary,
                                ),
                              ),
                            ),
                            if (active) ...[
                              const SizedBox(width: 6),
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: palette.accentIcon,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        LayoutBuilder(
                          builder: (context, bounds) {
                            final split =
                                bounds.maxWidth <
                                MediaQuery.textScalerOf(context).scale(12.5) *
                                    10;
                            return Text(
                              split
                                  ? subtitle.replaceFirst(' · ', '\n')
                                  : subtitle,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: active
                                    ? FontWeight.w500
                                    : FontWeight.w400,
                                color: active
                                    ? palette.accentIcon
                                    : palette.textSecondary,
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  if (active) ...[
                    const SizedBox(width: 10),
                    Builder(
                      builder: (context) {
                        final skin = ShopSkin.of(context);
                        final btnGrad = skin.suite != 0
                            ? [skin.spec.accentLight, skin.spec.accentEndLight]
                            : const [Color(0xFF07C160), Color(0xFF10B981)];
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(colors: btnGrad),
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: [
                              BoxShadow(
                                color: btnGrad.first.withValues(
                                  alpha: palette.isDark ? 0.26 : 0.28,
                                ),
                                blurRadius: 10,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Text(
                            room?.readOnly == true ? '查看' : '继续',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                              color: Colors.white,
                            ),
                          ),
                        );
                      },
                    ),
                  ] else ...[
                    const SizedBox(width: 6),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: palette.textSecondary,
                      size: 20,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

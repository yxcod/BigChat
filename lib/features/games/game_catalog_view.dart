import 'package:flutter/material.dart';

import '../../app/theme/app_theme_context.dart';
import 'game_icon.dart';
import 'game_room.dart';
import 'game_session.dart';

class GameCatalogView extends StatelessWidget {
  const GameCatalogView({super.key, required this.onSelect});

  final ValueChanged<BuiltInGame> onSelect;

  @override
  Widget build(BuildContext context) {
    final session = GameSession.current;
    return SafeArea(
      top: false,
      child: LayoutBuilder(
        builder: (context, bounds) {
          final compact = bounds.maxHeight < 420;
          final narrow = bounds.maxWidth < 360;
          final inset = narrow ? 12.0 : 16.0;
          final iconSize = compact
              ? 44.0
              : narrow
              ? 50.0
              : 58.0;
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  inset,
                  compact ? 8 : 16,
                  inset,
                  24,
                ),
                children: [
                  if (!compact) ...[
                    const _CatalogHeader(),
                    const SizedBox(height: 16),
                  ],
                  Material(
                    color: context.appSurface,
                    borderRadius: BorderRadius.circular(20),
                    clipBehavior: Clip.antiAlias,
                    child: ListenableBuilder(
                      listenable: session,
                      builder: (context, _) => Column(
                        children: [
                          for (final (index, game)
                              in BuiltInGame.catalog.values.indexed) ...[
                            if (index > 0)
                              Divider(
                                color: context.appDivider,
                                height: 1,
                                thickness: 1,
                                indent: inset * 2 + iconSize,
                                endIndent: inset,
                              ),
                            _GameEntry(
                              game: game,
                              active: session.game?.id == game.id,
                              room: session.room,
                              inset: inset,
                              iconSize: iconSize,
                              compact: compact,
                              onTap: () => onSelect(game),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _CatalogHeader extends StatelessWidget {
  const _CatalogHeader();

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 140),
        child: AspectRatio(
          aspectRatio: 3,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(
                'assets/games/shared/catalog.webp',
                fit: BoxFit.contain,
                alignment: Alignment.centerRight,
                excludeFromSemantics: true,
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Color(0xff101b54),
                      Color(0xff101b54),
                      Color(0x00101b54),
                    ],
                    stops: [0, .31, .43],
                  ),
                ),
              ),
              const FractionallySizedBox(
                alignment: Alignment(-.84, 0),
                widthFactor: .34,
                child: FittedBox(
                  alignment: Alignment.centerLeft,
                  fit: BoxFit.scaleDown,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '全信游戏',
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 2,
                          color: Colors.white,
                        ),
                      ),
                      SizedBox(height: 8),
                      Text(
                        '单人练习 · 邀友对战',
                        style: TextStyle(
                          fontSize: 14,
                          color: Color(0xffdeebff),
                        ),
                      ),
                    ],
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

class _GameEntry extends StatelessWidget {
  const _GameEntry({
    required this.game,
    required this.active,
    required this.room,
    required this.inset,
    required this.iconSize,
    required this.compact,
    required this.onTap,
  });

  final BuiltInGame game;
  final bool active, compact;
  final GameRoom? room;
  final double inset, iconSize;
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
    final accent = context.isDarkMode
        ? const Color(0xff66e1a6)
        : const Color(0xff087543);
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: inset,
            vertical: compact ? 10 : 20,
          ),
          child: Row(
            children: [
              ExcludeSemantics(child: GameIcon(game, size: iconSize)),
              SizedBox(width: inset),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      game.name,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: context.appTextPrimary,
                      ),
                    ),
                    const SizedBox(height: 5),
                    LayoutBuilder(
                      builder: (context, bounds) {
                        final split =
                            bounds.maxWidth <
                            MediaQuery.textScalerOf(context).scale(13) * 10;
                        return Text(
                          split ? subtitle.replaceFirst(' · ', '\n') : subtitle,
                          style: TextStyle(
                            fontSize: 13,
                            color: active ? accent : context.appTextSecondary,
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
              if (active) ...[
                const SizedBox(width: 8),
                DecoratedBox(
                  decoration: ShapeDecoration(
                    color: accent,
                    shape: const StadiumBorder(),
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: inset,
                      vertical: 8,
                    ),
                    child: Text(
                      room?.readOnly == true ? '查看' : '继续',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                        color: context.appSurface,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

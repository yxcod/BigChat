import 'star_shell.dart';
import 'package:flutter/material.dart';

import '../../app/theme/app_theme_context.dart';
import '../../features/star_shop/skin.dart';
import '../../features/star_shop/themed_icons.dart';
import 'jade_glass_scaffold.dart';

const chatChromeBackgroundColor = Colors.white;
const chatChromeDividerColor = Color(0xFFE8E8E8);

class ChatMoreActionsSheet extends StatelessWidget {
  const ChatMoreActionsSheet({
    super.key,
    this.onSelected,
    this.onTransfer,
    this.onCircle,
    this.pointsLabel,
  });
  final VoidCallback? onTransfer;
  final VoidCallback? onCircle;
  final String? pointsLabel;

  final ValueChanged<ChatMoreActionType>? onSelected;

  @override
  Widget build(BuildContext context) {
    void select(ChatMoreActionType type) {
      final callback = onSelected;
      if (callback != null) {
        callback(type);
      } else {
        Navigator.pop(context, type);
      }
    }

    final dark = context.isDarkMode;
    final palette = JadeGlassPalette.of(context);
    final skin = ShopSkin.of(context);
    final spec = skin.spec;
    final mist = dark ? spec.mistDark : spec.mistLight;
    final actions = [
      _GlassAction(
        '照片/视频',
        Icons.photo_outlined,
        () => select(ChatMoreActionType.gallery),
      ),
      _GlassAction(
        '拍摄',
        Icons.camera_alt_outlined,
        () => select(ChatMoreActionType.capture),
        themedIcon: ShopThemedIconKind.camera,
      ),
      _GlassAction(
        '位置',
        Icons.location_on_outlined,
        () => select(ChatMoreActionType.location),
        themedIcon: ShopThemedIconKind.nearby,
      ),
      _GlassAction(
        '文件',
        Icons.folder_outlined,
        () => select(ChatMoreActionType.file),
      ),
      if (pointsLabel != null)
        _GlassAction(
          pointsLabel!,
          null,
          () => select(ChatMoreActionType.points),
        ),
      if (onCircle != null)
        _GlassAction(
          '群互动',
          Icons.auto_awesome_mosaic_rounded,
          onCircle!,
          hint: '群投票、接龙、公告与群游戏',
        ),
      if (onTransfer != null)
        _GlassAction(
          '快速传输',
          Icons.wifi_tethering_rounded,
          onTransfer!,
          hint: '同一 Wi-Fi 直传，记录仅存本机',
        ),
    ];
    return Material(
      color: palette.pageBg,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: palette.glassCardBorder)),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              mist.first,
              palette.pageBg,
              mist.last,
            ],
          ),
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .4,
          ),
          child: SingleChildScrollView(
            primary: false,
            child: SafeArea(
              top: false,
              minimum: const EdgeInsets.fromLTRB(14, 18, 14, 22),
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = constraints.maxWidth < 260 ? 3 : 4;
                      final cellWidth = constraints.maxWidth / columns;
                      return Wrap(
                        alignment: WrapAlignment.start,
                        runSpacing: 14,
                        children: [
                          for (final action in actions)
                            SizedBox(width: cellWidth, child: action),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GlassAction extends StatelessWidget {
  const _GlassAction(
    this.label,
    this.icon,
    this.onTap, {
    this.hint,
    this.themedIcon,
  });

  final String label;
  final IconData? icon;
  final VoidCallback onTap;
  final String? hint;
  final ShopThemedIconKind? themedIcon;

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final skin = ShopSkin.of(context);
    final spec = skin.spec;
    final dark = palette.isDark;
    return Semantics(
      button: true,
      hint: hint,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: skin.suite != 0
                          ? spec.highlight.withValues(alpha: dark ? 0.36 : 0.65)
                          : (dark
                                ? const Color(0x42ffffff)
                                : const Color(0xebffffff)),
                      width: 1.1,
                    ),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: dark
                          ? [
                              Color.alphaBlend(
                                spec.accentDark.withValues(alpha: 0.20),
                                spec.darkBg,
                              ),
                              Color.alphaBlend(
                                spec.deep.withValues(alpha: 0.45),
                                spec.darkBg,
                              ),
                            ]
                          : [
                              Colors.white,
                              Color.alphaBlend(
                                spec.lightBg.withValues(alpha: 0.72),
                                Colors.white,
                              ),
                            ],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: skin.suite != 0
                            ? spec
                                  .accent(dark)
                                  .withValues(alpha: dark ? 0.20 : 0.12)
                            : palette.glassShadow,
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: icon == null
                      ? const Center(child: StarShell(size: 34, animate: true))
                      : themedIcon != null
                      ? Center(
                          child: ShopThemedIcon(
                            kind: themedIcon!,
                            fallback: icon!,
                            size: 26,
                            color: palette.accentIcon,
                          ),
                        )
                      : Icon(
                          icon,
                          size: 26,
                          color: palette.accentIcon,
                        ),
                ),
                const SizedBox(height: 7),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      color: context.appTextPrimary,
                      fontSize: 12.5,
                      height: 1.35,
                      fontWeight: FontWeight.w500,
                    ),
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

enum ChatMoreActionType { gallery, capture, location, file, points }

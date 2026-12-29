import 'package:flutter_base/features/star_shop/skin.dart';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app/theme/app_theme_context.dart';
import '../../features/settings/data/app_settings_repository.dart';
import '../../utils/gloabl.dart';
import 'jade_glass_effects.dart';
import 'jade_glass_scaffold.dart';

class ChatBackground extends StatefulWidget {
  const ChatBackground({super.key, required this.child, this.repository, this.peer, this.group});

  final String? peer;
  final int? group;

  final Widget child;
  final AppSettingsRepository? repository;

  @override
  State<ChatBackground> createState() => _ChatBackgroundState();
}

class _ChatBackgroundState extends State<ChatBackground> {
  static const _defaultLightWallpaper = 'assets/images/chat/jade_silk_light.webp';
  static const _defaultDarkWallpaper = 'assets/images/chat/jade_silk_dark.webp';

  String _localPath = '';

  @override
  void initState() {
    super.initState();
    _loadBackground();
  }

  Future<void> _loadBackground() async {
    final repository =
        widget.repository ??
        AppSettingsRepository(ownerId: GlobalUtil().userName ?? '');
    final configuredPath = (await repository.load()).chatBackgroundPath;
    final canUseLocalFile =
        !kIsWeb &&
        configuredPath.isNotEmpty &&
        await File(configuredPath).exists();
    if (!mounted || !canUseLocalFile) return;
    setState(() => _localPath = configuredPath);
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final wall = ShopSkin.of(context).look[1];
    final hasCustomFile = wall == 0 && _localPath.isNotEmpty;
    final ImageProvider<Object> provider = hasCustomFile
        ? FileImage(File(_localPath))
        : wall != 0
        ? wallImageProvider(wall)
        : AssetImage(
            context.isDarkMode ? _defaultDarkWallpaper : _defaultLightWallpaper,
          );

    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: palette.pageBg,
                  image: DecorationImage(
                    image: provider,
                    fit: BoxFit.cover,
                    filterQuality: FilterQuality.high,
                    isAntiAlias: true,
                    opacity: hasCustomFile
                        ? (context.isDarkMode ? 0.22 : 0.34)
                        : 1.0,
                  ),
                ),
              ),
            ),
          ),
        ),
        if (!hasCustomFile && wall == 0)
          Positioned.fill(
            child: JadeAmbientBackdrop(palette: palette, intensity: 0.62),
          )
        else if (!hasCustomFile && wall != 0)
          Positioned.fill(
            child: ShopSuiteAmbientLayer(suite: wall, intensity: 0.72),
          ),
        PeerLooks(peer: widget.peer, group: widget.group, child: widget.child),
      ],
    );
  }
}

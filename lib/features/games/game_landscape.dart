import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// The title and game can overlap, or a chat invite can open the game alone.
/// Restore the app's system-controlled orientation once both routes are gone.
class GameLandscape extends StatefulWidget {
  const GameLandscape({super.key, required this.child});
  final Widget child;

  @override
  State<GameLandscape> createState() => _GameLandscapeState();
}

class _GameLandscapeState extends State<GameLandscape> {
  static int _routes = 0;

  @override
  void initState() {
    super.initState();
    if (++_routes == 1) {
      unawaited(
        SystemChrome.setPreferredOrientations(const [
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]),
      );
    }
  }

  @override
  void dispose() {
    if (--_routes == 0) {
      unawaited(SystemChrome.setPreferredOrientations(const []));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

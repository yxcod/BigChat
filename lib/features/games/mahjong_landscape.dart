import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// The title and table can overlap, or a chat invite can open the table alone.
/// Restore the app's system-controlled orientation once both routes are gone.
class MahjongLandscape extends StatefulWidget {
  const MahjongLandscape({super.key, required this.child});
  final Widget child;

  @override
  State<MahjongLandscape> createState() => _MahjongLandscapeState();
}

class _MahjongLandscapeState extends State<MahjongLandscape> {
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

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The lettering stays sharp at every viewport size and remains accessible.
class BugHunterCover extends StatelessWidget {
  const BugHunterCover({required this.onEnter, super.key});

  final VoidCallback? onEnter;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xff090a26),
        body: LayoutBuilder(
          builder: (context, box) {
            final portrait = box.maxHeight > box.maxWidth;
            final inset = MediaQuery.viewPaddingOf(context);
            final width = box.maxWidth;
            final height = box.maxHeight;
            return Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(
                  'assets/games/bug_hunter/cover.webp',
                  fit: BoxFit.cover,
                  alignment: portrait
                      ? const Alignment(.48, 0)
                      : const Alignment(-.35, -.32),
                  excludeFromSemantics: true,
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: portrait
                          ? Alignment.bottomCenter
                          : Alignment.centerLeft,
                      end: portrait
                          ? Alignment.topCenter
                          : Alignment.centerRight,
                      colors: const [
                        Color(0xe809082c),
                        Color(0x880d0a34),
                        Color(0x0009082c),
                      ],
                      stops: const [0, .26, .57],
                    ),
                  ),
                ),
                Positioned(
                  left: portrait ? width * .13 : width * .055,
                  width: portrait ? width * .74 : width * .33,
                  top: portrait ? height * .55 : height * .18,
                  bottom: portrait ? inset.bottom + 24 : height * .16,
                  child: FittedBox(
                    fit: BoxFit.contain,
                    child: MediaQuery.withNoTextScaling(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const _TitleMark(),
                          const SizedBox(height: 56),
                          _LaunchButton(onEnter: onEnter),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: inset.left + 10,
                  top: inset.top + 10,
                  child: IconButton(
                    tooltip: '返回游戏列表',
                    style: IconButton.styleFrom(
                      backgroundColor: const Color(0x7a0b1137),
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Color(0x6672dfff)),
                    ),
                    onPressed: () => Navigator.maybePop(context),
                    icon: const Icon(Icons.chevron_left_rounded, size: 28),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _TitleMark extends StatelessWidget {
  const _TitleMark();

  Widget _letters(String text, List<Color> colors) {
    const style = TextStyle(
      fontSize: 100,
      height: 1.15,
      fontWeight: FontWeight.w900,
      letterSpacing: -4,
      inherit: false,
    );
    return Stack(
      children: [
        Text(
          text,
          style: style.copyWith(
            foreground: Paint()
              ..style = PaintingStyle.stroke
              ..strokeJoin = StrokeJoin.round
              ..strokeWidth = 11
              ..color = const Color(0xff14164d),
            shadows: const [
              Shadow(offset: Offset(0, 9), color: Color(0xff3553af)),
              Shadow(
                offset: Offset(0, 14),
                blurRadius: 16,
                color: Color(0xff05062c),
              ),
            ],
          ),
        ),
        ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: colors,
            stops: const [0, .52, .54, 1],
          ).createShader,
          child: Text(
            text,
            style: style.copyWith(
              color: Colors.white,
              shadows: const [Shadow(offset: Offset(0, 1), blurRadius: 2)],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '消灭 BUG · 星伴远征',
      header: true,
      excludeSemantics: true,
      child: Transform(
        alignment: Alignment.center,
        transform: Matrix4.skewX(-.14)..rotateZ(-.055),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _letters('消灭', const [
                  Colors.white,
                  Colors.white,
                  Color(0xff96edff),
                  Color(0xff38bfff),
                ]),
                const SizedBox(width: 12),
                _letters('BUG', const [
                  Color(0xfffff6c4),
                  Color(0xffffe46f),
                  Color(0xffffbb36),
                  Color(0xffff7716),
                ]),
              ],
            ),
            const SizedBox(height: 16),
            const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _Wing(),
                Padding(
                  padding: EdgeInsets.only(left: 24, right: 12),
                  child: Text(
                    '星伴远征',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 38,
                      letterSpacing: 12,
                      color: Colors.white,
                      shadows: [
                        Shadow(color: Color(0xff19cdff), blurRadius: 14),
                      ],
                    ),
                  ),
                ),
                _Wing(reverse: true),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Wing extends StatelessWidget {
  const _Wing({this.reverse = false});
  final bool reverse;

  @override
  Widget build(BuildContext context) {
    return Transform.flip(
      flipX: reverse,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 68,
            height: 3,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0x004ae7ff), Color(0xff4ae7ff)],
              ),
            ),
          ),
          const Icon(
            Icons.auto_awesome_rounded,
            color: Color(0xff90f9ff),
            size: 24,
          ),
        ],
      ),
    );
  }
}

class _LaunchButton extends StatelessWidget {
  const _LaunchButton({required this.onEnter});
  final VoidCallback? onEnter;

  @override
  Widget build(BuildContext context) {
    const shape = BeveledRectangleBorder(
      borderRadius: BorderRadius.only(
        topLeft: Radius.circular(24),
        bottomRight: Radius.circular(24),
      ),
    );
    return DecoratedBox(
      decoration: const ShapeDecoration(
        shape: shape,
        color: Color(0xffc45318),
        shadows: [
          BoxShadow(color: Color(0x60ff8835), blurRadius: 32),
          BoxShadow(color: Color(0xff7a3119), offset: Offset(0, 4)),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 7),
        child: Material(
          clipBehavior: Clip.antiAlias,
          shape: shape.copyWith(
            side: const BorderSide(width: 3, color: Color(0xfffff6bc)),
          ),
          child: Ink(
            width: 360,
            height: 84,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xfffff69d),
                  Color(0xffffcc46),
                  Color(0xffff9d25),
                ],
              ),
            ),
            child: InkWell(
              onTap: onEnter,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text(
                    '进入星际远征',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 32,
                      letterSpacing: 2,
                      color: Color(0xff271635),
                    ),
                  ),
                  const SizedBox(width: 12),
                  if (onEnter == null)
                    const SizedBox.square(
                      dimension: 32,
                      child: CircularProgressIndicator(
                        strokeWidth: 3,
                        color: Color(0xff271635),
                      ),
                    )
                  else
                    const Icon(
                      Icons.keyboard_double_arrow_right_rounded,
                      size: 44,
                      color: Color(0xff271635),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

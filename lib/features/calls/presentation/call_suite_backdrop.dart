import 'package:flutter/material.dart';

import '../../star_shop/skin.dart';

/// Atmospheric full-screen backdrop for video call lobby & in-call pages.
///
/// Automatically synchronizes with the active [ShopSkin] suite (default Jade
/// Mist, built-in suites 1..5, and any future dynamically loaded suites 6..250):
/// - Suite 0 (default): luminous deep Jade Mist gradient with soft emerald/aqua
///   ambient glows instead of flat black.
/// - Suites 1..250: HD suite wallpaper via [wallImageProvider] + balanced
///   cinematic veil (keeps artwork vivid while preserving crisp white HUD
///   readability) + [ShopSuiteAmbientLayer] live particles.
class CallSuiteBackdrop extends StatelessWidget {
  const CallSuiteBackdrop({
    super.key,
    this.intensity = 1.0,
    this.animateInTests = false,
  });

  final double intensity;
  final bool animateInTests;

  @override
  Widget build(BuildContext context) {
    final skin = ShopSkin.of(context);
    final suite = skin.suite;
    final spec = skin.spec;

    if (suite == 0) {
      return Stack(
        key: const ValueKey('call_suite_backdrop_0'),
        fit: StackFit.expand,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF0C2E25),
                  Color(0xFF08201B),
                  Color(0xFF0A1715),
                ],
                stops: [0.0, 0.52, 1.0],
              ),
            ),
          ),
          Positioned(
            top: -80,
            left: -50,
            child: _GlowOrb(
              size: 280,
              color: spec.accentLight.withValues(alpha: 0.34 * intensity),
            ),
          ),
          Positioned(
            top: 120,
            right: -90,
            child: _GlowOrb(
              size: 260,
              color: spec.highlight.withValues(alpha: 0.22 * intensity),
            ),
          ),
          Positioned(
            bottom: -70,
            left: 30,
            child: _GlowOrb(
              size: 240,
              color: spec.secondaryTintDark.withValues(alpha: 0.20 * intensity),
            ),
          ),
        ],
      );
    }

    return Stack(
      key: ValueKey('call_suite_backdrop_$suite'),
      fit: StackFit.expand,
      children: [
        ColoredBox(color: spec.darkBg),
        DecoratedBox(
          decoration: BoxDecoration(
            image: DecorationImage(
              image: wallImageProvider(suite),
              fit: BoxFit.cover,
              filterQuality: FilterQuality.high,
              isAntiAlias: true,
              opacity: (0.72 * intensity).clamp(0.0, 1.0),
            ),
          ),
        ),
        // Balanced cinematic veil: lets the suite's wallpaper shine through the
        // center while keeping top status & bottom controls razor-sharp.
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                spec.deep.withValues(alpha: 0.56),
                spec.accentLight.withValues(alpha: 0.16),
                spec.darkBg.withValues(alpha: 0.78),
              ],
              stops: const [0.0, 0.46, 1.0],
            ),
          ),
        ),
        Positioned(
          top: -70,
          right: -60,
          child: _GlowOrb(
            size: 250,
            color: spec.highlight.withValues(alpha: 0.24 * intensity),
          ),
        ),
        Positioned(
          bottom: 40,
          left: -70,
          child: _GlowOrb(
            size: 240,
            color: spec.accentDark.withValues(alpha: 0.20 * intensity),
          ),
        ),
        ShopSuiteAmbientLayer(
          suite: suite,
          intensity: intensity,
          animateInTests: animateInTests,
        ),
      ],
    );
  }
}

class _GlowOrb extends StatelessWidget {
  const _GlowOrb({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              color,
              color.withValues(alpha: color.a * 0.35),
              color.withValues(alpha: 0),
            ],
            stops: const [0.0, 0.52, 1.0],
          ),
        ),
      ),
    );
  }
}

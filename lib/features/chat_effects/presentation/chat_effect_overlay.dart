import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme/app_effects_controller.dart';
import '../domain/chat_effect_sticker.dart';

/// Queues and plays full-screen chat effect animations inside a conversation.
class ChatEffectOverlayController extends ChangeNotifier {
  final Queue<ChatEffectSticker> _queue = Queue<ChatEffectSticker>();
  ChatEffectSticker? _active;
  int _playToken = 0;

  ChatEffectSticker? get active => _active;
  int get playToken => _playToken;

  /// Plays [sticker] immediately if idle, or enqueues up to 3 pending effects
  /// so rapid bursts feel responsive without creating an endless backlog.
  void play(ChatEffectSticker sticker, {bool force = false}) {
    if (!force && !AppEffectsController.instance.enabled) return;
    if (_active == null) {
      _active = sticker;
      _playToken++;
      notifyListeners();
      return;
    }
    if (_queue.length < 3) {
      _queue.addLast(sticker);
    }
  }

  void completeCurrent() {
    if (_queue.isNotEmpty) {
      _active = _queue.removeFirst();
      _playToken++;
    } else {
      _active = null;
    }
    notifyListeners();
  }

  void clear() {
    _queue.clear();
    if (_active != null) {
      _active = null;
      notifyListeners();
    }
  }
}

/// Wraps a chat page and paints full-screen non-blocking effect animations
/// whenever [controller] triggers a [ChatEffectSticker].
class ChatEffectStage extends StatefulWidget {
  const ChatEffectStage({
    super.key,
    required this.controller,
    required this.child,
  });

  final ChatEffectOverlayController controller;
  final Widget child;

  @override
  State<ChatEffectStage> createState() => _ChatEffectStageState();
}

class _ChatEffectStageState extends State<ChatEffectStage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;
  int _lastToken = -1;
  int _lastHapticStep = -1;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(vsync: this)
      ..addListener(_handleTick)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          widget.controller.completeCurrent();
        }
      });
    widget.controller.addListener(_handleControllerChanged);
    _syncPlayback();
  }

  @override
  void didUpdateWidget(covariant ChatEffectStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleControllerChanged);
      widget.controller.addListener(_handleControllerChanged);
      _syncPlayback();
    }
  }

  void _handleControllerChanged() {
    if (!mounted) return;
    _syncPlayback();
    setState(() {});
  }

  void _syncPlayback() {
    final active = widget.controller.active;
    final token = widget.controller.playToken;
    if (active == null) {
      if (_anim.isAnimating) _anim.stop();
      return;
    }
    if (token == _lastToken) return;
    _lastToken = token;
    _lastHapticStep = -1;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.controller.completeCurrent();
      });
      return;
    }
    _anim.duration = active.duration;
    _anim.forward(from: 0);
  }

  void _handleTick() {
    final active = widget.controller.active;
    if (active == null) return;
    final t = _anim.value;
    switch (active.kind) {
      case ChatEffectKind.fireworks:
        const burstMarks = [0.22, 0.36, 0.50, 0.64, 0.76];
        for (var i = 0; i < burstMarks.length; i++) {
          if (t >= burstMarks[i] && _lastHapticStep < i) {
            _lastHapticStep = i;
            if (i.isEven) {
              HapticFeedback.mediumImpact();
            } else {
              HapticFeedback.lightImpact();
            }
          }
        }
      case ChatEffectKind.hearts:
        const beatMarks = [0.08, 0.24, 0.52];
        for (var i = 0; i < beatMarks.length; i++) {
          if (t >= beatMarks[i] && _lastHapticStep < i) {
            _lastHapticStep = i;
            HapticFeedback.lightImpact();
          }
        }
      case ChatEffectKind.jadeMeteor:
        const chimeMarks = [0.10, 0.38, 0.68];
        for (var i = 0; i < chimeMarks.length; i++) {
          if (t >= chimeMarks[i] && _lastHapticStep < i) {
            _lastHapticStep = i;
            HapticFeedback.selectionClick();
          }
        }
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleControllerChanged);
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.controller.active;
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (active != null)
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: AnimatedBuilder(
                  animation: _anim,
                  builder: (context, _) {
                    final t = _anim.value;
                    final bannerOpacity = t < 0.14
                        ? (t / 0.14)
                        : t > 0.78
                        ? ((1 - t) / 0.22).clamp(0.0, 1.0)
                        : 1.0;
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        CustomPaint(
                          key: ValueKey('chat_effect_canvas_${active.kind.name}'),
                          painter: switch (active.kind) {
                            ChatEffectKind.fireworks => _FireworksPainter(t),
                            ChatEffectKind.hearts => _HeartsRainPainter(t),
                            ChatEffectKind.jadeMeteor => _JadeMeteorPainter(t),
                          },
                        ),
                        SafeArea(
                          child: Align(
                            alignment: Alignment.topCenter,
                            child: Padding(
                              padding: const EdgeInsets.only(top: 62),
                              child: Opacity(
                                opacity: bannerOpacity,
                                child: Transform.translate(
                                  offset: Offset(0, (1 - bannerOpacity) * -8),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        colors: [
                                          active.primaryColor.withValues(
                                            alpha: 0.90,
                                          ),
                                          active.secondaryColor.withValues(
                                            alpha: 0.90,
                                          ),
                                        ],
                                      ),
                                      borderRadius: BorderRadius.circular(20),
                                      boxShadow: [
                                        BoxShadow(
                                          color: active.primaryColor.withValues(
                                            alpha: 0.35,
                                          ),
                                          blurRadius: 16,
                                          offset: const Offset(0, 4),
                                        ),
                                      ],
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          active.emoji,
                                          style: const TextStyle(fontSize: 15),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          active.title,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: 0.4,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _FireworkSpec {
  const _FireworkSpec({
    required this.cx,
    required this.cy,
    required this.launchStart,
    required this.burstAt,
    required this.radius,
    required this.colors,
    required this.sparks,
  });

  final double cx;
  final double cy;
  final double launchStart;
  final double burstAt;
  final double radius;
  final List<Color> colors;
  final int sparks;
}

class _FireworksPainter extends CustomPainter {
  const _FireworksPainter(this.progress);

  final double progress;

  static const _specs = <_FireworkSpec>[
    _FireworkSpec(
      cx: 0.50,
      cy: 0.28,
      launchStart: 0.00,
      burstAt: 0.20,
      radius: 132,
      colors: [Color(0xFFFBBF24), Color(0xFFFF5B79), Color(0xFF34D399), Colors.white],
      sparks: 26,
    ),
    _FireworkSpec(
      cx: 0.24,
      cy: 0.38,
      launchStart: 0.14,
      burstAt: 0.34,
      radius: 108,
      colors: [Color(0xFF38BDF8), Color(0xFF10B981), Color(0xFFFDE047), Colors.white],
      sparks: 22,
    ),
    _FireworkSpec(
      cx: 0.77,
      cy: 0.34,
      launchStart: 0.26,
      burstAt: 0.46,
      radius: 114,
      colors: [Color(0xFFFF4D6D), Color(0xFFF59E0B), Color(0xFFFFB4C4), Colors.white],
      sparks: 24,
    ),
    _FireworkSpec(
      cx: 0.36,
      cy: 0.22,
      launchStart: 0.40,
      burstAt: 0.58,
      radius: 104,
      colors: [Color(0xFF34D399), Color(0xFF2DD4BF), Color(0xFFFBBF24), Colors.white],
      sparks: 22,
    ),
    _FireworkSpec(
      cx: 0.65,
      cy: 0.46,
      launchStart: 0.50,
      burstAt: 0.68,
      radius: 118,
      colors: [Color(0xFFF59E0B), Color(0xFF38BDF8), Color(0xFFFF5B79), Colors.white],
      sparks: 24,
    ),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    // Subtle dark twilight vignette so bright fireworks pop even in light mode.
    final veilAlpha = progress < 0.12
        ? (progress / 0.12) * 0.22
        : progress > 0.80
        ? ((1 - progress) / 0.20) * 0.22
        : 0.22;
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = Color.fromRGBO(8, 22, 18, veilAlpha.clamp(0.0, 0.24)),
    );

    for (var s = 0; s < _specs.length; s++) {
      final spec = _specs[s];
      final target = Offset(size.width * spec.cx, size.height * spec.cy);
      if (progress < spec.launchStart) continue;

      if (progress < spec.burstAt) {
        // Ascending rocket trail.
        final lt = ((progress - spec.launchStart) / (spec.burstAt - spec.launchStart))
            .clamp(0.0, 1.0);
        final eased = Curves.easeOutCubic.transform(lt);
        final startY = size.height * 0.92;
        final currentY = startY + (target.dy - startY) * eased;
        final tailY = currentY + 34 * (1 - lt * 0.4);
        final head = Offset(target.dx, currentY);
        final trailPaint = Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              spec.colors.first.withValues(alpha: 0.95),
              spec.colors.first.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromPoints(head, Offset(target.dx, tailY)))
          ..strokeWidth = 3.2
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(head, Offset(target.dx, tailY), trailPaint);
        canvas.drawCircle(
          head,
          3.4,
          Paint()..color = Colors.white.withValues(alpha: 0.95),
        );
        continue;
      }

      // Burst bloom + trailing particles with gravity droop.
      final bt = ((progress - spec.burstAt) / 0.36).clamp(0.0, 1.0);
      if (bt >= 1.0) continue;
      final fade = bt < 0.22
          ? (bt / 0.22)
          : (1 - ((bt - 0.22) / 0.78)).clamp(0.0, 1.0);
      final expand = Curves.easeOutQuart.transform(bt);

      // Center radial flash halo.
      if (bt < 0.45) {
        final flashAlpha = (1 - bt / 0.45) * 0.48;
        final haloR = spec.radius * (0.28 + expand * 0.55);
        canvas.drawCircle(
          target,
          haloR,
          Paint()
            ..shader = RadialGradient(
              colors: [
                spec.colors.first.withValues(alpha: flashAlpha),
                spec.colors.first.withValues(alpha: 0),
              ],
            ).createShader(Rect.fromCircle(center: target, radius: haloR)),
        );
      }

      for (var i = 0; i < spec.sparks; i++) {
        final angle = (i / spec.sparks) * math.pi * 2 + s * 0.37;
        final ringScale = i.isEven ? 1.0 : 0.64;
        final dist = spec.radius * ringScale * expand;
        final gravity = bt * bt * 48;
        final pos = Offset(
          target.dx + math.cos(angle) * dist,
          target.dy + math.sin(angle) * dist + gravity,
        );
        final prevDist = math.max(0.0, dist - 14 * (1 - bt * 0.6));
        final tail = Offset(
          target.dx + math.cos(angle) * prevDist,
          target.dy + math.sin(angle) * prevDist + gravity * 0.82,
        );
        final twinkle = 0.68 + 0.32 * math.sin(bt * 24 + i * 1.7);
        final color = spec.colors[i % spec.colors.length].withValues(
          alpha: (fade * twinkle).clamp(0.0, 1.0),
        );
        canvas.drawLine(
          tail,
          pos,
          Paint()
            ..color = color
            ..strokeWidth = i.isEven ? 2.6 : 1.9
            ..strokeCap = StrokeCap.round,
        );
        canvas.drawCircle(
          pos,
          (i.isEven ? 3.2 : 2.2) * (1 - bt * 0.35),
          Paint()..color = color,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _FireworksPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _HeartsRainPainter extends CustomPainter {
  const _HeartsRainPainter(this.progress);

  final double progress;

  static const _colors = <Color>[
    Color(0xFFFF4D6D),
    Color(0xFFFF758F),
    Color(0xFFFB7185),
    Color(0xFFF43F5E),
    Color(0xFFFFB3C1),
    Color(0xFFFBBF24),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    // Soft rosy warm glow at bottom of screen.
    final glowAlpha = progress < 0.18
        ? (progress / 0.18) * 0.22
        : progress > 0.78
        ? ((1 - progress) / 0.22) * 0.22
        : 0.22;
    final bottomGlow = Rect.fromLTWH(0, size.height * 0.52, size.width, size.height * 0.48);
    canvas.drawRect(
      bottomGlow,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            const Color(0xFFFF4D6D).withValues(alpha: glowAlpha.clamp(0.0, 0.24)),
            const Color(0x00FF4D6D),
          ],
        ).createShader(bottomGlow),
    );

    const heartCount = 28;
    for (var i = 0; i < heartCount; i++) {
      final seed = (i * 37 + 13) % 100 / 100.0;
      final delay = (i % 9) * 0.045;
      final localT = ((progress - delay) / (1 - delay)).clamp(0.0, 1.0);
      if (localT <= 0 || localT >= 1) continue;

      final baseX = size.width * (0.06 + ((i * 29 + 7) % 88) / 100.0);
      final sway = math.sin(localT * math.pi * 2.5 + i * 0.9) * (16 + seed * 18);
      final x = baseX + sway;
      final y = size.height * (1.06 - Curves.easeOut.transform(localT) * 1.20);
      final heartSize = 15.0 + (i % 4) * 6.5;
      final alpha = localT < 0.16
          ? (localT / 0.16)
          : localT > 0.72
          ? ((1 - localT) / 0.28).clamp(0.0, 1.0)
          : 1.0;
      final color = _colors[i % _colors.length].withValues(
        alpha: (alpha * (0.76 + (i % 3) * 0.08)).clamp(0.0, 1.0),
      );
      final tilt = math.sin(localT * math.pi * 2 + i) * 0.26;
      final pulse = 0.88 + 0.16 * math.sin(localT * math.pi * 3 + i);

      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(tilt);
      canvas.scale(pulse);

      // Soft halo around larger hearts.
      if (i % 3 == 0) {
        canvas.drawCircle(
          Offset.zero,
          heartSize * 0.95,
          Paint()
            ..shader = RadialGradient(
              colors: [
                color.withValues(alpha: color.a * 0.36),
                color.withValues(alpha: 0),
              ],
            ).createShader(
              Rect.fromCircle(center: Offset.zero, radius: heartSize * 0.95),
            ),
        );
      }

      _drawHeart(canvas, heartSize, Paint()..color = color);
      canvas.restore();
    }
  }

  void _drawHeart(Canvas canvas, double s, Paint paint) {
    final path = Path()
      ..moveTo(0, s * 0.34)
      ..cubicTo(-s * 0.62, -s * 0.16, -s * 0.56, -s * 0.66, 0, -s * 0.24)
      ..cubicTo(s * 0.56, -s * 0.66, s * 0.62, -s * 0.16, 0, s * 0.34)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _HeartsRainPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _JadeMeteorPainter extends CustomPainter {
  const _JadeMeteorPainter(this.progress);

  final double progress;

  static const _meteorColors = <Color>[
    Color(0xFF34D399),
    Color(0xFF38BDF8),
    Color(0xFF2DD4BF),
    Color(0xFFFDE047),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    // Brief emerald-cyan night aurora wash across upper sky.
    final auroraAlpha = progress < 0.16
        ? (progress / 0.16) * 0.34
        : progress > 0.76
        ? ((1 - progress) / 0.24) * 0.34
        : 0.34;
    final skyRect = Offset.zero & size;
    canvas.drawRect(
      skyRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            const Color(0xFF064E3B).withValues(alpha: auroraAlpha.clamp(0.0, 0.38)),
            const Color(0xFF0C4A6E).withValues(alpha: (auroraAlpha * 0.65).clamp(0.0, 0.26)),
            const Color(0x00064E3B),
          ],
          stops: const [0.0, 0.48, 1.0],
        ).createShader(skyRect),
    );

    // Twinkling background starlight specks.
    for (var i = 0; i < 18; i++) {
      final sx = size.width * (((i * 43 + 11) % 92) / 100.0 + 0.04);
      final sy = size.height * (((i * 29 + 5) % 66) / 100.0 + 0.05);
      final twinkle = (0.35 + 0.65 * math.sin(progress * math.pi * 6 + i * 1.3))
          .clamp(0.0, 1.0);
      final alpha = (auroraAlpha * 2.4 * twinkle).clamp(0.0, 0.9);
      _drawStar(
        canvas,
        Offset(sx, sy),
        3.0 + (i % 3) * 1.4,
        Paint()..color = Colors.white.withValues(alpha: alpha),
      );
    }

    // 11 diagonal jade-aqua-gold shooting meteors.
    const meteorCount = 11;
    for (var i = 0; i < meteorCount; i++) {
      final startAt = i * 0.062;
      final dur = 0.40;
      final mt = ((progress - startAt) / dur).clamp(0.0, 1.0);
      if (mt <= 0 || mt >= 1) continue;

      final startX = size.width * (0.35 + ((i * 23) % 85) / 100.0);
      final startY = size.height * (-0.06 + ((i * 19) % 45) / 100.0);
      final travelX = -size.width * (0.68 + (i % 3) * 0.12);
      final travelY = size.height * (0.44 + (i % 2) * 0.12);
      final eased = Curves.easeOutCubic.transform(mt);

      final head = Offset(startX + travelX * eased, startY + travelY * eased);
      final tailLen = 0.24 * (1 - mt * 0.3);
      final tailT = math.max(0.0, eased - tailLen);
      final tail = Offset(startX + travelX * tailT, startY + travelY * tailT);

      final alpha = mt < 0.15
          ? (mt / 0.15)
          : mt > 0.70
          ? ((1 - mt) / 0.30).clamp(0.0, 1.0)
          : 1.0;
      final color = _meteorColors[i % _meteorColors.length];

      final cometPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.centerRight,
          end: Alignment.centerLeft,
          colors: [
            Colors.white.withValues(alpha: alpha),
            color.withValues(alpha: alpha * 0.85),
            color.withValues(alpha: 0),
          ],
          stops: const [0.0, 0.35, 1.0],
        ).createShader(Rect.fromPoints(head, tail))
        ..strokeWidth = i.isEven ? 3.8 : 2.8
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(head, tail, cometPaint);

      // Glowing star head.
      canvas.drawCircle(
        head,
        11,
        Paint()
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: alpha * 0.55),
              color.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: head, radius: 11)),
      );
      _drawStar(
        canvas,
        head,
        i.isEven ? 6.2 : 4.8,
        Paint()..color = Colors.white.withValues(alpha: alpha),
      );
    }
  }

  void _drawStar(Canvas canvas, Offset c, double r, Paint paint) {
    final inner = r * 0.32;
    final path = Path()
      ..moveTo(c.dx, c.dy - r)
      ..lineTo(c.dx + inner, c.dy - inner)
      ..lineTo(c.dx + r, c.dy)
      ..lineTo(c.dx + inner, c.dy + inner)
      ..lineTo(c.dx, c.dy + r)
      ..lineTo(c.dx - inner, c.dy + inner)
      ..lineTo(c.dx - r, c.dy)
      ..lineTo(c.dx - inner, c.dy - inner)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _JadeMeteorPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

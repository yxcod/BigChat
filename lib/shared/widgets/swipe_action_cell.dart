import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme/app_effects_controller.dart';

class SwipeActionCell extends StatefulWidget {
  const SwipeActionCell({
    super.key,
    required this.child,
    required this.onDelete,
    this.deleteLabel = '删除',
    this.actionExtent = 82,
    this.backgroundColor,
    this.borderRadius,
    this.collapseBeforeDelete = false,
  });

  final Widget child;
  final VoidCallback onDelete;
  final String deleteLabel;
  final double actionExtent;
  final Color? backgroundColor;
  final BorderRadius? borderRadius;

  /// When true, tapping delete plays a smooth slide-out + vertical collapse
  /// choreography before invoking [onDelete] so neighboring rows glide up.
  final bool collapseBeforeDelete;

  @override
  State<SwipeActionCell> createState() => _SwipeActionCellState();
}

class _SwipeActionCellState extends State<SwipeActionCell>
    with TickerProviderStateMixin {
  late final AnimationController _controller;
  late final AnimationController _collapseController;
  late Animation<double> _animation;
  double _offset = 0;
  bool _crossedThreshold = false;
  bool _collapsing = false;

  bool get _isOpen => _offset < -1;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    )..addListener(() => setState(() => _offset = _animation.value));
    _collapseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
      value: 1,
    );
    _animation = const AlwaysStoppedAnimation(0);
  }

  @override
  void dispose() {
    _controller.dispose();
    _collapseController.dispose();
    super.dispose();
  }

  void _animateTo(double target, {bool spring = false}) {
    _controller.stop();
    _controller.duration = Duration(milliseconds: spring ? 260 : 190);
    _animation = Tween<double>(begin: _offset, end: target).animate(
      CurvedAnimation(
        parent: _controller,
        curve: spring ? Curves.easeOutBack : Curves.easeOutCubic,
      ),
    );
    _controller.forward(from: 0);
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    if (_collapsing) return;
    _controller.stop();
    final rawNext = _offset + details.delta.dx;
    double next;
    if (rawNext > 0) {
      next = 0;
    } else if (rawNext < -widget.actionExtent) {
      // Smooth rubber-band resistance beyond the action reveal width.
      final over = -rawNext - widget.actionExtent;
      next = -(widget.actionExtent + math.sqrt(over) * 3.2).clamp(
        widget.actionExtent,
        widget.actionExtent + 28,
      );
    } else {
      next = rawNext;
    }
    final pastThreshold = next.abs() >= widget.actionExtent * 0.42;
    if (pastThreshold != _crossedThreshold) {
      _crossedThreshold = pastThreshold;
      HapticFeedback.selectionClick();
    }
    setState(() => _offset = next);
  }

  void _handleDragEnd(DragEndDetails details) {
    if (_collapsing) return;
    final shouldOpen =
        details.primaryVelocity != null && details.primaryVelocity! < -250
        ? true
        : details.primaryVelocity != null && details.primaryVelocity! > 250
        ? false
        : _offset.abs() >= widget.actionExtent * 0.42;
    _crossedThreshold = shouldOpen;
    _animateTo(shouldOpen ? -widget.actionExtent : 0, spring: shouldOpen);
  }

  Future<void> _handleDeleteTap() async {
    if (_collapsing) return;
    final effectsOn =
        AppEffectsController.instance.enabled &&
        !MediaQuery.disableAnimationsOf(context);
    if (effectsOn) HapticFeedback.mediumImpact();
    if (!widget.collapseBeforeDelete || !effectsOn) {
      widget.onDelete();
      return;
    }
    setState(() => _collapsing = true);
    await _collapseController.reverse();
    if (mounted) widget.onDelete();
  }

  @override
  Widget build(BuildContext context) {
    final progress = (_offset.abs() / widget.actionExtent).clamp(0.0, 1.0);
    final pillScale = 0.72 + Curves.easeOutCubic.transform(progress) * 0.28;
    final content = Stack(
      children: [
        if (_offset < 0)
          Positioned.fill(
            child: Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 6, 8, 6),
                child: SizedBox(
                  width: widget.actionExtent - 14,
                  child: Opacity(
                    opacity: (progress * 1.35).clamp(0.0, 1.0),
                    child: Transform.scale(
                      scale: pillScale,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFFEF4444), Color(0xFFDC2626)],
                          ),
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x2EEF4444),
                              blurRadius: 10,
                              offset: Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Material(
                          color: Colors.transparent,
                          borderRadius: BorderRadius.circular(14),
                          child: InkWell(
                            key: const ValueKey('swipe_delete_action'),
                            borderRadius: BorderRadius.circular(14),
                            onTap: _handleDeleteTap,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(
                                  Icons.delete_outline_rounded,
                                  color: Colors.white,
                                  size: 19,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  widget.deleteLabel,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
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
              ),
            ),
          ),
        Transform.translate(
          offset: Offset(_offset, 0),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragUpdate: _handleDragUpdate,
            onHorizontalDragEnd: _handleDragEnd,
            onTap: _isOpen
                ? () {
                    _crossedThreshold = false;
                    _animateTo(0);
                  }
                : null,
            child: Material(
              color:
                  widget.backgroundColor ??
                  Theme.of(context).scaffoldBackgroundColor,
              child: AbsorbPointer(absorbing: _isOpen, child: widget.child),
            ),
          ),
        ),
      ],
    );

    Widget result = widget.borderRadius != null
        ? ClipRRect(borderRadius: widget.borderRadius!, child: content)
        : ClipRect(child: content);

    if (_collapsing) {
      final curved = CurvedAnimation(
        parent: _collapseController,
        curve: Curves.easeInOutCubic,
      );
      result = SizeTransition(
        sizeFactor: curved,
        axisAlignment: -1,
        child: FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(-0.22, 0),
              end: Offset.zero,
            ).animate(curved),
            child: result,
          ),
        ),
      );
    }

    return result;
  }
}

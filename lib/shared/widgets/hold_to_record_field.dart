import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/media/voice_message.dart';
import '../../features/star_shop/skin.dart';
import '../../features/star_shop/themed_icons.dart';
import 'chat_keyboard.dart';
import 'jade_glass_effects.dart';
import 'jade_glass_scaffold.dart';

class HoldToRecordField extends StatefulWidget {
  const HoldToRecordField({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onSubmitted,
    required this.onRecorded,
    required this.onError,
    this.enabled = true,
    this.recorder,
    this.holdDuration = const Duration(milliseconds: 320),
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final Future<void> Function(VoiceRecordingResult recording) onRecorded;
  final ValueChanged<String> onError;
  final bool enabled;
  final VoiceRecorderController? recorder;
  final Duration holdDuration;

  @override
  State<HoldToRecordField> createState() => _HoldToRecordFieldState();
}

class _HoldToRecordFieldState extends State<HoldToRecordField> {
  late final VoiceRecorderController _recorder;
  Timer? _timer;
  Timer? _holdTimer;
  DateTime? _startedAt;
  double? _startY;
  int _elapsedSeconds = 0;
  bool _recording = false;
  bool _cancelRequested = false;
  bool _starting = false;
  bool _pointerHeld = false;
  bool _isFocused = false;

  @override
  void initState() {
    super.initState();
    _recorder = widget.recorder ?? VoiceRecorder();
    widget.focusNode.addListener(_onFocusChange);
  }

  void _onFocusChange() {
    final isFocused = widget.focusNode.hasFocus;
    if (isFocused != _isFocused) {
      setState(() => _isFocused = isFocused);
    }
  }

  bool get _isTextEditingMode {
    final keyboardVisible =
        (MediaQuery.maybeOf(context)?.viewInsets.bottom ?? 0) > 0;
    return _isFocused || keyboardVisible;
  }

  void _pointerDown(PointerDownEvent event) {
    if (!widget.enabled || _recording || _starting || _isTextEditingMode) {
      return;
    }
    _holdTimer?.cancel();
    _pointerHeld = true;
    _startY = event.position.dy;
    _holdTimer = Timer(widget.holdDuration, () {
      if (_pointerHeld) unawaited(_start(event.position.dy));
    });
  }

  void _pointerMove(PointerMoveEvent event) {
    if (!_recording || _startY == null) return;
    final shouldCancel = _startY! - event.position.dy > 70;
    if (shouldCancel != _cancelRequested) {
      HapticFeedback.selectionClick();
      setState(() => _cancelRequested = shouldCancel);
    }
  }

  void _pointerUp() {
    _holdTimer?.cancel();
    _pointerHeld = false;
    if (_recording) unawaited(_finish(send: !_cancelRequested));
  }

  void _pointerCancel() {
    _holdTimer?.cancel();
    _pointerHeld = false;
    if (_recording) unawaited(_finish(send: false));
  }

  Future<void> _start(double globalY) async {
    if (!widget.enabled || _recording || _starting || _isTextEditingMode) {
      return;
    }
    widget.focusNode.unfocus();
    setState(() {
      _starting = true;
      _startY = globalY;
    });
    try {
      await _recorder.start();
      if (!_pointerHeld) {
        await _recorder.cancel();
        if (mounted) setState(() => _starting = false);
        return;
      }
      if (!mounted) {
        await _recorder.cancel();
        return;
      }
      HapticFeedback.mediumImpact();
      _startedAt = DateTime.now();
      setState(() {
        _starting = false;
        _recording = true;
        _cancelRequested = false;
        _elapsedSeconds = 0;
      });
      _timer = Timer.periodic(const Duration(milliseconds: 200), (_) {
        if (!mounted || _startedAt == null) return;
        final elapsed = DateTime.now().difference(_startedAt!);
        setState(() => _elapsedSeconds = elapsed.inSeconds);
        if (elapsed.inSeconds >= maxVoiceDurationSeconds) {
          unawaited(_finish(send: true));
        }
      });
    } catch (error) {
      if (mounted) {
        setState(() => _starting = false);
        widget.onError(error.toString().replaceFirst('Exception: ', ''));
      }
    }
  }

  Future<void> _finish({required bool send}) async {
    _pointerHeld = false;
    if (!_recording) return;
    _timer?.cancel();
    final cancel = !send || _cancelRequested;
    setState(() {
      _recording = false;
      _cancelRequested = false;
      _elapsedSeconds = 0;
    });
    if (cancel) {
      await _recorder.cancel();
      return;
    }
    VoiceRecordingResult? result;
    try {
      result = await _recorder.stop();
    } catch (error) {
      widget.onError(error.toString().replaceFirst('Exception: ', ''));
      return;
    }
    if (result == null) return;
    if (result.durationMs < minVoiceDurationMilliseconds) {
      final file = File(result.path);
      if (await file.exists()) await file.delete();
      widget.onError('录音时间太短');
      return;
    }
    await widget.onRecorded(result);
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _timer?.cancel();
    widget.focusNode.removeListener(_onFocusChange);
    unawaited(_disposeRecorder());
    super.dispose();
  }

  Future<void> _disposeRecorder() async {
    if (_recording || _starting) await _recorder.cancel();
    await _recorder.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = JadeGlassPalette.of(context);
    final skin = ShopSkin.of(context);
    final spec = skin.spec;
    final idleFill = skin.suite != 0
        ? (palette.isDark
              ? Color.alphaBlend(
                  spec.accentDark.withValues(alpha: 0.12),
                  spec.darkBg,
                ).withValues(alpha: 0.78)
              : Color.alphaBlend(
                  spec.accentLight.withValues(alpha: 0.08),
                  Colors.white,
                ).withValues(alpha: 0.86))
        : (palette.isDark
              ? const Color(0x990B1210)
              : const Color(0xBFEAF5F0));
    final showVoiceHintIcon = !_isFocused && widget.controller.text.isEmpty;

    return SizedBox(
      height: 44,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _pointerDown,
            onPointerMove: _pointerMove,
            onPointerUp: (_) => _pointerUp(),
            onPointerCancel: (_) => _pointerCancel(),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _cancelRequested
                    ? palette.dangerTileBg
                    : (_recording ? palette.emeraldTileBg : idleFill),
                borderRadius: BorderRadius.circular(22),
                border: _recording
                    ? Border.all(
                        color: _cancelRequested
                            ? palette.dangerFg.withValues(alpha: 0.45)
                            : palette.accentIcon.withValues(alpha: 0.45),
                        width: 1.2,
                      )
                    : skin.suite != 0
                    ? Border.all(
                        color: palette.softChipBorder,
                        width: 0.8,
                      )
                    : null,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: _recording
                  ? Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _cancelRequested ? Icons.delete_outline : Icons.mic,
                            size: 20,
                            color: _cancelRequested
                                ? palette.dangerFg
                                : palette.accentIcon,
                          ),
                          const SizedBox(width: 8),
                          JadeEmeraldWaveform(
                            active: _recording,
                            danger: _cancelRequested,
                          ),
                        ],
                      ),
                    )
                  : Row(
                      children: [
                        if (showVoiceHintIcon) ...[
                          ShopThemedIcon(
                            kind: ShopThemedIconKind.mic,
                            fallback: Icons.mic_none_rounded,
                            size: 18,
                            color: palette.accentIcon,
                          ),
                          const SizedBox(width: 6),
                        ],
                        Expanded(
                          child: TextField(
                            controller: widget.controller,
                            focusNode: widget.focusNode,
                            enabled:
                                widget.enabled && !_starting && !_recording,
                            onChanged: widget.onChanged,
                            onSubmitted: widget.onSubmitted,
                            onTapOutside: (_) =>
                                dismissChatKeyboard(context, widget.focusNode),
                            enableInteractiveSelection: true,
                            enableSuggestions: true,
                            autocorrect: true,
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontSize: 15,
                            ),
                            decoration: InputDecoration.collapsed(
                              hintText: _isFocused ? null : '长按发送语音',
                              hintStyle: TextStyle(
                                color: palette.textSecondary,
                                fontSize: 14.5,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
          if (_recording || _starting)
            Positioned(
              left: 0,
              right: 0,
              bottom: 76,
              child: Center(child: _buildRecordingIndicator(palette)),
            ),
        ],
      ),
    );
  }

  Widget _buildRecordingIndicator(JadeGlassPalette palette) {
    final skin = ShopSkin.of(context);
    final spec = skin.spec;
    final hudBg = skin.suite != 0
        ? spec.deep.withValues(alpha: 0.94)
        : const Color(0xEC0E261E);
    final hudBorder = skin.suite != 0
        ? spec.highlight.withValues(alpha: 0.48)
        : const Color(0x4534D399);
    final hudShadow = skin.suite != 0
        ? spec.accentLight.withValues(alpha: 0.36)
        : const Color(0x3807C160);
    return AnimatedScale(
      scale: _cancelRequested ? 1.07 : 1.0,
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOutBack,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: _cancelRequested ? palette.dangerFg : hudBg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: _cancelRequested ? const Color(0x55FFFFFF) : hudBorder,
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: _cancelRequested ? const Color(0x40EF4444) : hudShadow,
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _cancelRequested ? Icons.delete_outline : Icons.mic,
              size: 16,
              color: Colors.white,
            ),
            const SizedBox(width: 8),
            JadeEmeraldWaveform(
              active: _recording,
              danger: _cancelRequested,
              color: skin.suite != 0 ? spec.highlight : null,
            ),
            const SizedBox(width: 8),
            Text(
              _cancelRequested
                  ? '松开手指 取消发送'
                  : '${_elapsedSeconds.clamp(0, 60)}″',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

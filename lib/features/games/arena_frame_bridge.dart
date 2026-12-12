import 'dart:async';
import 'game_room.dart';

/// Arena snapshots are self-contained. Keep one evaluation in flight and
/// replace its pending successor whenever a fresher frame arrives.
class ArenaFrameBridge {
  ArenaFrameBridge(this._deliver);

  final Future<void> Function(GameData) _deliver;
  GameData? _latest;
  bool _enabled = false, _sending = false, _disposed = false;
  bool _terminal = false;

  void update(GameData state) {
    if (_disposed || _terminal) return;
    final terminal =
        state['closed'] == true ||
        (state['winnerSeat'] is int && state['winnerSeat'] != -2);
    if (!terminal && (state['tick'] ?? 0) < (_latest?['tick'] ?? 0)) return;
    _terminal = terminal;
    _latest = state;
    _flush();
  }

  void setEnabled(bool enabled) {
    if (_disposed || enabled == _enabled) return;
    _enabled = enabled;
    if (enabled) _flush();
  }

  void _flush() {
    final frame = _latest;
    if (!_enabled || _sending || frame == null) return;
    _sending = true;
    unawaited(_send(frame));
  }

  Future<void> _send(GameData frame) async {
    try {
      await _deliver(frame);
    } catch (_) {
      // A platform view can detach while evaluating. Resume with the latest.
    } finally {
      _sending = false;
      if (!identical(frame, _latest)) _flush();
    }
  }

  void dispose() {
    _disposed = true;
    _enabled = false;
    _latest = null;
  }
}

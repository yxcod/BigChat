import 'dart:async';
import 'dart:convert';

/// Android wraps the server payload inside extras[EXTRA_EXTRA].
Map<String, dynamic> pushPayload(Object? raw) {
  for (var depth = 0; depth < 5; depth++) {
    if (raw is String) {
      if (raw.length > 65536) return {};
      try {
        raw = jsonDecode(raw);
      } on FormatException {
        return {};
      }
    }
    if (raw is! Map) return {};
    if (raw['eventType'] is String) {
      return {
        for (final e in raw.entries)
          if (e.key is String) e.key as String: e.value,
      };
    }
    raw = raw['cn.jpush.android.EXTRA'] ?? raw['n_extras'] ?? raw['extras'];
  }
  return {};
}

typedef ChatDestination = ({String route, Object arguments, String key});

ChatDestination? pushChatDestination(Map<String, dynamic> data, String owner) {
  if (owner.isEmpty) return null;
  if (data['eventType'] == 'groupMessage') {
    final id = int.tryParse(data['groupId']?.toString() ?? '');
    if (id == null || id <= 0) return null;
    final name = data['groupName']?.toString().trim() ?? '';
    return (
      route: '/groupChatDialog',
      arguments: <String, dynamic>{
        'groupId': id,
        'groupName': name.isEmpty ? '群聊' : name,
      },
      key: 'group:$id',
    );
  }
  if (data['eventType'] != 'privateMessage') return null;
  if (data['recipientId'] != null && data['recipientId'] != owner) return null;
  final peer = data['senderId']?.toString().trim() ?? '';
  if (peer == owner || !RegExp(r'^[A-Za-z0-9_.-]{1,128}$').hasMatch(peer)) {
    return null;
  }
  final session = data['sessionId']?.toString() ?? '';
  if (session.isNotEmpty &&
      session != '${owner}_$peer' &&
      session != '${peer}_$owner') {
    return null;
  }
  return (route: '/chatDialog', arguments: peer, key: peer);
}

/// One writer per login. A lifecycle change during a request is sent last.
class PushStateSync {
  PushStateSync(this.send, {this.renewForeground = false});
  final bool renewForeground;
  Timer? _renewal;
  final Future<bool> Function(bool foreground, bool register) send;
  bool _foreground = true,
      _registration = true,
      _dirty = false,
      _closed = false;
  Future<void>? _flight;
  bool? _ack;
  Timer? _retry;
  int _failures = 0;

  void close() {
    _closed = true;
    _renewal?.cancel();
    _retry?.cancel();
  }

  Future<void> update(bool foreground, {bool register = false}) {
    if (_closed) return Future.value();
    if (_foreground != foreground || register) {
      _failures = 0;
      _retry?.cancel();
    }
    // Stop renewing as soon as the UI goes away, even if the final
    // background request cannot reach the server before suspension.
    if (!foreground) {
      _renewal?.cancel();
      _renewal = null;
    } else if (renewForeground) {
      _renewal ??= Timer.periodic(const Duration(seconds: 35), (_) {
        if (!_closed && _foreground && _flight == null) {
          unawaited(update(true, register: true));
        }
      });
    }
    _foreground = foreground;
    _registration |= register;
    if (!_registration && _ack == foreground && _flight == null) {
      return Future.value();
    }
    _dirty = true;
    return _flight ??= _drain().whenComplete(() {
      _flight = null;
      if (_dirty && !_closed) unawaited(update(_foreground));
    });
  }

  Future<void> _drain() async {
    while (_dirty && !_closed) {
      _dirty = false;
      final state = _foreground;
      final full = _registration;
      _registration = false;
      if (!full && _ack == state) continue;
      bool ok;
      try {
        ok = await send(state, full);
      } catch (_) {
        ok = false;
      }
      if (_closed) return;
      if (ok) {
        _ack = state;
        _failures = 0;
        _retry?.cancel();
      } else {
        _ack = null;
        _registration = true;
        if (_foreground != state) continue;
        _dirty = false;
        if (_failures++ < 2) {
          _retry = Timer(Duration(seconds: _failures == 1 ? 2 : 6), () {
            if (!_closed) unawaited(update(_foreground));
          });
        }
      }
    }
  }
}

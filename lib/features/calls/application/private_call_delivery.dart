import 'dart:async';
import 'dart:convert';

import '../../../model/messageModel.dart';

/// Tracks only caller-created private call records. A successful socket write
/// does not mean the server committed the chat transaction.
class PrivateCallDelivery {
  PrivateCallDelivery({
    required this.send,
    required this.isCurrent,
    required this.onStatus,
  });

  final bool Function(Map<String, dynamic>) send;
  final bool Function(Message) isCurrent;
  final void Function(int, MessageStatus) onStatus;
  final _pending = <int, _PendingCall>{};

  bool isPending(int id) => _pending.containsKey(id);

  void enqueue(Message message) {
    if (isPending(message.msgId)) return;
    final entry = _PendingCall(message);
    _pending[message.msgId] = entry;
    _submit(entry);
  }

  void _submit(_PendingCall entry) {
    final message = entry.message;
    if (!isCurrent(message)) {
      _remove(message.msgId);
      return;
    }
    final record = message.videoCallRecord!;
    entry.timer?.cancel();
    entry.queued = send({
      'type': 'chat',
      'msgType': 1,
      'msgId': message.msgId,
      // Push notifications and older clients use the raw text.
      'msgContent': record.displayText(isMe: false),
      'sendUserId': record.callerId,
      'receiveId': record.peerId,
      'sendTime': message.timestamp,
      'readTime': 0,
      'sessionId': message.conversationId,
      'receiveType': 1,
      'extendInfo': entry.compact
          ? jsonEncode({
              'call': record.outcome == VideoCallOutcome.completed
                  ? record.durationSeconds
                  : record.outcome.name,
            })
          : MessageExtensions(videoCallRecord: record).encode(),
      'msgStatus': 1,
      if (message.isPrivacy) ...{
        'privacyMode': true,
        'privacyReadDelaySeconds': message.privacyReadDelaySeconds,
        'privacyUnreadDelaySeconds': message.privacyUnreadDelaySeconds,
      },
    });
    if (!entry.queued && message.isPrivacy) {
      _finish(entry, MessageStatus.failed);
      return;
    }
    entry.timer = Timer(
      Duration(seconds: entry.queued ? 20 : 60),
      () => _finish(entry, MessageStatus.failed),
    );
  }

  void onConnected() {
    for (final entry in _pending.values.toList()) {
      // Do not replay an ambiguous write. The server may have committed it
      // just before the connection dropped.
      if (!entry.queued) _submit(entry);
    }
  }

  void acknowledge(Map<dynamic, dynamic> event) {
    final entry = _pending[int.tryParse('${event['msgId']}')];
    if (entry == null || !entry.queued || event['type'] != 'delivery_ack') {
      return;
    }
    if (event['status'] == 'sent') {
      _finish(entry, MessageStatus.sent);
    } else if (event['status'] == 'failed') {
      // Older servers persist the entire extension. Retry exactly once,
      // only on explicit persistence failure, never on authorization errors.
      if (event['reason'] == 'message persistence failed' &&
          !entry.compact &&
          !entry.message.isPrivacy) {
        entry.compact = true;
        _submit(entry);
        return;
      }
      _finish(entry, MessageStatus.failed);
    }
  }

  void _finish(_PendingCall entry, MessageStatus status) {
    final message = entry.message;
    _remove(message.msgId);
    if (isCurrent(message)) onStatus(message.msgId, status);
  }

  void _remove(int id) => _pending.remove(id)?.timer?.cancel();

  void dispose() {
    for (final entry in _pending.values) {
      entry.timer?.cancel();
    }
    _pending.clear();
  }
}

class _PendingCall {
  _PendingCall(this.message);

  final Message message;
  bool queued = false;
  bool compact = false;
  Timer? timer;
}

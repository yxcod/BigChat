import 'dart:collection';

import 'package:dio/dio.dart';

import '../../../model/messageModel.dart';

/// Formats a byte-per-second throughput into a compact human-readable rate
/// such as `485 KB/s` or `3.4 MB/s`.
String formatTransferSpeed(double bytesPerSecond) {
  if (!bytesPerSecond.isFinite || bytesPerSecond <= 0) return '0 B/s';
  if (bytesPerSecond >= 1024 * 1024) {
    return '${(bytesPerSecond / (1024 * 1024)).toStringAsFixed(1)} MB/s';
  }
  if (bytesPerSecond >= 1024) {
    final kb = bytesPerSecond / 1024;
    return '${kb >= 100 ? kb.round().toString() : kb.toStringAsFixed(1)} KB/s';
  }
  return '${bytesPerSecond.round()} B/s';
}

/// Sliding-window upload speed meter that smooths bursty socket chunk callbacks
/// while staying responsive to real-time bandwidth changes.
class TransferSpeedMeter {
  TransferSpeedMeter({
    int Function()? clockMs,
    this.windowMs = 1500,
    this.minElapsedMs = 120,
  }) : _clockMs = clockMs ?? _defaultClockMs {
    _startedAtMs = _clockMs();
  }

  static int _defaultClockMs() => DateTime.now().millisecondsSinceEpoch;

  final int Function() _clockMs;
  final int windowMs;
  final int minElapsedMs;
  late final int _startedAtMs;
  final ListQueue<(int, int)> _samples = ListQueue<(int, int)>();
  double? _bytesPerSecond;

  double? get bytesPerSecond => _bytesPerSecond;

  String? get formatted =>
      _bytesPerSecond == null ? null : formatTransferSpeed(_bytesPerSecond!);

  void sample(int sentBytes) {
    if (sentBytes <= 0) return;
    final now = _clockMs();
    if (_samples.isEmpty) {
      _samples.add((_startedAtMs, 0));
    }
    if (_samples.last.$1 == now) {
      _samples.removeLast();
    }
    _samples.add((now, sentBytes));
    while (_samples.length > 2 && now - _samples.first.$1 > windowMs) {
      _samples.removeFirst();
    }
    final oldest = _samples.first;
    final dt = now - oldest.$1;
    final db = sentBytes - oldest.$2;
    if (dt >= minElapsedMs && db > 0) {
      final instant = db * 1000.0 / dt;
      _bytesPerSecond = _bytesPerSecond == null
          ? instant
          : _bytesPerSecond! * 0.35 + instant * 0.65;
    }
  }
}

/// Local only. The store can abort a pending transfer even during preparation.
class ChatAttachmentUpload {
  ChatAttachmentUpload(
    this.message,
    this.onChanged, {
    int Function()? clockMs,
  }) : _speed = TransferSpeedMeter(clockMs: clockMs) {
    _uploads[message] = this;
  }

  static final _uploads = Expando<ChatAttachmentUpload>();
  static ChatAttachmentUpload? of(Message message) => _uploads[message];

  final Message message;
  final void Function() onChanged;
  final token = CancelToken();
  final TransferSpeedMeter _speed;
  double progress = 0;
  bool get active => identical(of(message), this);
  double? get bytesPerSecond => _speed.bytesPerSecond;
  String? get speedLabel => _speed.formatted;

  void update(int sent, int total) {
    if (!active || total <= 0) return;
    _speed.sample(sent);
    // The last byte can precede the server's response by several seconds.
    final next = (sent / total).clamp(0.0, 0.99);
    if (next <= progress) return;
    progress = next;
    onChanged();
  }

  void cancel() {
    if (!active) return;
    _uploads[message] = null;
    token.cancel('已取消发送');
    onChanged();
  }

  Future<void> send({
    required Future<void> Function() upload,
    required bool Function() enqueue,
  }) async {
    if (!active) return;
    try {
      await upload();
      if (!active) return;
      if (!enqueue()) throw Exception('消息发送失败，请检查网络连接');
    } catch (_) {
      if (!active) return;
      message.status = MessageStatus.failed;
      rethrow;
    } finally {
      if (active) {
        _uploads[message] = null;
        onChanged();
      }
    }
  }
}

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/media/image_file_format.dart';
import '../../../model/messageModel.dart';
import '../../../utils/gloabl.dart';
import '../../../utils/http.dart';
import '../../privacy/domain/privacy_settings.dart';

typedef PhotoUpload =
    Future<bool> Function(
      Message message,
      String path,
      CancelToken cancel,
      ProgressCallback progress,
    );

/// The local path belongs only to this in-memory message, even when a group
/// acknowledgement replaces its client ID. It never enters JSON or the wire.
class ChatImageSend {
  ChatImageSend._(this.path);
  static final _local = Expando<ChatImageSend>();
  static ChatImageSend? of(Message message) => _local[message];

  final String path;
  final _percent = ValueNotifier<int>(0);
  ValueListenable<int> get percent => _percent;
  CancelToken? _cancel;
  static int _lastId = 0;

  void cancel() => _cancel?.cancel('图片已删除');

  void _progress(int sent, int total) {
    if (total <= 0 || _cancel?.isCancelled != false) return;
    // Uploading the last byte does not confirm delivery of the chat message.
    final next = (sent * 100 ~/ total).clamp(0, 99);
    if (next > _percent.value) _percent.value = next;
  }

  static Future<bool> _upload(
    Message message,
    String path,
    CancelToken cancel,
    ProgressCallback progress,
  ) => HttpUtil().uploadImageFile(
    message.content,
    path,
    userName: message.senderId,
    cachePhoto: !message.isPrivacy,
    queryParameters: message.isPrivacy ? {'privacy': '1'} : null,
    cancelToken: cancel,
    onSendProgress: progress,
  );

  static Future<void> send({
    required String path,
    required String peer,
    required bool group,
    required PrivacySettings privacy,
    required VoidCallback onInserted,
    required bool Function(Message) enqueue,
    required bool Function() connected,
    int recipientCount = 0,
    PhotoUpload upload = _upload,
  }) async {
    final global = GlobalUtil();
    final owner = global.userName;
    if (owner == null || owner.isEmpty || peer.isEmpty) return;
    final extension = await supportedImageExtension(path);
    if (await File(path).length() > 5 * 1024 * 1024) {
      throw const FormatException('图片压缩后仍超过5MB，请选择较小的图片');
    }
    if (owner != global.userName) return;
    final key = group ? GlobalUtil.groupConversationKey(peer) : peer;
    // A removed photo ID can still be in the local hidden-message index.
    final now = GlobalUtil.getCurrentTimestamp();
    final id = now > _lastId ? now : _lastId + 1;
    _lastId = id;
    final message = Message(
      msgId: id,
      content: '${owner}_${peer}_$id.$extension',
      isMe: true,
      senderId: owner,
      time: GlobalUtil.formatChatTimestamp(id),
      isRead: false,
      groupReadTimes: group && !privacy.enabled ? {} : null,
      groupRecipientCount: recipientCount,
      conversationId: group ? peer : GlobalUtil.generateSessionId(owner, peer),
      messageType: MessageType.image,
      status: MessageStatus.sending,
      isPrivacy: privacy.enabled,
      privacyReadDelaySeconds: privacy.readDestroySeconds,
      privacyUnreadDelaySeconds: privacy.unreadDestroySeconds,
    );
    final transfer = ChatImageSend._(path);
    _local[message] = transfer;
    if (!global.addMessage(key, message)) throw Exception('图片消息创建失败');
    final cancel = transfer._cancel = CancelToken();
    bool current() =>
        owner == global.userName &&
        global.getChatRecords(key).contains(message) &&
        !cancel.isCancelled;
    try {
      onInserted();
      if (!current()) return;
      if (!connected()) throw Exception('当前网络未连接，请稍后重试');
      final ok = await upload(message, path, cancel, transfer._progress);
      if (!current()) return;
      if (!ok) throw Exception('图片上传失败');
      transfer._progress(1, 1);
      if (!connected() || !enqueue(message)) throw Exception('消息未发送，请重试');
      global.waitForImageReceipt(key, message);
    } catch (_) {
      if (!current()) return;
      global.failPendingImage(key, message);
      rethrow;
    } finally {
      // Dio attaches request data to its token. Don't keep that in chat history.
      transfer._cancel = null;
    }
  }
}

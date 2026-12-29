import '../../../model/messageModel.dart';
import 'chat_attachment_upload.dart';

class ChatStore {
  // Socket receipts can beat both the disk read and the history request.
  final _earlyReceipts = <(String, int, String)>{};

  void _applyEarlyReceipt(String peer, Message message) {
    if (message.isMe &&
        _earlyReceipts.remove((peer, message.msgId, message.conversationId))) {
      message.isRead = true;
      message.status = MessageStatus.read;
    }
  }

  // Cache I/O can finish after a live message or a delivery receipt arrives.
  bool restoreMessages(String peer, List<Message> cached) {
    final before = _earlyReceipts.length;
    final live = messageSnapshot(peer);
    replaceMessages(peer, cached);
    if (live.isNotEmpty) mergeMessages(peer, live);
    return _earlyReceipts.length != before;
  }

  bool applyPrivateReceipt(String peer, int id, String sessionId) {
    final outgoing = messages(peer)
        .where((m) => m.msgId == id && m.isMe && m.conversationId == sessionId)
        .firstOrNull;
    if (outgoing == null) {
      _earlyReceipts.add((peer, id, sessionId));
      if (_earlyReceipts.length > 512) {
        _earlyReceipts.remove(_earlyReceipts.first);
      }
      return false;
    }
    if (outgoing.status == MessageStatus.read && outgoing.isRead) return false;
    outgoing.isRead = true;
    outgoing.status = MessageStatus.read;
    return true;
  }

  final Map<String, List<int>> _unreadMessages = {};
  final Map<String, List<Message>> _chatRecords = {};

  int addUnreadMessage(String conversationId, int messageId) {
    final messageIds = _unreadMessages.putIfAbsent(conversationId, () => []);
    if (!messageIds.contains(messageId)) {
      messageIds.add(messageId);
    }
    return messageIds.length;
  }

  List<int> unreadMessageIds(String conversationId) {
    return List<int>.unmodifiable(_unreadMessages[conversationId] ?? const []);
  }

  int unreadCount(String conversationId) {
    return _unreadMessages[conversationId]?.length ?? 0;
  }

  void clearUnreadMessages(String conversationId) {
    _unreadMessages.remove(conversationId);
  }

  void removeUnreadMessage(String conversationId, int messageId) {
    final ids = _unreadMessages[conversationId];
    if (ids == null) return;
    ids.remove(messageId);
    if (ids.isEmpty) _unreadMessages.remove(conversationId);
  }

  void clearAllUnreadMessages() {
    _unreadMessages.clear();
  }

  bool addMessage(String conversationId, Message message) {
    final messages = _chatRecords.putIfAbsent(conversationId, () => []);
    if (messages.any((item) => item.msgId == message.msgId)) {
      return false;
    }
    _applyEarlyReceipt(conversationId, message);
    messages.add(message);
    return true;
  }

  List<Message> messages(String conversationId) {
    return _chatRecords[conversationId] ?? const [];
  }

  int messageCount(String conversationId) {
    return _chatRecords[conversationId]?.length ?? 0;
  }

  Iterable<String> get conversationIds => _chatRecords.keys;

  List<Message> messageSnapshot(String conversationId) {
    return List<Message>.of(_chatRecords[conversationId] ?? const []);
  }

  String? conversationIdForMessage(int messageId) {
    for (final entry in _chatRecords.entries) {
      if (entry.value.any((message) => message.msgId == messageId)) {
        return entry.key;
      }
    }
    return null;
  }

  void replaceMessages(String conversationId, List<Message> messages) {
    for (final message in messages) {
      _applyEarlyReceipt(conversationId, message);
    }
    _chatRecords[conversationId] = messages;
  }

  void mergeMessages(
    String conversationId,
    List<Message> messages, {
    bool privateHistory = false,
  }) {
    final merged = <int, Message>{
      for (final message in _chatRecords[conversationId] ?? const <Message>[])
        message.msgId: message,
    };
    // Group history can beat the ACK that replaces a temporary message ID.
    // Outgoing photo file names embed that client ID and survive a reconnect.
    final pendingPhotos = <String, int>{
      if (conversationId.startsWith('group:'))
        for (final m in merged.values)
          if (m.isMe &&
              !m.isPrivacy &&
              m.messageType == MessageType.image &&
              (m.status == MessageStatus.sending ||
                  m.status == MessageStatus.failed))
            m.content: m.msgId,
    };
    for (final message in messages) {
      if (pendingPhotos.isNotEmpty &&
          message.isMe &&
          !message.isPrivacy &&
          message.messageType == MessageType.image &&
          message.status != MessageStatus.sending &&
          message.status != MessageStatus.failed) {
        final temporary = pendingPhotos.remove(message.content);
        if (temporary != null && temporary != message.msgId) {
          merged.remove(temporary);
        }
      }
      final local = merged[message.msgId];
      // A history request started before a read receipt may finish afterwards.
      _applyEarlyReceipt(conversationId, message);
      if (local != null &&
          local.isMe == message.isMe &&
          local.isPrivacy == message.isPrivacy &&
          local.conversationId == message.conversationId) {
        if (conversationId.startsWith('group:') &&
            local.groupRecipientCount > message.groupRecipientCount) {
          message.groupRecipientCount = local.groupRecipientCount;
        }
        if (conversationId.startsWith('group:') &&
            message.groupUnreadUserIds == null &&
            local.groupUnreadUserIds != null) {
          final readKeys = message.groupReadTimes?.keys.toSet() ?? const {};
          message.groupUnreadUserIds = local.groupUnreadUserIds!
              .where((id) => !readKeys.contains(id))
              .toList();
        }
      }
      if (local != null &&
          local.isMe == message.isMe &&
          local.isPrivacy == message.isPrivacy &&
          local.conversationId == message.conversationId &&
          (local.isRead || local.status == MessageStatus.read)) {
        // A queued callback may have been lost at disconnect. Keep the local
        // read state, but retry when this chat is visible and connected.
        if (privateHistory &&
            !message.isMe &&
            !message.isRead &&
            message.msgId > 0 &&
            message.status == MessageStatus.sent) {
          addUnreadMessage(conversationId, message.msgId);
        }
        message.isRead = true;
        if (conversationId.startsWith('group:')) {
          if (local.groupReadTimes != null) {
            final times = message.groupReadTimes ??= {};
            for (final entry in local.groupReadTimes!.entries) {
              if ((times[entry.key] ?? 0) == 0) times[entry.key] = entry.value;
            }
            message.groupUnreadUserIds?.removeWhere(times.containsKey);
            if (local.groupRecipientCount > message.groupRecipientCount) {
              message.groupRecipientCount = local.groupRecipientCount;
            }
          }
        } else {
          message.status = MessageStatus.read;
        }
      }
      merged[message.msgId] = message.quote == null && local?.quote != null
          ? message.withQuote(local!.quote!)
          : message;
    }
    final result = merged.values.toList()
      ..sort((left, right) {
        final byTime = left.timestamp.compareTo(right.timestamp);
        return byTime != 0 ? byTime : left.msgId.compareTo(right.msgId);
      });
    _chatRecords[conversationId] = result;
  }

  String? updateMessageStatus(int messageId, MessageStatus status) {
    for (final entry in _chatRecords.entries) {
      for (final message in entry.value) {
        if (message.msgId == messageId && message.isMe) {
          if (message.status != MessageStatus.read) message.status = status;
          if (status == MessageStatus.read) message.isRead = true;
          return entry.key;
        }
      }
    }
    return null;
  }

  String? reconcileMessageId(int clientMessageId, int serverMessageId) {
    for (final entry in _chatRecords.entries) {
      for (final message in entry.value) {
        if (message.msgId == clientMessageId && message.isMe) {
          message.msgId = serverMessageId;
          return entry.key;
        }
      }
    }
    return null;
  }

  void clearMessages(String conversationId) {
    _earlyReceipts.removeWhere((key) => key.$1 == conversationId);
    for (final message
        in _chatRecords.remove(conversationId) ?? const <Message>[]) {
      ChatAttachmentUpload.of(message)?.cancel();
    }
  }

  void clearAllMessages() {
    _earlyReceipts.clear();
    for (final peer in _chatRecords.keys.toList()) {
      clearMessages(peer);
    }
  }

  void markMessageAsRead(String conversationId, int messageId) {
    final messages = _chatRecords[conversationId];
    if (messages == null) return;
    for (final message in messages) {
      if (message.msgId == messageId) {
        message.isRead = true;
        message.status = MessageStatus.read;
        return;
      }
    }
  }

  void markAllIncomingMessagesAsRead(String conversationId) {
    final messages = _chatRecords[conversationId];
    if (messages == null) return;
    for (final message in messages) {
      if (!message.isMe) {
        message.isRead = true;
        message.status = MessageStatus.read;
      }
    }
  }

  void deleteMessage(String conversationId, int messageId) {
    _chatRecords[conversationId]?.removeWhere((message) {
      if (message.msgId != messageId) return false;
      ChatAttachmentUpload.of(message)?.cancel();
      return true;
    });
  }
}

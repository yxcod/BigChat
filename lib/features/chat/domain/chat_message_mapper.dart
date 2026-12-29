import '../../../model/groupMessageModel.dart';
import '../../../model/messageModel.dart';
import 'chat_time_formatter.dart';

class ChatMessageMapper {
  const ChatMessageMapper._();

  static Message fromPrivateRecord(
    MessageModel record, {
    required String currentUserId,
  }) {
    final extensions = MessageExtensions.fromExtendInfo(
      record.extendInfo,
      sender: record.senderName,
      receiver: record.receiverName,
      messageId: record.msgId,
    );
    final isMe = record.senderName == currentUserId;
    return Message(
      msgId: record.msgId ?? 0,
      content:
          extensions.videoCallRecord?.displayText(isMe: isMe) ??
          record.content ??
          '',
      isMe: isMe,
      time: record.timestamp == null
          ? ''
          : ChatTimeFormatter.format(record.timestamp!),
      isRead: record.messageStatus == MessageStatus.read,
      conversationId: record.conversationId ?? '',
      messageType: record.messageType ?? MessageType.text,
      status: record.messageStatus ?? MessageStatus.sent,
      senderId: record.senderName,
      timestamp: record.timestamp ?? 0,
      quote: extensions.quote,
      videoCallRecord: extensions.videoCallRecord,
      isFriendVerification: isFriendVerificationExtendInfo(record.extendInfo),
    );
  }

  static Message fromGroupRecord(
    MessageDetailModel record, {
    required String currentUserId,
    required String conversationId,
  }) {
    final readUserIds = record.readers
        .map((reader) => reader.userId)
        .where((userId) => userId.isNotEmpty)
        .toSet();
    final isMe = record.senderId == currentUserId;

    final unreadUserIds = isMe && record.hasUnreadersField
        ? [
            for (final reader in record.unreaders)
              if (reader.userId.isNotEmpty &&
                  reader.userId != currentUserId &&
                  !readUserIds.contains(reader.userId))
                reader.userId,
          ]
        : null;

    final extensions = MessageExtensions.fromExtendInfo(record.extendInfo);
    return Message(
      msgId: record.msgId,
      content: record.msgContent,
      isMe: isMe,
      time: ChatTimeFormatter.format(record.sendTime),
      groupReadTimes:
          isMe && (record.hasUnreadersField || readUserIds.isNotEmpty)
          ? {
              for (final reader in record.readers)
                if (reader.userId.isNotEmpty && reader.userId != currentUserId)
                  reader.userId: reader.readTime,
            }
          : null,
      groupUnreadUserIds: unreadUserIds,
      groupRecipientCount: isMe
          ? {
              ...readUserIds,
              for (final reader in record.unreaders)
                if (reader.userId.isNotEmpty) reader.userId,
            }.difference({currentUserId}).length
          : 0,
      isRead: isMe
          ? readUserIds.isNotEmpty
          : readUserIds.contains(currentUserId),
      conversationId: conversationId,
      messageType: switch (record.msgType) {
        2 => MessageType.image,
        3 => MessageType.audio,
        4 => MessageType.video,
        5 => MessageType.file,
        6 => MessageType.system,
        _ => MessageType.text,
      },
      status: MessageStatus.sent,
      senderId: record.senderId,
      timestamp: record.sendTime,
      quote: extensions.quote,
      mentions: extensions.mentions,
      groupSystemEvent: extensions.groupSystemEvent,
      videoCallRecord: extensions.videoCallRecord,
      isFriendVerification: isFriendVerificationExtendInfo(record.extendInfo),
    );
  }

  // Avoid replacing the store and writing the entire cache on every refresh.
  // Return null when both ownership and chronological order are already valid.
  static List<Message>? repairGroupCache(List<Message> records, String owner) {
    int compare(Message a, Message b) {
      final time = a.timestamp.compareTo(b.timestamp);
      return time != 0 ? time : a.msgId.compareTo(b.msgId);
    }

    List<Message>? repaired;
    var unordered = false;
    for (var i = 0; i < records.length; i++) {
      final message = records[i];
      if (i > 0 && compare(records[i - 1], message) > 0) unordered = true;
      if (message.isMe != (message.senderId == owner)) {
        repaired ??= List.of(records);
        repaired[i] = rebindOwnership(message, currentUserId: owner);
      }
    }
    if (unordered) (repaired ??= List.of(records)).sort(compare);
    return repaired;
  }

  static Message rebindOwnership(
    Message message, {
    required String currentUserId,
  }) {
    return Message(
      msgId: message.msgId,
      content: message.content,
      isMe: message.senderId == currentUserId,
      time: message.time,
      isRead: message.isRead,
      groupReadTimes: message.senderId == currentUserId
          ? message.groupReadTimes
          : null,
      groupUnreadUserIds: message.senderId == currentUserId
          ? message.groupUnreadUserIds
          : null,
      groupRecipientCount: message.senderId == currentUserId
          ? message.groupRecipientCount
          : 0,
      conversationId: message.conversationId,
      messageType: message.messageType,
      status: message.status,
      senderId: message.senderId,
      timestamp: message.timestamp,
      quote: message.quote,
      mentions: message.mentions,
      groupSystemEvent: message.groupSystemEvent,
      videoCallRecord: message.videoCallRecord,
      isFriendVerification: message.isFriendVerification,
      isPrivacy: message.isPrivacy,
      privacyReadDelaySeconds: message.privacyReadDelaySeconds,
      privacyUnreadDelaySeconds: message.privacyUnreadDelaySeconds,
    );
  }
}

import 'package:flutter_base/features/points/point_message.dart';
import '../features/chat_effects/domain/chat_effect_sticker.dart';
import 'dart:convert';
import '../core/parsing/json_value_parser.dart';

// 消息类型枚举
enum MessageType { text, image, video, audio, file, location, system }

// 消息状态枚举
enum MessageStatus { sending, sent, delivered, read, failed }

class MessageQuote {
  const MessageQuote({
    required this.messageId,
    required this.senderId,
    required this.senderLabel,
    required this.preview,
    required this.messageType,
  });

  final int messageId;
  final String senderId;
  final String senderLabel;
  final String preview;
  final MessageType messageType;

  Map<String, dynamic> toJson() => {
    'messageId': messageId,
    'senderId': senderId,
    'senderLabel': senderLabel,
    'preview': preview,
    'messageType': messageType.name,
  };

  factory MessageQuote.fromJson(Map<String, dynamic> json) {
    return MessageQuote(
      messageId: JsonValueParser.intValue(json['messageId']),
      senderId: JsonValueParser.stringValue(json['senderId']),
      senderLabel: JsonValueParser.stringValue(json['senderLabel']),
      preview: JsonValueParser.stringValue(json['preview']),
      messageType: JsonValueParser.enumValue(
        json['messageType'],
        MessageType.values,
        fallback: MessageType.text,
      ),
    );
  }

  static MessageQuote? fromExtendInfo(dynamic value) {
    try {
      dynamic decoded = value;
      if (decoded is String) {
        final normalized = decoded.trim();
        if (normalized.isEmpty || normalized == '无') return null;
        decoded = jsonDecode(normalized);
      }
      if (decoded is! Map) return null;
      final root = Map<String, dynamic>.from(decoded);
      final quote = root['quote'];
      if (quote is! Map) return null;
      return MessageQuote.fromJson(Map<String, dynamic>.from(quote));
    } catch (_) {
      return null;
    }
  }

  String encodeExtendInfo() => jsonEncode({'quote': toJson()});
}

bool isFriendVerificationExtendInfo(dynamic value) {
  try {
    dynamic decoded = value;
    if (decoded is String) {
      final normalized = decoded.trim();
      if (normalized.isEmpty || normalized == '无') return false;
      decoded = jsonDecode(normalized);
    }
    if (decoded is! Map) return false;
    return decoded['kind']?.toString() == 'friend_verification';
  } catch (_) {
    return false;
  }
}

class MessageMention {
  const MessageMention({required this.userId, required this.label});

  final String userId;
  final String label;

  Map<String, dynamic> toJson() => {'userId': userId, 'label': label};

  factory MessageMention.fromJson(Map<String, dynamic> json) {
    return MessageMention(
      userId: JsonValueParser.stringValue(json['userId']),
      label: JsonValueParser.stringValue(json['label']),
    );
  }
}

class GroupSystemEvent {
  const GroupSystemEvent({
    required this.kind,
    required this.userId,
    required this.nickname,
    this.inviterId = '',
    this.inviterNickname = '',
  });

  final String kind;
  final String userId;
  final String nickname;
  final String inviterId;
  final String inviterNickname;

  Map<String, dynamic> toJson() => {
    'kind': kind,
    'userId': userId,
    'nickname': nickname,
    'inviterId': inviterId,
    'inviterNickname': inviterNickname,
  };

  factory GroupSystemEvent.fromJson(Map<String, dynamic> json) {
    return GroupSystemEvent(
      kind: JsonValueParser.stringValue(json['kind']),
      userId: JsonValueParser.stringValue(json['userId']),
      nickname: JsonValueParser.stringValue(json['nickname']),
      inviterId: JsonValueParser.stringValue(json['inviterId']),
      inviterNickname: JsonValueParser.stringValue(json['inviterNickname']),
    );
  }
}

enum VideoCallOutcome {
  completed,
  rejected,
  noAnswer,
  cancelled,
  busy,
  unavailable,
}

class VideoCallRecord {
  const VideoCallRecord({
    required this.callId,
    required this.outcome,
    required this.callerId,
    required this.peerId,
    this.durationSeconds = 0,
  });

  final String callId;
  final VideoCallOutcome outcome;
  final String callerId;
  final String peerId;
  final int durationSeconds;

  String displayText({required bool isMe}) {
    return switch (outcome) {
      VideoCallOutcome.completed => '通话时长 $formattedDuration',
      VideoCallOutcome.rejected => isMe ? '对方已拒绝' : '已拒绝',
      VideoCallOutcome.noAnswer => isMe ? '对方无人接听' : '未接听',
      VideoCallOutcome.cancelled => isMe ? '已取消' : '对方已取消',
      VideoCallOutcome.busy => isMe ? '对方忙线' : '未接听',
      VideoCallOutcome.unavailable => isMe ? '对方暂时无法接听' : '未接听',
    };
  }

  String get formattedDuration {
    final seconds = durationSeconds < 0 ? 0 : durationSeconds;
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    final remainder = seconds % 60;
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:'
          '${minutes.toString().padLeft(2, '0')}:'
          '${remainder.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:'
        '${remainder.toString().padLeft(2, '0')}';
  }

  Map<String, dynamic> toJson() => {
    'kind': 'video_call',
    'callId': callId,
    'outcome': outcome.name,
    'callerId': callerId,
    'peerId': peerId,
    'durationSeconds': durationSeconds,
  };

  factory VideoCallRecord.fromJson(Map<String, dynamic> json) {
    return VideoCallRecord(
      callId: JsonValueParser.stringValue(json['callId']),
      outcome: JsonValueParser.enumValue(
        json['outcome'],
        VideoCallOutcome.values,
        fallback: VideoCallOutcome.unavailable,
      ),
      callerId: JsonValueParser.stringValue(json['callerId']),
      peerId: JsonValueParser.stringValue(json['peerId']),
      durationSeconds: JsonValueParser.intValue(json['durationSeconds']),
    );
  }
}

class MessageExtensions {
  const MessageExtensions({
    this.quote,
    this.mentions = const [],
    this.groupSystemEvent,
    this.videoCallRecord,
  });

  final MessageQuote? quote;
  final List<MessageMention> mentions;
  final GroupSystemEvent? groupSystemEvent;
  final VideoCallRecord? videoCallRecord;

  static MessageExtensions fromExtendInfo(
    dynamic value, {
    String? sender,
    String? receiver,
    int? messageId,
  }) {
    try {
      dynamic decoded = value;
      if (decoded is String) {
        final normalized = decoded.trim();
        if (normalized.isEmpty || normalized == '无') {
          return const MessageExtensions();
        }
        decoded = jsonDecode(normalized);
      }
      if (decoded is! Map) return const MessageExtensions();
      final root = Map<String, dynamic>.from(decoded);
      // A legacy server can store the compact fallback without a schema change.
      // Bind it to the private chat envelope, never to a user-provided redial ID.
      if (root.length == 1 &&
          root.containsKey('call') &&
          sender != null &&
          receiver != null &&
          messageId != null) {
        final value = root['call'];
        final outcome = value is int && value >= 0
            ? VideoCallOutcome.completed
            : VideoCallOutcome.values
                  .where(
                    (item) =>
                        item != VideoCallOutcome.completed &&
                        item.name == value,
                  )
                  .firstOrNull;
        if (outcome != null) {
          return MessageExtensions(
            videoCallRecord: VideoCallRecord(
              callId: 'private_${sender}_$messageId',
              callerId: sender,
              peerId: receiver,
              outcome: outcome,
              durationSeconds: value is int ? value : 0,
            ),
          );
        }
      }
      final quote = root['quote'] is Map
          ? MessageQuote.fromJson(Map<String, dynamic>.from(root['quote']))
          : null;
      final mentions = root['mentions'] is List
          ? (root['mentions'] as List)
                .whereType<Map>()
                .map(
                  (item) =>
                      MessageMention.fromJson(Map<String, dynamic>.from(item)),
                )
                .where((mention) => mention.userId.isNotEmpty)
                .toList(growable: false)
          : const <MessageMention>[];
      final systemEvent =
          JsonValueParser.stringValue(root['kind']).startsWith('group_member_')
          ? GroupSystemEvent.fromJson(root)
          : null;
      final callRecord =
          JsonValueParser.stringValue(root['kind']) == 'video_call'
          ? VideoCallRecord.fromJson(root)
          : null;
      return MessageExtensions(
        quote: quote,
        mentions: mentions,
        groupSystemEvent: systemEvent,
        videoCallRecord: callRecord,
      );
    } catch (_) {
      return const MessageExtensions();
    }
  }

  String encode() {
    final result = <String, dynamic>{};
    if (quote != null) result['quote'] = quote!.toJson();
    if (mentions.isNotEmpty) {
      result['mentions'] = mentions.map((mention) => mention.toJson()).toList();
    }
    if (groupSystemEvent != null) result.addAll(groupSystemEvent!.toJson());
    if (videoCallRecord != null) result.addAll(videoCallRecord!.toJson());
    return jsonEncode(result);
  }
}

String messageQuotePreview(Message message) {
  if (message.videoCallRecord != null) {
    return '[视频通话] ${message.videoCallRecord!.displayText(isMe: message.isMe)}';
  }
  final value = switch (message.messageType) {
    MessageType.image => '[图片]',
    MessageType.video => '[视频]',
    MessageType.audio => '[语音]',
    MessageType.file => '[文件]',
    MessageType.location => '[位置]',
    MessageType.system => '[系统消息]',
    MessageType.text =>
        ChatEffectSticker.formatPreview(pointPreview(message.content.trim())),
  };
  if (value.length <= 48) return value;
  return '${value.substring(0, 48)}…';
}

class MessageModel {
  String? senderName;
  String? receiverName;
  int? msgId;
  int? timestamp;
  String? content;
  MessageType? messageType;
  MessageStatus? messageStatus;
  String? conversationId;
  dynamic extendInfo;

  MessageModel({
    required this.senderName,
    required this.receiverName,
    required this.msgId,
    required this.timestamp,
    required this.content,
    required this.messageType,
    required this.messageStatus,
    required this.conversationId,
    this.extendInfo,
  });

  factory MessageModel.fromJSON(Map<String, dynamic> json) {
    return MessageModel(
      senderName: JsonValueParser.stringValue(json["senderName"]),
      receiverName: JsonValueParser.stringValue(json["receiverName"]),
      timestamp: JsonValueParser.timestampMillis(
        json["timestamp"],
        fallback: DateTime.now().millisecondsSinceEpoch,
      ),
      msgId: JsonValueParser.intValue(json["msgId"]),
      content: JsonValueParser.stringValue(json["content"]),
      messageType: JsonValueParser.enumValue(
        json["messageType"],
        MessageType.values,
        fallback: MessageType.text,
      ),
      // ChatRecord::MsgStatus 与 Flutter 本地缓存枚举的 2、4 含义不同。
      messageStatus: switch (json['messageStatus']?.toString().trim()) {
        '2' => MessageStatus.failed,
        '4' => MessageStatus.sent,
        _ => JsonValueParser.enumValue(
          json['messageStatus'],
          MessageStatus.values,
          fallback: MessageStatus.sent,
        ),
      },
      conversationId: JsonValueParser.stringValue(json["conversationId"]),
      extendInfo: json['extendInfo'],
    );
  }

  Map<String, dynamic> toJSON() {
    return {
      "senderName": senderName,
      "receiverName": receiverName,
      "timestamp": timestamp,
      "content": content,
      "messageType": messageType?.name,
      "messageStatus": messageStatus?.name,
      "conversationId": conversationId,
      "extendInfo": extendInfo,
    };
  }

  @override
  String toString() {
    return json.encode(toJSON());
  }
}

class Message {
  int msgId;
  final String content;
  final bool isMe;
  final String time;
  final MessageType messageType;
  bool isRead;
  // 仅普通群聊的发件人保存阅读详情。null 表示尚未收到名单。
  Map<String, int>? groupReadTimes;
  List<String>? groupUnreadUserIds;
  int groupRecipientCount;

  bool recordGroupRead(String reader, int time) {
    if (!isMe || isPrivacy || reader.isEmpty || reader == senderId)
      return false;
    final times = groupReadTimes ??= {};
    final previous = times[reader];
    if (previous != null && (previous > 0 || time <= 0)) return false;
    times[reader] = time;
    groupUnreadUserIds?.remove(reader);
    isRead = true;
    return true;
  }

  int groupUnreadCount(int memberCount) {
    final readSet = groupReadTimes?.keys.toSet() ?? const <String>{};
    final explicitUnread =
        groupUnreadUserIds
            ?.where(
              (id) => id.isNotEmpty && id != senderId && !readSet.contains(id),
            )
            .toSet()
            .length ??
        0;
    final recipients = groupRecipientCount > memberCount - 1
        ? groupRecipientCount
        : memberCount - 1;
    if (recipients <= 0 && explicitUnread > 0) return explicitUnread;
    final remaining = recipients - readSet.length;
    return remaining > 0 ? remaining : 0;
  }

  MessageStatus status;
  final String conversationId;
  final String? senderId;
  final int timestamp;
  final MessageQuote? quote;
  final List<MessageMention> mentions;
  final GroupSystemEvent? groupSystemEvent;
  final VideoCallRecord? videoCallRecord;
  final bool isFriendVerification;
  final bool isPrivacy;
  final int privacyReadDelaySeconds;
  final int privacyUnreadDelaySeconds;

  Message({
    required this.msgId,
    required this.content,
    required this.isMe,
    required this.time,
    required this.isRead,
    required this.conversationId,
    this.messageType = MessageType.text,
    this.status = MessageStatus.sent,
    this.groupReadTimes,
    this.groupUnreadUserIds,
    this.groupRecipientCount = 0,
    this.senderId,
    int? timestamp,
    this.quote,
    this.mentions = const [],
    this.groupSystemEvent,
    this.videoCallRecord,
    this.isFriendVerification = false,
    this.isPrivacy = false,
    this.privacyReadDelaySeconds = 10,
    this.privacyUnreadDelaySeconds = 180,
  }) : timestamp = timestamp ?? DateTime.now().millisecondsSinceEpoch;

  Message withQuote(MessageQuote value) {
    return Message(
      msgId: msgId,
      content: content,
      isMe: isMe,
      time: time,
      isRead: isRead,
      groupReadTimes: groupReadTimes,
      groupUnreadUserIds: groupUnreadUserIds,
      groupRecipientCount: groupRecipientCount,
      conversationId: conversationId,
      messageType: messageType,
      status: status,
      senderId: senderId,
      timestamp: timestamp,
      quote: value,
      mentions: mentions,
      groupSystemEvent: groupSystemEvent,
      videoCallRecord: videoCallRecord,
      isFriendVerification: isFriendVerification,
      isPrivacy: isPrivacy,
      privacyReadDelaySeconds: privacyReadDelaySeconds,
      privacyUnreadDelaySeconds: privacyUnreadDelaySeconds,
    );
  }

  // 序列化方法：将Message对象转换为Map<String, dynamic>
  Map<String, dynamic> toJSON() {
    return {
      'msgId': msgId,
      'content': content,
      'isMe': isMe,
      'time': time,
      'messageType': messageType.index,
      'isRead': isRead,
      if (!isPrivacy && groupReadTimes != null) ...{
        'groupReadTimes': groupReadTimes,
        if (groupUnreadUserIds != null)
          'groupUnreadUserIds': groupUnreadUserIds,
        'groupRecipientCount': groupRecipientCount,
      },
      'status': status.index,
      'conversationId': conversationId,
      'senderId': senderId,
      'timestamp': timestamp,
      'quote': quote?.toJson(),
      'mentions': mentions.map((mention) => mention.toJson()).toList(),
      'groupSystemEvent': groupSystemEvent?.toJson(),
      'videoCallRecord': videoCallRecord?.toJson(),
      'isFriendVerification': isFriendVerification,
      'isPrivacy': isPrivacy,
      'privacyReadDelaySeconds': privacyReadDelaySeconds,
      'privacyUnreadDelaySeconds': privacyUnreadDelaySeconds,
    };
  }

  // 反序列化方法：从Map<String, dynamic>创建Message对象
  factory Message.fromJSON(Map<String, dynamic> json) {
    final status = JsonValueParser.enumValue(
      json['status'],
      MessageStatus.values,
      fallback: MessageStatus.sent,
    );
    final readers = JsonValueParser.mapValue(json['groupReadTimes']);
    final rawUnreaders = json['groupUnreadUserIds'];
    final unreadUserIds = rawUnreaders is List
        ? rawUnreaders
              .map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .toList()
        : null;
    return Message(
      msgId: JsonValueParser.intValue(json['msgId']),
      content: JsonValueParser.stringValue(json['content']),
      isMe: JsonValueParser.boolValue(json['isMe']),
      time: JsonValueParser.stringValue(json['time']),
      isRead:
          status == MessageStatus.read ||
          JsonValueParser.boolValue(json['isRead']) ||
          (readers?.isNotEmpty ?? false),
      groupReadTimes: readers?.map(
        (id, time) => MapEntry(id, JsonValueParser.intValue(time)),
      ),
      groupUnreadUserIds: unreadUserIds,
      groupRecipientCount: JsonValueParser.intValue(
        json['groupRecipientCount'],
      ),
      conversationId: JsonValueParser.stringValue(json['conversationId']),
      messageType: JsonValueParser.enumValue(
        json['messageType'],
        MessageType.values,
        fallback: MessageType.text,
      ),
      status: status,
      senderId: json['senderId'] == null
          ? null
          : JsonValueParser.stringValue(json['senderId']),
      timestamp: JsonValueParser.timestampMillis(json['timestamp']),
      quote: json['quote'] is Map
          ? MessageQuote.fromJson(Map<String, dynamic>.from(json['quote']))
          : null,
      mentions: json['mentions'] is List
          ? (json['mentions'] as List)
                .whereType<Map>()
                .map(
                  (item) =>
                      MessageMention.fromJson(Map<String, dynamic>.from(item)),
                )
                .toList(growable: false)
          : const [],
      groupSystemEvent: json['groupSystemEvent'] is Map
          ? GroupSystemEvent.fromJson(
              Map<String, dynamic>.from(json['groupSystemEvent']),
            )
          : null,
      videoCallRecord: json['videoCallRecord'] is Map
          ? VideoCallRecord.fromJson(
              Map<String, dynamic>.from(json['videoCallRecord']),
            )
          : null,
      isFriendVerification: JsonValueParser.boolValue(
        json['isFriendVerification'],
      ),
      isPrivacy: JsonValueParser.boolValue(json['isPrivacy']),
      privacyReadDelaySeconds: JsonValueParser.intValue(
        json['privacyReadDelaySeconds'],
        fallback: 10,
      ),
      privacyUnreadDelaySeconds: JsonValueParser.intValue(
        json['privacyUnreadDelaySeconds'],
        fallback: 180,
      ),
    );
  }
}
// 对应JSON示例
// {
//   "senderName": "user001",
//   "receiverName": "friend001",
//   "timestamp": 1736380800000,
//   "content": "Hello, how are you?",
//   "messageType": "text",
//   "messageStatus": "read",
//   "conversationId": "conv_001"
// }

// 图片消息示例
// {
//   "senderName": "user001",
//   "receiverName": "friend001",
//   "timestamp": 1736380800000,
//   "content": "https://example.com/image.jpg",
//   "messageType": "image",
//   "messageStatus": "sent",
//   "conversationId": "conv_001"
// }

// 语音消息示例
// {
//   "senderName": "user001",
//   "receiverName": "friend001",
//   "timestamp": 1736380800000,
//   "content": "https://example.com/audio.mp3",
//   "messageType": "audio",
//   "messageStatus": "delivered",
//   "conversationId": "conv_001"
// }

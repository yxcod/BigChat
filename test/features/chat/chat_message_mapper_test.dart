import 'package:flutter_base/features/chat/domain/chat_message_mapper.dart';
import 'package:flutter_base/model/groupMessageModel.dart';
import 'package:flutter_base/model/messageModel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('maps a private API record without losing sender metadata', () {
    final record = MessageModel(
      senderName: 'alice',
      receiverName: 'me',
      msgId: 12,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      content: 'hello',
      messageType: MessageType.image,
      messageStatus: MessageStatus.delivered,
      conversationId: 'alice_me',
    );

    final message = ChatMessageMapper.fromPrivateRecord(
      record,
      currentUserId: 'me',
    );

    expect(message.msgId, 12);
    expect(message.isMe, isFalse);
    expect(message.senderId, 'alice');
    expect(message.messageType, MessageType.image);
    expect(message.status, MessageStatus.delivered);
  });

  test('maps and persists friend verification presentation metadata', () {
    final record = MessageModel(
      senderName: 'alice',
      receiverName: 'me',
      msgId: 13,
      timestamp: 1000,
      content: '我申请添加你为好友',
      messageType: MessageType.text,
      messageStatus: MessageStatus.read,
      conversationId: 'alice_me',
      extendInfo: '{"kind":"friend_verification"}',
    );

    final mapped = ChatMessageMapper.fromPrivateRecord(
      record,
      currentUserId: 'me',
    );
    final restored = Message.fromJSON(mapped.toJSON());

    expect(mapped.isFriendVerification, isTrue);
    expect(restored.isFriendVerification, isTrue);
  });

  test('restores a video call record from private server history', () {
    const callRecord = VideoCallRecord(
      callId: 'private_alice_1',
      outcome: VideoCallOutcome.completed,
      callerId: 'alice',
      peerId: 'me',
      durationSeconds: 42,
    );
    final record = MessageModel(
      senderName: 'alice',
      receiverName: 'me',
      msgId: 14,
      timestamp: 1000,
      content: '通话时长 00:42',
      messageType: MessageType.text,
      messageStatus: MessageStatus.sent,
      conversationId: 'alice_me',
      extendInfo: const MessageExtensions(videoCallRecord: callRecord).encode(),
    );

    final mapped = ChatMessageMapper.fromPrivateRecord(
      record,
      currentUserId: 'me',
    );

    expect(mapped.videoCallRecord?.outcome, VideoCallOutcome.completed);
    expect(mapped.videoCallRecord?.formattedDuration, '00:42');
  });

  test('maps group read state for incoming and outgoing records', () {
    final outgoing = MessageDetailModel(
      msgId: 20,
      groupId: 5,
      senderId: 'me',
      msgContent: 'sent',
      msgType: 1,
      sendTime: DateTime.now().millisecondsSinceEpoch,
      readers: [ReaderModel(userId: 'alice')],
    );
    final incoming = MessageDetailModel(
      msgId: 21,
      groupId: 5,
      senderId: 'alice',
      msgContent: 'photo',
      msgType: 2,
      sendTime: DateTime.now().millisecondsSinceEpoch,
      readers: [ReaderModel(userId: 'me')],
    );

    final outgoingMessage = ChatMessageMapper.fromGroupRecord(
      outgoing,
      currentUserId: 'me',
      conversationId: '5',
    );
    final incomingMessage = ChatMessageMapper.fromGroupRecord(
      incoming,
      currentUserId: 'me',
      conversationId: '5',
    );

    expect(outgoingMessage.isMe, isTrue);
    expect(outgoingMessage.isRead, isTrue);
    expect(incomingMessage.isMe, isFalse);
    expect(incomingMessage.isRead, isTrue);
    expect(incomingMessage.messageType, MessageType.image);
    expect(incomingMessage.senderId, 'alice');
  });

  test('unchanged groups skip writes and stale rows are repaired once', () {
    Message row(int id, String sender, bool mine) => Message(
      msgId: id,
      content: 'x',
      isMe: mine,
      time: '10:00',
      isRead: false,
      conversationId: '5',
      senderId: sender,
      timestamp: 1000,
    );
    final old = [row(3, 'me', false), row(1, 'alice', false)];
    final fixed = ChatMessageMapper.repairGroupCache(old, 'me')!;
    expect(fixed.first, same(old.last));
    expect(fixed.last.isMe, isTrue);
    expect(old.first.isMe, isFalse);
    expect(ChatMessageMapper.repairGroupCache(fixed, 'me'), isNull);
    expect(
      ChatMessageMapper.repairGroupCache(fixed.reversed.toList(), 'me'),
      fixed,
    );
  });

  test('rebinds cached group ownership to the currently logged-in user', () {
    final cachedForAlice = Message(
      msgId: 30,
      content: 'cached',
      isMe: true,
      time: '10:00',
      isRead: false,
      conversationId: '5',
      senderId: 'alice',
      timestamp: 1000,
    );

    final viewedByBob = ChatMessageMapper.rebindOwnership(
      cachedForAlice,
      currentUserId: 'bob',
    );

    expect(viewedByBob.isMe, isFalse);
    expect(viewedByBob.senderId, 'alice');
    expect(viewedByBob.timestamp, 1000);
  });

  test('rebinds ownership without stripping privacy metadata', () {
    final privacyMessage = Message(
      msgId: 33,
      content: '仅保存在内存中的内容',
      isMe: false,
      time: '10:00',
      isRead: false,
      conversationId: '5',
      senderId: 'alice',
      timestamp: 1000,
      isPrivacy: true,
      privacyReadDelaySeconds: 25,
      privacyUnreadDelaySeconds: 240,
    );

    final rebound = ChatMessageMapper.rebindOwnership(
      privacyMessage,
      currentUserId: 'bob',
    );

    expect(rebound.isPrivacy, isTrue);
    expect(rebound.privacyReadDelaySeconds, 25);
    expect(rebound.privacyUnreadDelaySeconds, 240);
  });

  test('maps server voice type to an audio message', () {
    final record = MessageDetailModel(
      msgId: 31,
      groupId: 5,
      senderId: 'alice',
      msgContent: '{"audioName":"voice.m4a","durationMs":2400}',
      msgType: 3,
      sendTime: DateTime.now().millisecondsSinceEpoch,
    );

    final message = ChatMessageMapper.fromGroupRecord(
      record,
      currentUserId: 'me',
      conversationId: '5',
    );

    expect(message.messageType, MessageType.audio);
    expect(message.senderId, 'alice');
  });

  test('maps server file type to a file message', () {
    final record = MessageDetailModel(
      msgId: 32,
      groupId: 5,
      senderId: 'alice',
      msgContent: '{"storedName":"a.pdf","originalName":"资料.pdf"}',
      msgType: 5,
      sendTime: DateTime.now().millisecondsSinceEpoch,
    );

    final message = ChatMessageMapper.fromGroupRecord(
      record,
      currentUserId: 'me',
      conversationId: '5',
    );

    expect(message.messageType, MessageType.file);
  });

  test('maps group mentions from persisted extension metadata', () {
    final metadata = MessageExtensions(
      mentions: const [MessageMention(userId: 'me', label: '小明')],
    ).encode();
    final record = MessageDetailModel(
      msgId: 40,
      groupId: 5,
      senderId: 'alice',
      msgContent: '@小明 下午开会',
      msgType: 1,
      extendInfo: metadata,
      sendTime: 1000,
    );

    final message = ChatMessageMapper.fromGroupRecord(
      record,
      currentUserId: 'me',
      conversationId: '5',
    );

    expect(message.mentions.single.userId, 'me');
    expect(Message.fromJSON(message.toJSON()).mentions.single.label, '小明');
  });

  test('maps a persisted member join event as a system message', () {
    const event = GroupSystemEvent(
      kind: 'group_member_joined',
      userId: 'new-user',
      nickname: '新成员',
      inviterId: 'owner',
      inviterNickname: '群主',
    );
    final record = MessageDetailModel(
      msgId: 41,
      groupId: 5,
      senderId: 'new-user',
      msgContent: '群主邀请新成员加入了群聊',
      msgType: 6,
      extendInfo: const MessageExtensions(groupSystemEvent: event).encode(),
      sendTime: 1001,
    );

    final message = ChatMessageMapper.fromGroupRecord(
      record,
      currentUserId: 'me',
      conversationId: '5',
    );

    expect(message.messageType, MessageType.system);
    expect(message.groupSystemEvent?.userId, 'new-user');
    expect(message.groupSystemEvent?.nickname, '新成员');
  });
}

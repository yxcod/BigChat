import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_base/features/chat/domain/chat_message_mapper.dart';
import 'package:flutter_base/model/messageModel.dart';
import 'package:flutter_base/utils/gloabl.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_base/utils/storageUtil.dart';

const id = 1790000000001;

Message incoming({int status = 1}) => ChatMessageMapper.fromPrivateRecord(
  MessageModel.fromJSON({
    'senderName': 'bob',
    'receiverName': 'alice',
    'timestamp': id,
    'msgId': id,
    'messageType': 0,
    'messageStatus': status,
    'conversationId': 'bob_alice',
    'content': 'offline',
  }),
  currentUserId: 'alice',
);

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory cache;
  final global = GlobalUtil();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    cache = Directory.systemTemp.createTempSync('private_history_');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async => cache.path,
    );
    await StorageUtil.init();
    global.userName = 'alice';
  });

  tearDown(() {
    global.resetSessionState();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    cache.deleteSync(recursive: true);
  });

  testWidgets(
    'offline body survives a newer local clock and overlapping history loads',
    (tester) async {
      global.addMessage(
        'bob',
        Message(
          msgId: id + 1,
          timestamp: id + 1,
          isMe: true,
          isRead: true,
          content: 'local',
          conversationId: 'bob_alice',
          time: '12:00',
        ),
      );
      bool needsSync() => global.needsPrivateHistory(
        'bob',
        updateTime: id,
        lastMsgId: '$id',
        unreadCount: 1,
      );
      expect(needsSync(), true);
      final badges = <int>[];
      global.onUnreadCountChanged = (peer, count) => badges.add(count);
      await tester.runAsync(() async {
        await global.mergeChatRecords('bob', [incoming()], restoreUnread: true);
        await global.mergeChatRecords('bob', [
          incoming(),
        ], privateHistory: true);
      });
      binding.scheduleFrame();
      await tester.pump();
      expect(badges.last, 1);
      expect(needsSync(), false);
      expect(global.getChatRecords('bob').map((m) => m.content), [
        'offline',
        'local',
      ]);
      final packets = <Map<String, dynamic>>[];
      bool send(Map<String, dynamic> packet) {
        packets.add(packet);
        return true;
      }

      global.acknowledgeVisiblePrivateMessages('bob', send);
      expect(packets, isEmpty);
      global.activateConversation('bob');
      global.acknowledgeVisiblePrivateMessages('bob', (_) => false);
      expect(global.getUnreadCount('bob'), 1);
      global.acknowledgeVisiblePrivateMessages('bob', send);
      binding.scheduleFrame();
      await tester.pump();
      expect(packets.single['msgId'], id);
      expect(packets.single['sessionId'], 'bob_alice');
      expect(badges.last, 0);
      expect(global.getChatRecords('bob').first.isRead, true);
      global.resetSessionState();
    },
  );

  testWidgets(
    'reopening retries a lost read when the server still reports sent',
    (tester) async {
      global.addMessage('bob', incoming(status: 3));
      await tester.runAsync(() async {
        await global.mergeChatRecords('bob', [
          incoming(),
        ], privateHistory: true);
      });
      expect(global.getUnreadMessages('bob'), [id]);
      expect(global.getChatRecords('bob').single.isRead, true);
      global.activateConversation('bob');
      global.acknowledgeVisiblePrivateMessages('bob', (_) => true);
      await tester.runAsync(() async {
        await global.mergeChatRecords('bob', [
          incoming(status: 3),
        ], privateHistory: true);
      });
      expect(global.getUnreadMessages('bob'), isEmpty);
      global.resetSessionState();
      binding.scheduleFrame();
      await tester.pump();
    },
  );
}

import 'dart:async';
import 'dart:io';
import 'package:flutter/services.dart';

import 'package:flutter/material.dart';
import 'package:flutter_base/api/groupChatRecordAPI.dart';
import 'package:flutter_base/features/chat/data/conversation_snapshot_store.dart';
import 'package:flutter_base/features/lan/lan_history.dart';
import 'package:flutter_base/features/lan/lan_transfer.dart';
import 'package:flutter_base/model/conversationModel.dart';
import 'package:flutter_base/model/groupConversationModel.dart';
import 'package:flutter_base/pages/mainPages/chatPage.dart';
import 'package:flutter_base/utils/gloabl.dart';
import 'package:flutter_base/utils/storageUtil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory cache;
  final global = GlobalUtil();
  const now = 1790000000000;
  final privateRow = ConversationModel.formJSON({
    'user1Id': 'bob',
    'user2Id': 'alice',
    'lastMsg': 'first private',
    'updateTime': now,
    'unreadCount': 1,
  });
  final group = Chat(
    name: 'study group',
    avatar: '',
    lastMessage: 'cached group',
    time: '12:00',
    unreadCount: 0,
    userName: '123456',
    isGroup: true,
    updateTime: now,
  );

  setUp(() async {
    cache = Directory.systemTemp.createTempSync('conversation_refresh_');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async =>
          call.method == 'getApplicationDocumentsDirectory' ||
              call.method == 'getApplicationSupportDirectory'
          ? cache.path
          : Completer<String>().future,
    );
    SharedPreferences.setMockInitialValues({});
    await StorageUtil.init();
    await ConversationSnapshotStore().save("alice", const []);
    global.userName = 'alice';
    global.token = 'test-only';
  });
  tearDown(() {
    global.resetSessionState();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    cache.deleteSync(recursive: true);
  });

  test(
    'only the old empty group response and valid empty arrays are empty',
    () {
      expect(parseGroupConversations({'code': 101}), isEmpty);
      expect(
        parseGroupConversations({'code': 100, 'conversations': []}),
        isEmpty,
      );
      expect(
        parseGroupConversations({
          'code': 100,
          'conversations': [
            {'groupId': 123},
          ],
        }).single.groupId,
        123,
      );
      for (final bad in [
        {'code': 500},
        {'code': 101, 'error': 'db'},
        {'code': 100},
        {'code': 100, 'conversations': null},
      ]) {
        expect(() => parseGroupConversations(bad), throwsException);
      }
    },
  );

  Future<void> show(
    WidgetTester tester, {
    required Future<List<ConversationModel>> Function(String) private,
    Future<List<GroupConversationModel>> Function(String)? groups,
    List<Chat> cached = const [],
    bool noProfiles = false,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Chatpage(
          chatList: cached,
          loadNotices: (_) async => {
            'code': 100,
            'latest': 0,
            'read': 0,
            'rows': [],
          },
          loadPrivate: private,
          loadGroupChats:
              groups ?? (_) async => parseGroupConversations({'code': 101}),
          loadGroups: (_) async => noProfiles ? throw Exception('offline') : [],
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    global.resetSessionState();
    await tester.pump();
  }

  testWidgets(
    'first private row is visible without any group or cached friend',
    (tester) async {
      await show(tester, private: (_) async => [privateRow]);
      expect(find.text('first private'), findsOneWidget);
      expect(find.text('bob'), findsOneWidget);
      expect(
        ConversationSnapshotStore().load('alice').single['userName'],
        'bob',
      );
      await close(tester);
    },
  );
  testWidgets(
    'a failed group request retains groups and updates private rows',
    (tester) async {
      await show(
        tester,
        private: (_) async => [privateRow],
        groups: (_) async => throw Exception('offline'),
        cached: [group],
      );
      expect(find.text('first private'), findsOneWidget);
      expect(find.text('cached group'), findsOneWidget);
      expect(ConversationSnapshotStore().load('alice'), hasLength(2));
      await close(tester);
    },
  );
  testWidgets(
    'failed private and group profile requests do not suppress group rows',
    (tester) async {
      await show(
        tester,
        private: (_) async => throw Exception('offline'),
        noProfiles: true,
        groups: (_) async => [
          GroupConversationModel(
            groupId: 123456,
            lastMsg: 'first group',
            updateTime: now,
          ),
        ],
      );
      expect(find.text('first group'), findsOneWidget);
      await close(tester);
    },
  );
  testWidgets(
    'incoming first message beats a stale empty request, replay does not double count',
    (tester) async {
      final stale = Completer<List<ConversationModel>>();
      var loads = 0;
      await show(
        tester,
        private: (_) =>
            ++loads == 1 ? stale.future : Future.value([privateRow]),
      );
      final dynamic page = tester.state(find.byType(Chatpage));
      final msg = {
        'type': 'message',
        'msgId': 77,
        'sendTime': now,
        'sendUserId': 'bob',
        'receiveId': 'alice',
        'msgContent': 'live first',
        'sessionId': 'bob_alice',
        'msgType': 1,
      };
      page.handleWebSocketMessage(msg);
      page.handleWebSocketMessage(msg);
      await tester.pump();
      expect(find.text('live first'), findsOneWidget);
      expect(global.getUnreadCount('bob'), 1);
      expect(global.getChatRecords('bob'), hasLength(1));
      await page.fetchConversations();
      stale.complete([]);
      await tester.pump();
      await tester.pump();
      expect(loads, 2);
      expect(find.text('first private'), findsOneWidget);
      await close(tester);
    },
  );
  testWidgets('switching accounts discards old in-flight responses', (
    tester,
  ) async {
    final old = Completer<List<ConversationModel>>();
    await show(tester, private: (_) => old.future);
    global.userName = 'charlie';
    old.complete([privateRow]);
    await tester.pump();
    expect(find.text('first private'), findsNothing);
    expect(ConversationSnapshotStore().load('charlie'), isEmpty);
    await close(tester);
  });

  testWidgets(
    'first group message works while private refresh is pending and is deduplicated',
    (tester) async {
      final slow = Completer<List<ConversationModel>>();
      await show(tester, private: (_) => slow.future);
      final dynamic page = tester.state(find.byType(Chatpage));
      final event = {
        'type': 'groupChat',
        'groupId': 123456,
        'sendUserId': 'bob',
        'msgId': 901,
        'msgContent': 'group live',
        'sendTime': now,
      };
      page.handleWebSocketMessage(event);
      page.handleWebSocketMessage(event);
      await tester.pump();
      expect(find.textContaining('group live'), findsOneWidget);
      expect(global.getUnreadCount('group:123456'), 1);
      slow.complete([]);
      await close(tester);
    },
  );

  testWidgets(
    'deleting a friend clears its row and badge without touching common groups, even during refresh',
    (tester) async {
      final slow = Completer<List<ConversationModel>>();
      await show(
        tester,
        private: (_) => slow.future,
        groups: (_) async => throw Exception('offline'),
        cached: [group],
      );
      final dynamic page = tester.state(find.byType(Chatpage));
      page.handleWebSocketMessage({
        'type': 'message',
        'msgId': 88,
        'sendTime': now,
        'sendUserId': 'bob',
        'receiveId': 'alice',
        'msgContent': 'old chat',
        'sessionId': 'bob_alice',
      });
      await tester.pump();
      expect(find.text('old chat'), findsOneWidget);
      await tester.runAsync(() async {
        final history = LanHistory('alice', 'bob');
        final source = await File('${cache.path}/sample').writeAsString('abc');
        final local = await history.save(
          source,
          const Offer('sample', 3, 0),
          true,
        );
        expect(await local.file.exists(), true);
        await global.removeFriendAndChat('bob');
        expect(await local.file.exists(), false);
        expect(await source.exists(), true);
      });
      slow.complete([privateRow]);
      await tester.pump();
      await tester.pump();
      expect(find.text('old chat'), findsNothing);
      expect(find.text('first private'), findsNothing);
      expect(find.text('cached group'), findsOneWidget);
      expect(global.getUnreadCount('bob'), 0);
      expect(global.getChatRecords('bob'), isEmpty);
      expect(
        ConversationSnapshotStore().load('alice').single['userName'],
        '123456',
      );
      await close(tester);
    },
  );
}

import 'package:flutter_base/features/chat/domain/chat_realtime_event.dart';
import 'package:flutter_base/shared/widgets/chat_image_bubble.dart';
import 'package:flutter_base/shared/widgets/fullscreen_image_viewer.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_base/core/navigation/app_route_observer.dart';
import 'package:flutter_base/model/messageModel.dart';
import 'package:flutter_base/pages/chatDialog.dart';
import 'package:flutter_base/pages/groupPages/groupChatDialog.dart';
import 'package:flutter_base/shared/widgets/top_aligned_reversed_list.dart';
import 'package:flutter_base/utils/WebSocketManager.dart';
import 'package:flutter_base/utils/gloabl.dart';
import 'package:flutter_base/utils/storageUtil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../support/photo_cache.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  final global = GlobalUtil();
  late Directory cache;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    cache = Directory.systemTemp.createTempSync('chat_view_');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (_) async => cache.path,
    );
    await StorageUtil.init();
    global.userName = 'alice';
    global.token = 'test';
  });
  tearDown(() {
    WebSocketManager().disconnect();
    global.resetSessionState();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    cache.deleteSync(recursive: true);
  });

  testWidgets('回执在会话关闭时到达，磁盘恢复后仍为已读，清空使旧分页失效', (tester) async {
    await tester.runAsync(() async {
      for (final group in [false, true]) {
        final key = group ? 'group:9' : 'bob';
        final pager = global.historyPager(key);
        final row = Message(
          msgId: 42,
          content: 'test',
          isMe: true,
          isRead: false,
          time: '12:00',
          senderId: 'alice',
          conversationId: group ? '9' : 'bob_alice',
        );
        await global.replaceChatRecords(key, [row]);
        global.receiveReadEvent(
          ChatRealtimeEvent.parse(
            group
                ? {
                    'type': 'groupChatReadCallback',
                    'code': 100,
                    'groupId': 9,
                    'reader': 'bob',
                    'readThroughMsgId': 42,
                    'readTime': 100,
                  }
                : {
                    'type': 'read_ack',
                    'reader': 'bob',
                    'msgId': 42,
                    'sessionId': 'bob_alice',
                  },
          ),
        );
        expect(row.isRead, isTrue);
        await global.mergeChatRecords(key, [
          Message.fromJSON({
            ...row.toJSON(),
            'status': 1,
            'isRead': false,
            'groupReadTimes': null,
          }),
        ]);
        await global.flushChatRecordsToLocal();
        global.clearChatRecords(key);
        expect(global.isCurrentHistory(key, pager), isFalse);
        await global.hydrateChatRecords(key);
        final restored = global.getChatRecords(key).single;
        expect(restored.isRead, isTrue);
        if (group) expect(restored.groupReadTimes, {'bob': 100});
      }
    });
  });

  for (final group in [false, true]) {
    testWidgets('${group ? "群聊" : "私聊"}上翻后查看图片、返回及刷新不跳到底部', (tester) async {
      installPhotoCache();
      final nav = GlobalKey<NavigatorState>();
      final key = group ? 'group:9' : 'bob';
      await tester.runAsync(
        () => global.replaceChatRecords(key, [
          for (var i = 1; i <= 75; i++)
            Message(
              msgId: i,
              content: i.isEven ? 'photo_$i.jpg' : '测试消息 $i',
              messageType: i.isEven ? MessageType.image : MessageType.text,
              isMe: true,
              senderId: 'alice',
              conversationId: group ? '9' : 'bob_alice',
              time: '12:00',
              isRead: true,
              groupReadTimes: group ? {'bob': 1700000000000} : null,
              status: group ? MessageStatus.sent : MessageStatus.read,
            ),
        ]),
      );
      await tester.pumpWidget(
        MaterialApp(
          navigatorObservers: [appRouteObserver],
          navigatorKey: nav,
          home: const Scaffold(),
        ),
      );
      void enter() => nav.currentState!.push(
        MaterialPageRoute<void>(
          settings: const RouteSettings(arguments: 'bob'),
          builder: (_) => group
              ? GroupChatDialogPage(groupId: 9, groupName: '测试')
              : ChatDialogPage(),
        ),
      );
      enter();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      final list = find.byType(TopAlignedReversedList);
      final controller = tester.widget<TopAlignedReversedList>(list).controller;
      expect(controller.offset, 0);
      await tester.drag(list, const Offset(0, 430));
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump();
      await waitForPhoto(
        tester,
        () => find.byType(ChatImageBubble).hitTestable().evaluate().isNotEmpty,
      );
      await tester.pump(const Duration(milliseconds: 300));
      final position = controller.offset;
      expect(position, greaterThan(200));
      await tester.tap(find.byType(ChatImageBubble).hitTestable().first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(FullscreenImageViewer), findsOneWidget);
      nav.currentState!.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      global.privacyUnlocked.value++;
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(controller.offset, closeTo(position, 1));
      nav.currentState!.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      enter();
      await tester.pump();
      expect(find.text(group ? '1人已读 · 0人未读' : '已读'), findsWidgets);
      expect(find.text('未读'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      WebSocketManager().disconnect();
      await tester.pump(const Duration(seconds: 7));
    });
  }
}

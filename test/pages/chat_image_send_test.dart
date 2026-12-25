import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_base/features/chat/application/chat_image_send.dart';
import 'package:flutter_base/features/chat/application/chat_store.dart';
import 'package:flutter_base/features/chat/data/chat_local_cache.dart';
import 'package:flutter_base/features/privacy/domain/privacy_settings.dart';
import 'package:flutter_base/model/messageModel.dart';
import 'package:flutter_base/pages/chatDialog.dart';
import 'package:flutter_base/pages/groupPages/groupChatDialog.dart';
import 'package:flutter_base/shared/widgets/chat_image_bubble.dart';
import 'package:flutter_base/shared/widgets/fullscreen_image_viewer.dart';
import 'package:flutter_base/shared/widgets/media_progress_ring.dart';
import 'package:flutter_base/utils/gloabl.dart';
import 'package:flutter_base/utils/storageUtil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../support/photo_cache.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  final global = GlobalUtil();
  late Directory dir;
  late String path;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    dir = Directory.systemTemp.createTempSync('chat_photo_');
    path = '${dir.path}/local.png';
    File(path).writeAsBytesSync(PhotoResponse.bytes);
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (_) async => dir.path,
    );
    await StorageUtil.init();
    global.userName = 'me';
    global.token = 'test';
  });
  tearDown(() {
    global.resetSessionState();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    dir.deleteSync(recursive: true);
  });

  for (final group in [false, true]) {
    final key = group ? 'group:9' : 'bob';
    final label = group ? '群聊' : '私聊';
    Future<void> send(
      PhotoUpload upload, {
      bool privacy = false,
      void Function()? inserted,
      bool Function(Message)? enqueue,
      bool Function()? connected,
    }) => ChatImageSend.send(
      path: path,
      peer: group ? '9' : 'bob',
      group: group,
      privacy: PrivacySettings(enabled: privacy),
      connected: connected ?? () => true,
      onInserted: inserted ?? () {},
      enqueue: enqueue ?? (m) => true,
      upload: upload,
    );

    Widget bubble(Message message) => MaterialApp(
      home: Scaffold(
        body: group
            ? GroupMessageBubble(
                message: message,
                currentUserAvatar: 'init',
                onReadStatusTap: () {},
                unreadCount: 0,
                groupMembers: const [],
                onDelete: () {},
                onQuote: () {},
                onMention: (_, _) {},
              )
            : MessageBubble(
                message: message,
                friendInfo: null,
                currentUserAvatar: 'init',
                onDelete: () {},
                onQuote: () {},
              ),
      ),
    );

    testWidgets('$label 先显示本地图片，上传到99%等待确认，回执后保留同一条消息', (tester) async {
      final requests = installPhotoCache();
      late Completer<void> started;
      late Completer<bool> finish;
      late Future<void> task;
      late ProgressCallback progress;
      var inserted = false;
      var queued = 0;
      await tester.runAsync(() async {
        started = Completer<void>();
        finish = Completer<bool>();
        task = send(
          (m, local, token, cb) {
            expect(inserted, isTrue);
            expect(global.getChatRecords(key).single, same(m));
            expect(local, path);
            progress = cb;
            started.complete();
            return finish.future;
          },
          inserted: () => inserted = true,
          enqueue: (m) {
            queued++;
            return true;
          },
        );
        await Future.any([
          started.future,
          task,
        ]).timeout(const Duration(seconds: 4));
      });
      final m = global.getChatRecords(key).single;
      expect(m.toJSON().toString(), isNot(contains(path)));
      await tester.pumpWidget(bubble(m));
      await tester.pump();
      expect(find.text('0%'), findsOneWidget);
      expect(find.text('发送中'), findsOneWidget);
      final image = find.byType(ChatImageBubble);
      final source =
          tester.widget<ChatImageBubble>(image).imageProvider as ResizeImage;
      expect((source.imageProvider as FileImage).file.path, path);
      progress(38, 100);
      progress(30, 100);
      progress(40, -1);
      await tester.pump();
      expect(find.text('38%'), findsOneWidget);
      expect(queued, 0);
      await tester.tap(image);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 230));
      final viewer = find.byType(FullscreenImageViewer);
      expect(
        tester.widget<FullscreenImageViewer>(viewer).imageProvider,
        isA<FileImage>(),
      );
      Navigator.pop(tester.element(viewer));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 230));
      progress(100, 100);
      await tester.pump();
      expect(find.text('99%'), findsOneWidget);
      expect(queued, 0);
      await tester.runAsync(() async {
        finish.complete(true);
        await task;
      });
      await tester.pump();
      expect(queued, 1);
      expect(m.status, MessageStatus.sending);
      expect(find.text('99%'), findsOneWidget);
      if (group) global.reconcileOutgoingMessageId(m.msgId, 42);
      global.updateOutgoingMessageStatus(m.msgId, MessageStatus.sent);
      await tester.pumpWidget(bubble(m));
      expect(find.byType(MediaProgressRing), findsNothing);
      expect(find.text(group ? '已发送' : '未读'), findsOneWidget);
      expect(global.getChatRecords(key).single, same(m));
      expect(requests.urls, isEmpty);
      global.resetSessionState();
    });

    test('$label 断网、上传拒绝或消息入队失败均保留失败状态', () async {
      for (final mode in ['offline', 'disconnect', 'http', 'queue']) {
        var online = mode != 'offline';
        var queued = false;
        await expectLater(
          send(
            (m, p, t, cb) async {
              if (mode == 'disconnect') online = false;
              return mode != 'http';
            },
            connected: () => online,
            enqueue: (m) {
              queued = true;
              return false;
            },
          ),
          throwsException,
        );
        expect(queued, mode == 'queue');
        final message = global.getChatRecords(key).single;
        expect(message.status, MessageStatus.failed);
        expect(ChatImageSend.of(message)!.path, path);
        global.clearChatRecords(key);
      }
    });

    test('$label 删除或隐私销毁中的图片不再发送', () async {
      for (final privacy in [false, true]) {
        var queued = false;
        await send(
          (m, p, t, cb) async {
            expect(m.isPrivacy, privacy);
            if (privacy) {
              global.destroyPrivacyMessage(m.msgId);
            } else {
              ChatImageSend.of(m)!.cancel();
              global.deleteMessage(key, m.msgId);
              expect(t.isCancelled, true);
            }
            return true;
          },
          privacy: privacy,
          enqueue: (m) {
            queued = true;
            return true;
          },
        );
        expect(queued, isFalse);
        expect(global.getChatRecords(key), isEmpty);
      }
    });
  }

  testWidgets('回执超时退出发送中，迟到的成功回执可修正状态，已读不回滚', (tester) async {
    final image = Message(
      msgId: 8,
      content: 'a.png',
      isMe: true,
      time: '12:00',
      isRead: false,
      conversationId: 'bob_me',
      messageType: MessageType.image,
      status: MessageStatus.sending,
    );
    global.addMessage('bob', image);
    global.waitForImageReceipt('bob', image);
    await tester.pump(const Duration(seconds: 31));
    expect(image.status, MessageStatus.failed);
    global.updateOutgoingMessageStatus(8, MessageStatus.sent);
    expect(image.status, MessageStatus.sent);
    global.markMessageAsRead('bob', 8);
    global.failPendingImage('bob', image);
    expect(image.status, MessageStatus.read);
    global.resetSessionState();
  });

  test('更换账号后不再发送之前选择的图片', () async {
    var queued = false;
    await ChatImageSend.send(
      path: path,
      peer: 'bob',
      group: false,
      privacy: const PrivacySettings(),
      onInserted: () {},
      connected: () => true,
      upload: (m, p, t, cb) async {
        global.userName = 'other';
        return true;
      },
      enqueue: (m) {
        queued = true;
        return true;
      },
    );
    expect(queued, isFalse);
    expect(global.getChatRecords('bob'), isEmpty);
  });

  test('群聊重连时历史记录先于回执返回，同一上传只保留一个气泡', () {
    final store = ChatStore();
    Message photo(int id, MessageStatus status, {bool mine = true}) => Message(
      msgId: id,
      content: 'me_9_123.png',
      isMe: mine,
      senderId: mine ? 'me' : 'other',
      time: '12:00',
      isRead: false,
      conversationId: '9',
      messageType: MessageType.image,
      status: status,
    );
    store.addMessage('group:9', photo(123, MessageStatus.sending));
    store.mergeMessages('group:9', [
      photo(100, MessageStatus.sent, mine: false),
    ]);
    expect(store.messageCount('group:9'), 2);
    store.mergeMessages('group:9', [photo(200, MessageStatus.sent)]);
    store.reconcileMessageId(123, 200);
    expect(
      store.messages('group:9').map((m) => m.msgId),
      unorderedEquals([100, 200]),
    );
  });

  test('重启不会把未完成的图片恢复为无限上传，普通文本不受影响', () async {
    final cache = ChatLocalCache();
    await cache.save('me', 'bob', [
      for (final type in [MessageType.image, MessageType.text])
        Message(
          msgId: type.index,
          content: 'tmp',
          isMe: true,
          time: '12:00',
          isRead: false,
          conversationId: 'bob_me',
          messageType: type,
          status: MessageStatus.sending,
        ),
    ]);
    final restored = await cache.load('me', 'bob');
    expect(restored.first.status, MessageStatus.failed);
    expect(restored.last.status, MessageStatus.sending);
  });
}

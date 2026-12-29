import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import 'package:flutter/material.dart';
import 'package:flutter_base/core/media/chat_file.dart';
import 'package:flutter_base/features/chat/application/chat_attachment_upload.dart';
import 'package:flutter_base/features/chat/application/chat_store.dart';
import 'package:flutter_base/model/messageModel.dart';
import 'package:flutter_base/pages/chatDialog.dart';
import 'package:flutter_base/shared/widgets/app_video_player.dart';
import 'package:flutter_base/shared/widgets/chat_file_message.dart';
import 'package:flutter_base/utils/gloabl.dart';
import 'package:flutter_base/utils/storageUtil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/photo_cache.dart';

Message pending(int id, MessageType type) => Message(
  msgId: id,
  content: type == MessageType.file
      ? const ChatFilePayload(
          storedName: 'a.zip',
          originalName: '资料.zip',
          sizeBytes: 1024,
          ownerId: 'me',
        ).encode()
      : 'video.mp4',
  isMe: true,
  isRead: false,
  time: '12:00',
  conversationId: 'me_bob',
  messageType: type,
  status: MessageStatus.sending,
);

void main() {
  for (final type in [MessageType.file, MessageType.video]) {
    test('$type 删除取消请求，旧回调不会发送消息或影响新任务', () async {
      final store = ChatStore();
      final message = pending(1, type);
      store.addMessage('bob', message);
      var changes = 0;
      final task = ChatAttachmentUpload(message, () => changes++);
      final response = Completer<void>();
      var queued = 0;
      final sending = task.send(
        upload: () => response.future,
        enqueue: () {
          queued++;
          return true;
        },
      );
      task.update(50, 100);
      store.deleteMessage('bob', 2);
      expect(task.active, isTrue);
      store.deleteMessage('bob', 1);
      expect(task.token.isCancelled, isTrue);
      expect(task.active, isFalse);
      final next = pending(2, type);
      store.addMessage('bob', next);
      final newer = ChatAttachmentUpload(next, () {});
      task.update(100, 100);
      if (type == MessageType.file) {
        response.completeError(task.token.cancelError!);
      } else {
        response.complete();
      }
      await sending;
      expect(changes, 2);
      expect(queued, 0);
      expect(newer.active, isTrue);
      expect(message.status, isNot(MessageStatus.failed));
      store.clearMessages('bob');
      expect(newer.token.isCancelled, isTrue);
    });
  }

  test('等待响应期间可取消，完成后取消无效', () async {
    final task = ChatAttachmentUpload(pending(3, MessageType.video), () {});
    var queued = 0;
    await task.send(
      upload: () async {
        task.update(100, 100);
        expect(task.progress, 0.99);
        expect(task.active, isTrue);
      },
      enqueue: () {
        queued++;
        return true;
      },
    );
    task.cancel();
    expect(queued, 1);
    expect(task.token.isCancelled, isFalse);
    expect(task.active, isFalse);
  });

  test('真实错误仍标记失败', () async {
    final task = ChatAttachmentUpload(pending(4, MessageType.file), () {});
    await expectLater(
      task.send(
        upload: () async => throw StateError('offline'),
        enqueue: () => fail('unexpected enqueue'),
      ),
      throwsStateError,
    );
    expect(task.message.status, MessageStatus.failed);
    expect(task.active, isFalse);
  });

  testWidgets('私聊文件气泡在等待服务器期间点击取消发送', (tester) async {
    final store = ChatStore();
    SharedPreferences.setMockInitialValues({});
    final dir = Directory.systemTemp.createTempSync('qx_upload_');
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) async => dir.path);
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      dir.deleteSync(recursive: true);
    });
    await tester.runAsync(StorageUtil.init);
    GlobalUtil().token = 'test';
    GlobalUtil().userName = 'me';
    addTearDown(GlobalUtil().resetSessionState);
    installPhotoCache();
    final message = pending(5, MessageType.file);
    store.addMessage('bob', message);
    final task = ChatAttachmentUpload(message, () {});
    task.update(100, 100);
    Widget bubble() => MaterialApp(
      home: Scaffold(
        body: MessageBubble(
          message: message,
          friendInfo: null,
          currentUserAvatar: 'init',
          onDelete: () => store.deleteMessage('bob', 5),
          onQuote: () {},
        ),
      ),
    );
    await tester.pumpWidget(bubble());
    expect(find.text('正在发送 99%'), findsOneWidget);
    await tester.tap(find.byTooltip('取消发送'));
    expect(task.token.isCancelled, isTrue);
    expect(store.messages('bob'), isEmpty);
    await tester.pumpWidget(bubble());
    expect(find.byTooltip('取消发送'), findsNothing);

    store.addMessage('bob', message);
    final retry = ChatAttachmentUpload(message, () {});
    retry.update(1, 2);
    await tester.pumpWidget(bubble());
    await tester.longPress(find.text('正在发送 50%'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(retry.token.isCancelled, isTrue);
    expect(store.messages('bob'), isEmpty);
  });

  test('TransferSpeedMeter 与 formatTransferSpeed 准确计算与格式化网速', () {
    expect(formatTransferSpeed(512), '512 B/s');
    expect(formatTransferSpeed(24.5 * 1024), '24.5 KB/s');
    expect(formatTransferSpeed(485 * 1024), '485 KB/s');
    expect(formatTransferSpeed(3.4 * 1024 * 1024), '3.4 MB/s');

    var now = 1000;
    final task = ChatAttachmentUpload(
      pending(9, MessageType.file),
      () {},
      clockMs: () => now,
    );
    expect(task.bytesPerSecond, isNull);
    now = 1500;
    task.update(1024 * 1024, 4 * 1024 * 1024); // 1 MB in 0.5s => 2.0 MB/s
    expect(task.bytesPerSecond, closeTo(2 * 1024 * 1024, 1024));
    expect(task.speedLabel, '2.0 MB/s');
  });

  testWidgets('文件气泡与视频缩略图在上传中轻量展示当前发送网速', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              ChatFileMessage(
                payload: ChatFilePayload(
                  storedName: 'big.zip',
                  originalName: '超大安装包.zip',
                  sizeBytes: 50 * 1024 * 1024,
                  ownerId: 'me',
                ),
                uploadProgress: 0.42,
                uploadSpeedBytesPerSecond: 2.5 * 1024 * 1024,
              ),
              SizedBox(height: 12),
              AppVideoPreview(
                source: '/tmp/nonexistent_test.mp4',
                isLocal: true,
                uploadProgress: 0.65,
                uploadSpeedBytesPerSecond: 640 * 1024,
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.text('正在发送 42%'), findsOneWidget);
    expect(find.byKey(const ValueKey('file_upload_speed')), findsOneWidget);
    expect(find.text('2.5 MB/s'), findsOneWidget);
    expect(find.byKey(const ValueKey('video_upload_speed')), findsOneWidget);
    expect(find.text('↑ 640 KB/s'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

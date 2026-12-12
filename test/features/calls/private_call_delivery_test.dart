import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_base/features/calls/application/call_coordinator.dart';
import 'package:flutter_base/features/calls/application/private_call_delivery.dart';
import 'package:flutter_base/features/calls/domain/call_signal.dart';
import 'package:flutter_base/features/chat/domain/chat_message_mapper.dart';
import 'package:flutter_base/model/messageModel.dart';
import 'package:flutter_base/utils/WebSocketManager.dart';
import 'package:flutter_base/utils/gloabl.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Message outgoing(VideoCallOutcome outcome, {bool privacy = false}) {
  final record = VideoCallRecord(
    callId: 'private_alice_1234',
    callerId: 'alice',
    peerId: 'bob',
    outcome: outcome,
    durationSeconds: outcome == VideoCallOutcome.completed ? 10 : 0,
  );
  return Message(
    msgId: 1234,
    timestamp: 1234,
    conversationId: 'bob_alice',
    senderId: 'alice',
    content: record.displayText(isMe: true),
    isMe: true,
    time: '19:02',
    isRead: false,
    isPrivacy: privacy,
    status: MessageStatus.sending,
    videoCallRecord: record,
  );
}

void main() {
  final writes = <Map<String, dynamic>>[];
  final statuses = <MessageStatus>[];
  var connected = true;
  var current = true;
  late PrivateCallDelivery delivery;
  const rejected = {
    'type': 'delivery_ack',
    'msgId': '1234',
    'status': 'failed',
    'reason': 'message persistence failed',
  };
  const sent = {'type': 'delivery_ack', 'msgId': 1234, 'status': 'sent'};

  setUp(() {
    connected = current = true;
    writes.clear();
    statuses.clear();
    delivery = PrivateCallDelivery(
      send: (data) {
        if (connected) writes.add(data);
        return connected;
      },
      isCurrent: (_) => current,
      onStatus: (_, status) => statuses.add(status),
    );
  });
  tearDown(() => delivery.dispose());

  for (final outcome in VideoCallOutcome.values) {
    test('delivers ${outcome.name} via legacy server fallback', () {
      final message = outgoing(outcome);
      delivery.enqueue(message);
      delivery.enqueue(message);
      expect(writes, hasLength(1));
      expect(
        writes.single['msgContent'],
        message.videoCallRecord!.displayText(isMe: false),
      );
      expect(
        MessageExtensions.fromExtendInfo(
          writes.single['extendInfo'],
        ).videoCallRecord?.callId,
        message.videoCallRecord!.callId,
      );
      delivery.acknowledge({...rejected, 'msgId': 999});
      expect(writes, hasLength(1));
      delivery.acknowledge(rejected);
      expect(statuses, isEmpty);
      expect(writes, hasLength(2));
      expect(writes.last['msgId'], writes.first['msgId']);
      expect(
        (writes.last['extendInfo'] as String).length,
        lessThanOrEqualTo(24),
      );
      final history = MessageModel.fromJSON({
        'senderName': 'alice',
        'receiverName': 'bob',
        'msgId': 1234,
        'content': writes.last['msgContent'],
        'extendInfo': writes.last['extendInfo'],
      });
      for (final owner in ['alice', 'bob']) {
        final restored = ChatMessageMapper.fromPrivateRecord(
          history,
          currentUserId: owner,
        );
        expect(restored.videoCallRecord?.outcome, outcome);
        expect(restored.videoCallRecord?.callerId, 'alice');
        expect(restored.videoCallRecord?.peerId, 'bob');
        expect(
          restored.content,
          message.videoCallRecord!.displayText(isMe: owner == 'alice'),
        );
      }
      delivery.acknowledge(sent);
      delivery.acknowledge(sent);
      expect(statuses, [MessageStatus.sent]);
    });
  }

  test('reconnect sends only previously unqueued records', () {
    connected = false;
    delivery.enqueue(outgoing(VideoCallOutcome.completed));
    expect(writes, isEmpty);
    connected = true;
    delivery.onConnected();
    delivery.onConnected();
    expect(writes, hasLength(1));
    delivery.acknowledge(sent);
    expect(statuses, [MessageStatus.sent]);
  });

  test('never resends after logout or local deletion', () {
    connected = false;
    delivery.enqueue(outgoing(VideoCallOutcome.completed));
    current = false;
    connected = true;
    delivery.onConnected();
    expect(writes, isEmpty);
    expect(delivery.isPending(1234), isFalse);
  });

  test('never retries non-friends or privacy messages as normal chat', () {
    delivery.enqueue(outgoing(VideoCallOutcome.rejected));
    delivery.acknowledge({...rejected, 'reason': 'not_friends'});
    expect(writes, hasLength(1));
    delivery.enqueue(outgoing(VideoCallOutcome.completed, privacy: true));
    delivery.acknowledge(rejected);
    expect(writes, hasLength(2));
    expect(writes.last['privacyMode'], true);
    expect(statuses, [MessageStatus.failed, MessageStatus.failed]);
  });

  test('reports a second failure without looping', () {
    delivery.enqueue(outgoing(VideoCallOutcome.cancelled));
    delivery.acknowledge(rejected);
    delivery.acknowledge(rejected);
    expect(writes, hasLength(2));
    expect(statuses, [MessageStatus.failed]);
  });

  testWidgets('missing ACK never implies successful delivery', (tester) async {
    delivery.enqueue(outgoing(VideoCallOutcome.rejected));
    await tester.pump(const Duration(seconds: 21));
    expect(writes, hasLength(1));
    expect(statuses, [MessageStatus.failed]);
  });

  test(
    'real socket carries caller cancellation, refusal, timeout and both hangups',
    () async {
      SharedPreferences.setMockInitialValues({});
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final socket = WebSocketManager();
      final coordinator = CallCoordinator.instance;
      final global = GlobalUtil();
      final peer = Completer<WebSocket>();
      final frames = <Map<String, dynamic>>[];
      server.transform(WebSocketTransformer()).listen((ws) {
        peer.complete(ws);
        ws.listen((raw) {
          final data = jsonDecode(raw as String) as Map<String, dynamic>;
          if (data['type'] != 'chat') return;
          frames.add(data);
          ws.add(jsonEncode({...sent, 'msgId': data['msgId']}));
        });
      });
      addTearDown(() async {
        coordinator.dispose();
        coordinator.activeSession.value = null;
        socket.reset();
        if (peer.isCompleted) await (await peer.future).close();
        await server.close(force: true);
        global.resetSessionState();
      });
      global.userName = 'alice';
      coordinator.initialize();
      await socket.connect('ws://127.0.0.1:${server.port}');
      final ws = await peer.future.timeout(const Duration(seconds: 3));
      for (final action in ['cancel', 'reject', 'timeout', 'local', 'remote']) {
        final connected = action == 'local' || action == 'remote';
        final signal = AppCallSignal(
          callId: 'private_alice_$action',
          kind: AppCallKind.private,
          action: AppCallAction.invite,
          channelName: 'test-channel',
          senderId: 'alice',
          senderName: 'Alice',
          receiverId: 'bob',
        );
        coordinator.activeSession.value = AppCallSession(
          signal: signal,
          phase: connected
              ? AppCallPhase.connected
              : AppCallPhase.outgoingRinging,
          isCaller: true,
          connectedAt: connected
              ? DateTime.now().millisecondsSinceEpoch - 10000
              : null,
        );
        final ack = Completer<void>();
        void onAck() => ack.complete();
        coordinator.recordRevision.addListener(onAck);
        if (action == 'cancel') {
          await coordinator.cancelOutgoing();
        } else if (action == 'local') {
          await coordinator.hangup();
        } else {
          final response = signal
              .copyWith(
                senderId: 'bob',
                receiverId: 'alice',
                action: connected ? AppCallAction.hangup : AppCallAction.reject,
                reason: action == 'timeout' ? 'timeout' : '',
              )
              .toWire();
          ws.add(jsonEncode(response));
          ws.add(jsonEncode(response));
        }
        await ack.future.timeout(const Duration(seconds: 3));
        coordinator.recordRevision.removeListener(onAck);
        expect(global.getChatRecords('bob').last.status, MessageStatus.sent);
        expect(frames.last['receiveId'], 'bob');
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(frames.map((e) => e['msgContent']), [
        '对方已取消',
        '已拒绝',
        '未接听',
        '通话时长 00:10',
        '通话时长 00:10',
      ]);
      expect(global.getChatRecords('bob'), hasLength(5));
    },
  );
}

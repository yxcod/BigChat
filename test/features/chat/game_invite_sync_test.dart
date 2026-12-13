import 'package:flutter_base/features/chat/application/chat_store.dart';
import 'package:flutter_base/features/chat/domain/chat_message_mapper.dart';
import 'package:flutter_base/features/chat/domain/chat_realtime_event.dart';
import 'package:flutter_base/features/games/game_room.dart';
import 'package:flutter_base/model/messageModel.dart';
import 'package:flutter_base/utils/gloabl.dart';
import 'package:flutter_test/flutter_test.dart';

const room = 'e35dc86c-df47-4176-8a11-a167979e2d10';
const id = 1797178201234;
final invitation = GameInvite(BuiltInGame.catalog['arena']!, room, 1, 2);
final session = GlobalUtil.generateSessionId('alice', 'bob');

Message record({bool outgoing = false, int status = 1, int messageId = id}) =>
    ChatMessageMapper.fromPrivateRecord(
      MessageModel.fromJSON({
        'senderName': outgoing ? 'alice' : 'bob',
        'receiverName': outgoing ? 'bob' : 'alice',
        'conversationId': session,
        'msgId': '$messageId',
        'timestamp': messageId,
        'messageType': 0,
        'messageStatus': status,
        'content': invitation.content,
      }),
      currentUserId: 'alice',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'late cache restore keeps an invitation received after the disk read started',
    () {
      final store = ChatStore();
      final live = record();
      store.addMessage('bob', live);
      store.restoreMessages('bob', [record(messageId: id - 1)]);
      store.mergeMessages('bob', [record()]);
      expect(store.messages('bob').map((m) => m.msgId), [id - 1, id]);
      final restored = Message.fromJSON(store.messages('bob').last.toJSON());
      expect(GameInvite.parse(restored.content)?.roomId, room);
      expect(restored.isRead, isFalse);
      expect(record(status: 3, outgoing: true).isRead, isTrue);
      expect(record(outgoing: true).isRead, isFalse);
    },
  );

  testWidgets(
    'history-only invitation waits for a visible chat and a connected socket',
    (tester) async {
      final global = GlobalUtil()..userName = 'alice';
      addTearDown(global.resetSessionState);
      final msg = record();
      global.addMessage('bob', msg);
      final packets = <Map<String, dynamic>>[];
      bool send(Map<String, dynamic> data) {
        packets.add(data);
        return true;
      }

      global.activateConversation('bob');
      global.setAppForeground(false);
      global.acknowledgeVisiblePrivateMessages('bob', send);
      global.setAppForeground(true);
      global.activateConversation('other');
      global.acknowledgeVisiblePrivateMessages('bob', send);
      expect(packets, isEmpty);
      global.activateConversation('bob');
      global.acknowledgeVisiblePrivateMessages('bob', (_) => false);
      expect(msg.isRead, isFalse);
      global.acknowledgeVisiblePrivateMessages('bob', send);
      global.acknowledgeVisiblePrivateMessages('bob', send);
      expect(packets.single, {
        'type': 'chatCallback',
        'msgId': id,
        'sender': 'alice',
        'receiveId': 'bob',
        'sessionId': session,
      });
      expect(msg.isRead, isTrue);
      global.resetSessionState();
      await tester.pump();
    },
  );

  testWidgets('partial send preserves unsent IDs and privacy mode on retry', (
    tester,
  ) async {
    final global = GlobalUtil()..userName = 'alice';
    addTearDown(global.resetSessionState);
    global.activateConversation('bob');
    global.addMessage('bob', record());
    global.addMessage(
      'bob',
      Message(
        msgId: id + 1,
        content: invitation.content,
        isMe: false,
        isRead: false,
        isPrivacy: true,
        conversationId: session,
        time: '09:40',
      ),
    );
    global.addUnreadMessage('bob', id);
    global.addUnreadMessage('bob', id + 1);
    global.acknowledgeVisiblePrivateMessages(
      'bob',
      (packet) => packet['msgId'] == id,
    );
    expect(global.getUnreadMessages('bob'), [id + 1]);
    global.acknowledgeVisiblePrivateMessages('bob', (packet) {
      expect(packet['privacyMode'], true);
      expect(packet['msgId'], id + 1);
      return true;
    });
    expect(global.getUnreadMessages('bob'), isEmpty);
    global.resetSessionState();
    await tester.pump();
  });

  testWidgets(
    'receipt outside the dialog updates only the correct conversation',
    (tester) async {
      final global = GlobalUtil()..userName = 'alice';
      addTearDown(global.resetSessionState);
      final msg = record(outgoing: true);
      global.addMessage('bob', msg);
      global.receivePrivateReceipt('eve', id, session);
      global.receivePrivateReceipt('bob', id, 'wrong');
      expect(msg.isRead, false);
      final event = ChatRealtimeEvent.parse({
        'type': 'read_ack',
        'reader': 'bob',
        'msgId': '$id',
        'sessionId': session,
      });
      global.receivePrivateReceipt(
        event.readerId,
        event.messageId,
        event.conversationId,
      );
      expect(msg.isRead, true);
      expect(msg.status, MessageStatus.read);
      global.resetSessionState();
      await tester.pump();
    },
  );

  test(
    'stale history and delivery cannot downgrade an acknowledged invitation',
    () {
      final store = ChatStore();
      store.addMessage('bob', record(outgoing: true));
      expect(store.applyPrivateReceipt('bob', id, session), true);
      store.mergeMessages('bob', [record(outgoing: true)]);
      store.updateMessageStatus(id, MessageStatus.sent);
      expect(store.messages('bob').single.isRead, true);
      expect(store.messages('bob').single.status, MessageStatus.read);
    },
  );
}

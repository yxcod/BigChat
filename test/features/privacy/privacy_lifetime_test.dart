import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_base/utils/storageUtil.dart';
import 'package:flutter_base/utils/gloabl.dart';
import 'package:flutter_base/model/messageModel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final g = GlobalUtil();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await StorageUtil.init();
  });
  setUp(() {
    g.userName = 'test';
    g.setAppForeground(true);
  });
  tearDown(g.resetSessionState);
  void add(String peer, {bool mine = false, bool privacy = true}) {
    g.addMessage(
      peer,
      Message(
        msgId: 781,
        content: 'qa',
        isMe: mine,
        time: '',
        isRead: false,
        conversationId: peer,
        senderId: mine ? 'test' : peer,
        isPrivacy: privacy,
        privacyReadDelaySeconds: 5,
        privacyUnreadDelaySeconds: 60,
      ),
    );
  }

  testWidgets(
    'locked view never acknowledges, local read deadline survives lost and duplicate echoes',
    (tester) async {
      add('peer');
      g.activateConversation('peer');
      g.setAppForeground(false);
      g.acknowledgeVisiblePrivateMessages('peer', (_) => fail('locked'));
      await tester.pump(const Duration(seconds: 6));
      expect(g.getChatRecords('peer'), hasLength(1));
      g.setAppForeground(true);
      g.acknowledgeVisiblePrivateMessages(
        'peer',
        (ack) => ack['privacyMode'] == true,
      );
      await tester.pump(const Duration(seconds: 4));
      g.schedulePrivacyReadDestroy(781, 5);
      await tester.pump(const Duration(seconds: 1));
      expect(g.getChatRecords('peer'), isEmpty);
    },
  );
  testWidgets(
    'first group reader does not destroy the sender copy before all read',
    (tester) async {
      add('group:1', mine: true);
      g.schedulePrivacyReadDestroy(781, 5);
      await tester.pump(const Duration(seconds: 6));
      expect(g.getChatRecords('group:1'), hasLength(1));
      g.destroyPrivacyMessage(781);
      expect(g.getChatRecords('group:1'), isEmpty);
    },
  );
  testWidgets('late destruction cannot erase an ordinary record', (
    tester,
  ) async {
    add('peer', privacy: false);
    g.destroyPrivacyMessage(781);
    expect(g.getChatRecords('peer'), hasLength(1));
    g.resetSessionState();
  });
}

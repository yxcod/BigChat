import 'package:flutter_base/features/chat/application/chat_store.dart';
import 'package:flutter_base/features/chat/domain/chat_message_mapper.dart';
import 'package:flutter_base/features/chat/domain/history_pager.dart';
import 'package:flutter_base/model/groupMessageModel.dart';
import 'package:flutter_base/model/messageModel.dart';
import 'package:flutter_test/flutter_test.dart';

Message sent({int id = 7}) => Message(
  msgId: id,
  content: 'hello',
  isMe: true,
  time: '',
  isRead: false,
  conversationId: 'bob_alice',
);

void main() {
  test('服务端数字状态和磁盘枚举分别解析', () {
    for (final value in [4, '4']) {
      expect(
        MessageModel.fromJSON({'messageStatus': value}).messageStatus,
        MessageStatus.sent,
      );
    }
    expect(
      MessageModel.fromJSON({'messageStatus': 2}).messageStatus,
      MessageStatus.failed,
    );
    expect(Message.fromJSON({'status': 4}).status, MessageStatus.failed);
    expect(Message.fromJSON({'status': 3, 'isRead': false}).isRead, isTrue);
  });

  test('先收到回执再恢复缓存、合并旧历史，已读状态不会丢失', () {
    final store = ChatStore();
    store.applyPrivateReceipt('bob', 7, 'bob_alice');
    store.restoreMessages('bob', [sent()]);
    expect(store.messages('bob').single.isRead, isTrue);
    store.mergeMessages('bob', [sent()], privateHistory: true);
    store.updateMessageStatus(7, MessageStatus.sent);
    expect(store.messages('bob').single.status, MessageStatus.read);
    expect(
      Message.fromJSON(store.messages('bob').single.toJSON()).isRead,
      isTrue,
    );
  });

  test('只有 isRead 标志的历史缓存也能保留已读，跨账号和清空后不继承回执', () {
    final store = ChatStore();
    store.addMessage('bob', sent()..isRead = true);
    store.mergeMessages('bob', [sent()]);
    expect(store.messages('bob').single.isRead, isTrue);
    store.applyPrivateReceipt('bob', 8, 'bob_alice');
    store.clearMessages('bob');
    store.addMessage('bob', sent(id: 8));
    expect(store.messages('bob').single.isRead, isFalse);
    store.applyPrivateReceipt('bob', 9, 'bob_alice');
    store.clearAllMessages();
    store.addMessage('bob', sent(id: 9));
    expect(store.messages('bob').single.isRead, isFalse);
  });

  test('群回执与历史按成员去重，缓存重进后仍能显示阅读详情', () {
    Message row(String reader) => ChatMessageMapper.fromGroupRecord(
      MessageDetailModel(
        msgId: 1,
        senderId: 'me',
        readers: [ReaderModel(userId: reader, readTime: 200)],
        unreaders: [ReaderModel(userId: 'c')],
        hasUnreadersField: true,
      ),
      currentUserId: 'me',
      conversationId: '9',
    );
    final store = ChatStore();
    final live = row('a');
    expect(live.recordGroupRead('b', 300), true);
    expect(live.recordGroupRead('b', 400), false);
    store.addMessage('group:9', live);
    store.mergeMessages('group:9', [row('a')]);
    final restored = Message.fromJSON(
      store.messages('group:9').single.toJSON(),
    );
    expect(restored.groupReadTimes, {'a': 200, 'b': 300});
    expect(restored.groupUnreadCount(4), 1);
    expect(restored.groupUnreadCount(2), 0);
    expect(restored.recordGroupRead('me', 500), false);
  });

  for (final group in [true, false]) {
    test('分页使用服务端双字段边界，刷新不回退，末页不重复请求 group=$group', () {
      final pager = HistoryPager(group: group);
      Map<String, dynamic> page(int id) => {
        'hasMore': true,
        'beforeId': id,
        'beforeTime': 11,
      };
      pager.accept(page(8), [8, 9], older: false);
      pager.accept(page(6), [6, 7], older: true);
      pager.accept(page(9), [9, 10], older: false);
      expect(pager.cursor(older: true), {'beforeId': 6, 'beforeTime': 11});
      expect(pager.limit(older: true), 100);
      pager.accept({'hasMore': false}, [5], older: true);
      expect(pager.hasOlder, false);
      pager.accept(page(10), [10, 11], older: false);
      expect(pager.hasOlder, false);
    });
    test('旧后端按请求窗口增长，有隐藏记录也不会卡在同一页 group=$group', () {
      final pager = HistoryPager(group: group);
      pager.accept({}, List.generate(100, (i) => i), older: false);
      expect(pager.limit(older: true), 200);
      pager.accept({}, List.generate(200, (i) => i), older: true);
      expect(pager.hasOlder, !group);
      if (!group) {
        expect(pager.limit(older: true), 300);
        pager.accept({}, List.generate(210, (i) => i), older: true);
        expect(pager.hasOlder, false);
      }
    });
  }
}

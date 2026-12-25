import 'package:flutter_base/features/points/point_message.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_base/features/points/points_api.dart';
import 'package:flutter_base/features/points/point_gift.dart';
import 'package:flutter_base/features/points/points_page.dart';
import 'package:flutter_base/model/messageModel.dart';

PointData ledger(String filter) {
  final row = {
    'kind': 'send',
    'delta': -88,
    'at': 1780000000000,
    'id': '12',
    'after': 12860,
    'mode': 'direct',
    'state': 'open',
    'gift': '8',
    'peer': '林夏',
    'note': '生日快乐',
  };
  return {
    'balance': 12860,
    'pending': 208,
    'more': false,
    'rows': [
      if (filter == 'pending')
        {...row, 'kind': 'pending', 'delta': 208}
      else ...[
        if (filter != 'in') row,
        if (filter != 'out')
          {...row, 'kind': 'grant', 'gift': '', 'delta': 1000},
        if (filter != 'in')
          {...row, 'kind': 'deduct', 'gift': '', 'delta': -10},
      ],
    ],
  };
}

void main() {
  test('历史预览与新卡片统一显示星贝，普通消息不被替换', () {
    for (final name in ['积分', '星贝']) {
      expect(pointPreview('[$name赠礼]'), '[星贝赠礼]');
      expect(pointPreview('[$name福袋] #123 3 equal'), '[星贝福袋]');
      expect(pointPreview('[$name赠礼] #9 18'), '[星贝赠礼]');
    }
    expect(pointPreview('积分兑换'), '积分兑换');
    expect(pointPreview('[积分福袋] #abc'), '[积分福袋] #abc');
  });
  testWidgets('群卡片直接显示份数，领取详情按需加载', (t) async {
    final m = Message(
      msgId: 4,
      content: '[积分福袋] #25 5 random',
      isMe: true,
      time: '',
      isRead: false,
      conversationId: '8',
      senderId: 'a',
    );
    expect(PointMessageCard.parse(m, group: false), isNull);
    await t.pumpWidget(
      MaterialApp(home: Scaffold(body: PointMessageCard.parse(m, group: true))),
    );
    expect(find.text('拼手气 · 5 份'), findsOneWidget);
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (ctx) => TextButton(
            onPressed: () => showPointGift(
              ctx,
              '25',
              message: m,
              api: (q) async => {
                'messageId': 4,
                'group': '8',
                'sender': 'a',
                'mode': 'random',
                'note': '周末愉快',
                'total': 100,
                'expires': 1780000000000,
                'mine': 0,
                'canClaim': false,
                'state': 'expired',
                'receipts': [
                  {
                    'refund': true,
                    'amount': 80,
                    'at': 1780000000000,
                    'name': '',
                  },
                  {
                    'refund': false,
                    'amount': 20,
                    'at': 1779999999999,
                    'name': '林夏',
                  },
                ],
              },
            ),
            child: const Text('明细'),
          ),
        ),
      ),
    );
    await t.tap(find.text('明细'));
    await t.pumpAndSettle();
    expect(find.text('退回余额'), findsOneWidget);
    expect(find.text('林夏'), findsOneWidget);
    expect(find.text('领取星贝'), findsNothing);
  });
  testWidgets('紧凑星贝页无操作行，隐藏金额、筛选与待领取', (t) async {
    final queries = <String>[];
    await t.pumpWidget(
      MaterialApp(
        home: PointsPage(
          api: (q) async {
            queries.add(q['filter']);
            return ledger(q['filter']);
          },
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('12,860'), findsOneWidget);
    expect(find.text('赠送星贝'), findsNothing);
    expect(find.text('星贝福袋'), findsNothing);
    expect(find.text('官网分发'), findsOneWidget);
    expect(find.text('官网扣除'), findsOneWidget);
    await t.tap(find.byTooltip('隐藏星贝'));
    await t.pump();
    expect(find.text('12,860'), findsNothing);
    expect(find.text('-88'), findsNothing);
    await t.tap(find.byTooltip('显示星贝'));
    await t.pump();
    await t.tap(find.text('获得'));
    await t.pumpAndSettle();
    expect(find.text('官网扣除'), findsNothing);
    await t.tap(find.text('待领取 208 枚'));
    await t.pumpAndSettle();
    expect(find.text('来自林夏'), findsOneWidget);
    expect(queries, ['', 'in', 'pending']);
  });
  testWidgets('窄屏深色大字体，读取失败可恢复', (t) async {
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    int attempts = 0;
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 640),
            textScaler: TextScaler.linear(1.6),
          ),
          child: PointsPage(
            api: (q) async {
              if (attempts++ == 0) throw const PointsError('读取失败');
              return ledger('');
            },
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('0'), findsNothing);
    await t.tap(find.textContaining('重试'));
    await t.pumpAndSettle();
    expect(find.text('12,860'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('等额不能有余数，连接中断后同一请求重试', (t) async {
    final keys = <String>[];
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (ctx) => TextButton(
            onPressed: () => composePoints(
              ctx,
              target: '3',
              name: '周末出游',
              group: true,
              api: (body) async {
                if (body['op'] == 'balance') return ledger('');
                keys.add(body['key']);
                if (keys.length == 1) throw Exception();
                return {
                  'message': {'msgId': 1},
                };
              },
            ),
            child: const Text('打开'),
          ),
        ),
      ),
    );
    await t.tap(find.text('打开'));
    await t.pumpAndSettle();
    await t.tap(find.text('等额'));
    await t.enterText(find.byType(TextField).at(0), '3');
    await t.enterText(find.byType(TextField).at(1), '11');
    await t.tap(find.text('发出福袋'));
    await t.pumpAndSettle();
    expect(find.textContaining('整除'), findsOneWidget);
    await t.enterText(find.byType(TextField).at(1), '12');
    await t.tap(find.text('发出福袋'));
    await t.pumpAndSettle();
    await t.tap(find.text('确认发出'));
    await t.pumpAndSettle();
    await t.tap(find.text('重试本次请求'));
    await t.pumpAndSettle();
    expect(keys.length, 2);
    expect(keys.first, keys.last);
    expect(find.text('发出福袋'), findsNothing);
  });
  testWidgets('星贝赠礼仅可在正确会话内查看，领取后展示服务端结果', (t) async {
    final m = Message(
      msgId: 9,
      content: '[积分赠礼] #7 88',
      isMe: false,
      time: '',
      isRead: false,
      conversationId: 'b_a',
      senderId: 'a',
    );
    expect(messageQuotePreview(m), '[星贝赠礼]');
    expect(PointMessageCard.parse(m, group: true), isNull);
    expect(PointMessageCard.parse(m, group: false), isNotNull);
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (ctx) => TextButton(
            onPressed: () => showPointGift(
              ctx,
              '7',
              message: m,
              api: (q) async {
                final claim = q['op'] == 'claim';
                return {
                  'messageId': 9,
                  'sender': 'a',
                  'mode': 'direct',
                  'note': '',
                  'total': 88,
                  'expires': 1780000000000,
                  'mine': claim ? 88 : 0,
                  'canClaim': !claim,
                  'state': claim ? 'done' : 'open',
                };
              },
            ),
            child: const Text('打开'),
          ),
        ),
      ),
    );
    await t.tap(find.text('打开'));
    await t.pumpAndSettle();
    await t.tap(find.text('领取星贝'));
    await t.pumpAndSettle();
    expect(find.text('已领取 88 枚星贝'), findsOneWidget);
    expect(find.text('退回'), findsNothing);
  });
}

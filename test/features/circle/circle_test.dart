import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_base/app/theme/app_theme.dart';
import 'package:flutter_base/features/star_shop/skin.dart';
import 'package:flutter_base/features/circle/circle.dart';
import 'package:flutter_base/model/messageModel.dart';
import 'package:flutter_base/utils/gloabl.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late List<Data> calls;
  late Data saved;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    GlobalUtil().userName = 'tom';
    calls = [];
    saved = {};
    bool reacted = false;
    circleOverride = (b) async {
      calls.add(b);
      final op = b['op'];
      if (op == 'react') reacted = b['on'];
      if (op == 'create') {
        saved = {
          ...b,
          'id': 9,
          'at': 1800000000000,
          'owner': 'tom',
          'title': b['title'] ?? '群友一起玩',
          'result': 2,
          'choices': [],
          'mine': [],
          'counts': [0, 0],
          'total': 0,
          'confirmed': ['tom'],
          'pending': ['sam'],
        };
      }
      return {
        'code': 100,
        'admin': true,
        'pin': [
          {'type': 1, 'body': '置顶'},
        ],
        'xp': 1380,
        'sign': {'done': op == 'sign', 'streak': 3},
        'users': [
          {'name': '我', 'account': 'tom', 'score': 12000, 'xp': 216},
        ],
        'items': [],
        if (op == 'create' || op == 'item') 'item': saved,
        if (reacted)
          'reactions': {
            b['peer'] == null ? '42' : '42p': {
              '0': {'tom': true},
            },
          },
      };
    };
  });
  tearDown(() {
    circleOverride = null;
  });
  Future<void> host(WidgetTester t, int i, {bool private = false}) async {
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: ShopSkin(
          List.filled(5, i),
        ).apply(i.isEven ? AppTheme.dark : AppTheme.light),
        builder: (c, w) => MediaQuery(
          data: MediaQuery.of(
            c,
          ).copyWith(textScaler: TextScaler.linear(i == 0 ? 1.45 : 1)),
          child: w!,
        ),
        home: Scaffold(
          body: CircleChat(
            group: private ? null : 1,
            peer: private ? 'sam' : null,
            child: Column(
              children: [
                if (!private) const CircleBar(),
                for (final id in [42, 43])
                  CircleReaction(
                    Message(
                      msgId: id,
                      content: 'hi',
                      isPrivacy: id == 43,
                      isMe: false,
                      time: '',
                      isRead: false,
                      conversationId: '1',
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String text) async {
    final f = find.text(text).last;
    if (f.evaluate().isEmpty) {
      await t.scrollUntilVisible(
        f,
        270,
        scrollable: find.byType(Scrollable).first,
      );
    }
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  for (final private in [true, false]) {
    testWidgets('回应仅包含普通消息 private=$private', (t) async {
      await host(t, 1, private: private);
      expect(calls.first['ids'], [42]);
      await t.tap(find.byTooltip('消息互动'));
      await t.pumpAndSettle();
      await tap(t, '👍');
      expect(calls.any((b) => b['op'] == 'react' && b['on'] == true), isTrue);
      expect(find.text('👍 1'), findsOneWidget);
      await tap(t, '👍 1');
      expect(calls.lastWhere((b) => b['op'] == 'react')['on'], false);
      await t.pumpWidget(const SizedBox());
    });
  }
  for (int i = 0; i < 8; i++) {
    testWidgets('套装$i 互动与游戏', (t) async {
      await host(t, i);
      await tap(t, '群互动');
      await tap(t, '签到 +10');
      expect(find.text('今日已签到'), findsOneWidget);
      final game = [
        '幸运转盘',
        '真心话大冒险',
        '掷骰子',
        '你画我猜',
        '群投票',
        '群接龙',
        '公告板',
        '幸运转盘',
      ][i];
      await tap(t, game);
      await tap(
        t,
        i == 2
            ? '掷一次骰子'
            : i == 6
            ? '发布图文公告'
            : '发起$game',
      );
      if (i == 1) await tap(t, '大冒险');
      if (i == 0 || i == 1 || i == 7) {
        await t.enterText(find.byType(TextField).first, '第一项\n第二项\n第三项');
      }
      if (i >= 3 && i <= 6) {
        await t.enterText(find.byType(TextField).first, '测试');
      }
      if (i == 3) {
        final board = find.byType(AspectRatio).last;
        await t.ensureVisible(board);
        await t.drag(board, const Offset(55, 25));
        await t.pump();
      }
      if (i == 4 || i == 6) {
        await t.enterText(find.byType(TextField).last, '周六\n周日');
      }
      await tap(t, switch (i) {
        0 || 7 => '转一下',
        1 => '抽一张',
        2 => '掷骰子',
        _ => '发布到群互动',
      });
      expect(calls.any((b) => b['op'] == 'create'), isTrue);
      if (i == 1) expect(saved['mode'], '大冒险');
      if (i == 0 || i == 1 || i == 7) {
        expect(saved['options'], ['第一项', '第二项', '第三项']);
      }
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  }
}

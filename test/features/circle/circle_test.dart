import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_base/app/theme/app_theme.dart';
import 'package:flutter_base/features/star_shop/skin.dart';
import 'package:flutter_base/features/circle/circle.dart';
import 'package:flutter_base/model/messageModel.dart';
import 'package:flutter_base/utils/gloabl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_base/utils/storageUtil.dart';
import 'package:flutter_base/features/chat/data/hidden_messages_store.dart';
import 'package:flutter_base/shared/widgets/app_selectable_text.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await StorageUtil.init();
  });

  late List<Data> calls;
  late Data saved;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await StorageUtil.init();
    CircleMemberLevelCache.instance.resetForTest();
    GlobalUtil().userName = 'tom';
    calls = [];
    saved = {};
    bool reacted = false;
    int nextTplId = 100;
    final serverTemplates = <Data>[];
    circleOverride = (b) async {
      calls.add(b);
      final op = b['op'];
      if (op == 'react') reacted = b['on'];
      if (op == 'tpl_list') {
        final kind = b['kind'];
        final modeFilter = b['mode'];
        return {
          'code': 100,
          'admin': true,
          'templates': [
            for (final tpl in serverTemplates)
              if (tpl['kind'] == kind &&
                  (modeFilter == null || tpl['mode'] == modeFilter))
                tpl,
          ],
        };
      }
      if (op == 'tpl_save') {
        final id = b['id'] as int?;
        final entry = <String, dynamic>{
          'id': id ?? ++nextTplId,
          'kind': b['kind'],
          if (b['mode'] != null) 'mode': b['mode'],
          'name': b['name'],
          'options': List<String>.from(b['options']),
          'owner': 'tom',
          'ownerName': '我',
          'mine': true,
          'canDelete': true,
          'at': 1800000000000,
        };
        serverTemplates.removeWhere((e) => e['id'] == entry['id']);
        serverTemplates.insert(0, entry);
        return {'code': 100, 'admin': true, 'template': entry};
      }
      if (op == 'tpl_del') {
        final id = b['id'];
        serverTemplates.removeWhere((e) => e['id'] == id);
        return {'code': 100, 'admin': true, 'deleted': id};
      }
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
          {
            'id': 2,
            'type': 1,
            'body': '置顶',
            'sender': 'tom',
            'at': 1800000000000,
          },
        ],
        if (op == 'search')
          'messages': [
            for (final id in [23, 24])
              {
                'id': id,
                'sender': 'tom',
                'at': 1800000000000,
                'type': 1,
                'body': '测试记录$id',
              },
          ],
        'xp': 1380,
        'sign': {'done': op == 'sign', 'streak': 3},
        'users': [
          {'name': '我', 'account': 'tom', 'score': 12000, 'xp': 216, 'talk': 8, 'streak': 3},
        ],
        'gameStats': {
          'totalGames': 2,
          'totalPlayers': 5,
          'topKind': 'draw',
          'lastGame': {
            'id': 31,
            'kind': 'draw',
            'owner': 'tom',
            'title': '你画我猜',
            'at': 1800000000000,
            'ended': true,
            'players': 4,
          },
        },
        if (op == 'games') ...{
          'stats': {
            'totalGames': 2,
            'totalPlayers': 5,
            'topKind': 'draw',
          },
          'items': [
            if (b['filter'] == null || b['filter'] == 'draw')
              {
                'id': 31,
                'kind': 'draw',
                'owner': 'tom',
                'title': '你画我猜',
                'at': 1800000000000,
                'ended': true,
                'winner': 'sam',
                'word': '星际飞船',
                'players': 4,
                'participants': ['tom', 'sam', 'amy', 'bob'],
              },
            if (b['filter'] == null || b['filter'] == 'dice')
              {
                'id': 30,
                'kind': 'dice',
                'owner': 'sam',
                'title': '掷出了 6 点',
                'result': 6,
                'at': 1799999000000,
                'ended': false,
                'players': 1,
                'participants': ['sam'],
              },
          ],
        } else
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
                    child: i == 2
                        ? AppSelectableText('测试消息$id')
                        : Text('测试消息$id'),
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
    if (find.text(text).evaluate().isEmpty) {
      await t.scrollUntilVisible(
        find.text(text),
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
      expect(calls.firstWhere((b) => b['op'] == 'sync')['ids'], [42]);
      await t.longPress(find.text('测试消息42'));
      await t.pumpAndSettle();
      await tap(t, '👍');
      expect(calls.any((b) => b['op'] == 'react' && b['on'] == true), isTrue);
      expect(find.text('👍 1'), findsOneWidget);
      await tap(t, '👍 1');
      expect(calls.lastWhere((b) => b['op'] == 'react')['on'], false);
      await t.pumpWidget(const SizedBox());
    });
  }
  testWidgets('文字长按选择工具条可打开互动菜单', (t) async {
    await host(t, 2);
    await t.longPress(find.byType(SelectableText).first);
    await t.pumpAndSettle();
    await tap(t, '互动');
    expect(find.text('加入群精华'), findsOneWidget);
    await tap(t, '置顶消息');
    expect(
      calls.any(
        (b) => b['op'] == 'mark' && b['kind'] == 'pin' && b['id'] == 42,
      ),
      isTrue,
    );
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('本机删除的消息不在搜索与上下文中显示，窄屏日期面板可用', (t) async {
    await HiddenMessagesStore().hide('tom', 'group:1', 23);
    await host(t, 0);
    await t.tap(find.byTooltip('搜索群消息'));
    await t.pumpAndSettle();
    await tap(t, '选择日期');
    expect(find.byType(CalendarDatePicker), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await tap(t, '测试记录24');
    expect(find.text('测试记录23'), findsNothing);
    expect(find.text('原消息与上下文'), findsOneWidget);
    expect(find.text('✦ 当前定位消息'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('去除游戏排行榜、消息搜索移出群互动、新增群游戏记录及键盘弹出', (t) async {
    await host(t, 0);
    await tap(t, '群互动');
    expect(find.text('群游戏排行榜'), findsNothing);
    expect(find.text('消息搜索'), findsNothing);
    expect(find.text('查找聊天内容'), findsNothing);
    await tap(t, '签到与荣誉');
    expect(find.text('消灭 BUG · 历史最高分'), findsNothing);
    expect(find.text('12000 分'), findsNothing);
    await t.scrollUntilVisible(
      find.text('成员成长等级'),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('成员成长等级'), findsOneWidget);
    expect(find.byKey(const ValueKey('rank_member_card_0')), findsOneWidget);
    expect(find.text('216 经验'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await tap(t, '群游戏记录');
    expect(find.text('累计群游戏(局)'), findsOneWidget);
    expect(find.textContaining('4 人参与'), findsOneWidget);
    expect(find.text('12000 分'), findsNothing);
    await t.tap(find.widgetWithText(ChoiceChip, '你画我猜'));
    await t.pumpAndSettle();
    expect(calls.any((b) => b['op'] == 'games' && b['filter'] == 'draw'), isTrue);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await tap(t, '群投票');
    await tap(t, '发起群投票');
    t.view.viewInsets = const FakeViewPadding(bottom: 275);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, '聚餐');
    await t.enterText(find.byType(TextField).last, 'a\na');
    await tap(t, '发布到群互动');
    expect(calls.any((b) => b['op'] == 'create'), isFalse);
    await t.pumpWidget(const SizedBox());
  });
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
      if (i == 1) {
        final dareBtn = find.byKey(const ValueKey('truth_mode_大冒险'));
        await t.ensureVisible(dareBtn);
        await t.pumpAndSettle();
        await t.tap(dareBtn);
        await t.pumpAndSettle();
        final clearBtn = find.byKey(const ValueKey('truth_clear_all'));
        await t.ensureVisible(clearBtn);
        await t.pumpAndSettle();
        await t.tap(clearBtn);
        await t.pumpAndSettle();
        final input = find.byKey(const ValueKey('truth_option_input'));
        final addBtn = find.byKey(const ValueKey('truth_add_button'));
        await t.ensureVisible(input);
        await t.pumpAndSettle();
        for (final item in const ['第一项', '第二项', '第三项']) {
          await t.enterText(input, item);
          await t.tap(addBtn);
          await t.pumpAndSettle();
        }
      }
      if (i == 0 || i == 7) {
        final clearBtn = find.byKey(const ValueKey('wheel_clear_all'));
        await t.ensureVisible(clearBtn);
        await t.pumpAndSettle();
        await t.tap(clearBtn);
        await t.pumpAndSettle();
        final input = find.byKey(const ValueKey('wheel_option_input'));
        final addBtn = find.byKey(const ValueKey('wheel_add_button'));
        await t.ensureVisible(input);
        await t.pumpAndSettle();
        for (final item in const ['第一项', '第二项', '第三项']) {
          await t.enterText(input, item);
          await t.tap(addBtn);
          await t.pumpAndSettle();
        }
      }
      if (i >= 3 && i <= 6) {
        await t.enterText(find.byType(TextField).first, '测试');
      }
      if (i == 3) {
        final board = find.byType(AspectRatio).last;
        await t.ensureVisible(board);
        await t.drag(board, const Offset(55, 25));
        await t.drag(board, const Offset(0, 68));
        await t.drag(board, const Offset(-33, 55));
        await t.pump();
      }
      if (i == 4 || i == 6) {
        await t.enterText(find.byType(TextField).last, '周六\n周日');
      }
      await tap(t, switch (i) {
        0 || 7 => '开始转动转盘',
        1 => '抽一张大冒险',
        2 => '掷骰子',
        _ => '发布到群互动',
      });
      expect(calls.any((b) => b['op'] == 'create'), isTrue);
      if (i == 3) {
        final lines = saved['lines'] as List;
        expect(lines, hasLength(3));
        expect(lines[1].last, greaterThan(lines[1][2]));
        expect(lines[2].last, greaterThan(lines[2][2]));
      }
      if ([0, 1, 2, 7].contains(i)) {
        expect(find.text('已完成'), findsWidgets);
        expect(find.text('进行中'), findsNothing);
      }
      if (i == 1) expect(saved['mode'], '大冒险');
      if (i == 0 || i == 1 || i == 7) {
        expect(saved['options'], ['第一项', '第二项', '第三项']);
      }
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  }

  testWidgets('群公告顶部极简提醒条在用户确认后自动消失', (t) async {
    CircleNoticeAckStore.instance.resetForTest();
    bool acked = false;
    circleOverride = (b) async {
      final op = b['op'];
      if (op == 'ack') acked = true;
      return {
        'code': 100,
        'admin': false,
        'pin': [],
        if (!acked)
          'notice': {
            'id': 77,
            'kind': 'notice',
            'owner': 'admin',
            'title': '周六聚餐集合时间',
            'at': 1800000000000,
            'ack': false,
          },
        if (op == 'item' || op == 'ack')
          'item': {
            'id': 77,
            'kind': 'notice',
            'owner': 'admin',
            'title': '周六聚餐集合时间',
            'body': '周六晚 18:30 集合',
            'at': 1800000000000,
            'ack': acked,
            'confirmed': acked ? ['tom'] : [],
            'pending': acked ? [] : ['tom'],
          },
      };
    };

    await t.pumpWidget(
      MaterialApp(
        theme: ShopSkin(List.filled(5, 3)).apply(AppTheme.light),
        home: const Scaffold(
          body: CircleChat(
            group: 1,
            child: Column(
              children: [
                CircleNoticeBanner(),
                Expanded(child: Center(child: Text('消息流'))),
              ],
            ),
          ),
        ),
      ),
    );
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();

    expect(find.byKey(const ValueKey('circle_notice_banner')), findsOneWidget);
    expect(find.text('周六聚餐集合时间'), findsOneWidget);

    await t.tap(find.byKey(const ValueKey('circle_notice_banner')));
    await t.pumpAndSettle();
    expect(find.text('我已阅读并确认'), findsOneWidget);

    await t.tap(find.text('我已阅读并确认'));
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();

    expect(find.byKey(const ValueKey('circle_notice_banner')), findsNothing);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('群聊消息展示成员群等级段位徽章并可点击进入签到与荣誉', (t) async {
    circleOverride = (b) async {
      final op = b['op'];
      if (op == 'rank') {
        return {
          'code': 100,
          'xp': 2600,
          'sign': {'done': true, 'streak': 5},
          'users': [
            {'account': 'tom', 'name': '叶翔', 'xp': 37},
            {'account': 'alice', 'name': '林然', 'xp': 640},
            {'account': 'king', 'name': '群主', 'xp': 2100},
          ],
        };
      }
      return {'code': 100, 'admin': false, 'pin': []};
    };

    await t.pumpWidget(
      MaterialApp(
        theme: ShopSkin(List.filled(5, 7)).apply(AppTheme.light),
        home: const Scaffold(
          body: CircleChat(
            group: 1,
            child: Column(
              children: [
                CircleMemberLevelBadge(account: 'tom'),
                CircleMemberLevelBadge(account: 'alice'),
                CircleMemberLevelBadge(account: 'king'),
              ],
            ),
          ),
        ),
      ),
    );
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();

    expect(find.text('Lv.1 初见'), findsOneWidget);
    expect(find.text('Lv.7 星耀'), findsOneWidget);
    expect(find.text('Lv.22 传说'), findsOneWidget);

    await t.tap(find.byKey(const ValueKey('circle_level_badge_alice')));
    await t.pumpAndSettle();
    expect(find.text('签到与荣誉'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('群等级标识进入聊天首帧立即显示（预热缓存 + 本地持久化 + 0ms并行拉取无卡顿跳出）', (t) async {
    int rankCalls = 0;
    circleOverride = (b) async {
      if (b['op'] == 'rank') {
        rankCalls++;
        return {
          'code': 100,
          'xp': 2600,
          'sign': {'done': true, 'streak': 5},
          'users': [
            {'account': 'tom', 'name': '叶翔', 'xp': 37},
            {'account': 'alice', 'name': '林然', 'xp': 640},
            {'account': 'king', 'name': '群主', 'xp': 2100},
          ],
        };
      }
      return {'code': 100, 'admin': false, 'pin': []};
    };

    // 1. 模拟从会话列表预热群等级缓存
    CircleMemberLevelCache.instance.prefetchGroups(const [88]);
    await t.pump();
    expect(rankCalls, 1);

    // 2. 刚进入群聊：仅 pumpWidget（第 0 帧，不等待任何网络或 380ms 防抖）即直接显示等级标识
    await t.pumpWidget(
      MaterialApp(
        theme: ShopSkin(List.filled(5, 3)).apply(AppTheme.light),
        home: const Scaffold(
          body: CircleChat(
            group: 88,
            child: Column(
              children: [
                CircleMemberLevelBadge(account: 'tom'),
                CircleMemberLevelBadge(account: 'alice'),
                CircleMemberLevelBadge(account: 'king'),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.text('Lv.1 初见'), findsOneWidget);
    expect(find.text('Lv.7 星耀'), findsOneWidget);
    expect(find.text('Lv.22 传说'), findsOneWidget);

    // 3. 模拟 App 冷重启（清空内存缓存，保留本地 StorageUtil 持久化）后再次进入，首帧同样立即显示
    await t.pumpWidget(const SizedBox());
    CircleMemberLevelCache.instance.resetForTest();
    // 即使此时服务端返回极慢/未返回，首帧也已从本地持久化同步渲染出标识
    circleOverride = (b) async => Future<Data>.delayed(
      const Duration(seconds: 5),
      () => {'code': 100, 'admin': false, 'pin': [], 'users': []},
    );
    await t.pumpWidget(
      MaterialApp(
        theme: ShopSkin(List.filled(5, 3)).apply(AppTheme.light),
        home: const Scaffold(
          body: CircleChat(
            group: 88,
            child: Column(
              children: [
                CircleMemberLevelBadge(account: 'tom'),
                CircleMemberLevelBadge(account: 'alice'),
                CircleMemberLevelBadge(account: 'king'),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.text('Lv.1 初见'), findsOneWidget);
    expect(find.text('Lv.7 星耀'), findsOneWidget);
    expect(find.text('Lv.22 传说'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('幸运转盘方案A：场景模板、单行添加、防重校验、删除与胶囊编辑', (t) async {
    await host(t, 1);
    await tap(t, '群互动');
    await tap(t, '幸运转盘');
    await tap(t, '发起幸运转盘');

    // 默认模板 6 项
    expect(find.text('6 / 12 项'), findsOneWidget);
    expect(find.text('火锅'), findsOneWidget);

    // 切换场景模板「周末去哪玩」
    await tap(t, '周末去哪玩');
    expect(find.text('看电影'), findsOneWidget);
    expect(find.text('火锅'), findsNothing);

    // 删除第一项胶囊
    final removeFirst = find.byKey(const ValueKey('wheel_chip_remove_0'));
    await t.scrollUntilVisible(
      removeFirst,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.tap(removeFirst);
    await t.pumpAndSettle();
    expect(find.text('5 / 12 项'), findsOneWidget);
    expect(find.text('看电影'), findsNothing);

    // 清空全部后提交被拦截
    await tap(t, '清空全部');
    expect(find.text('0 / 12 项'), findsOneWidget);
    await tap(t, '开始转动转盘');
    expect(calls.any((b) => b['op'] == 'create'), isFalse);

    // 单行输入添加 + 防重
    final input = find.byKey(const ValueKey('wheel_option_input'));
    final addBtn = find.byKey(const ValueKey('wheel_add_button'));
    await t.scrollUntilVisible(
      input,
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.enterText(input, '海底捞');
    await t.tap(addBtn);
    await t.pumpAndSettle();
    await t.enterText(input, '海底捞');
    await t.tap(addBtn);
    await t.pumpAndSettle();
    expect(find.text('1 / 12 项'), findsOneWidget);

    await t.enterText(input, '烧烤');
    await t.tap(addBtn);
    await t.pumpAndSettle();
    expect(find.text('2 / 12 项'), findsOneWidget);

    // 点击胶囊编辑文字
    await tap(t, '烧烤');
    await t.enterText(
      find.byKey(const ValueKey('wheel_edit_dialog_input')),
      '日式烤肉',
    );
    t.view.viewInsets = const FakeViewPadding(bottom: 260);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await tap(t, '保存');
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    expect(find.text('日式烤肉'), findsOneWidget);
    expect(find.text('烧烤'), findsNothing);

    // 开始转动提交
    await tap(t, '开始转动转盘');
    expect(calls.any((b) => b['op'] == 'create' && b['kind'] == 'wheel'), isTrue);
    expect(saved['options'], ['海底捞', '日式烤肉']);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('真心话大冒险方案A：模式独立题池、主题题包、单行添题、删除与题卡编辑', (t) async {
    await host(t, 0);
    await tap(t, '群互动');
    await tap(t, '真心话大冒险');
    await tap(t, '发起真心话大冒险');

    // 默认真心话 4 张
    expect(find.text('4 / 12 张'), findsOneWidget);
    expect(find.text('最近一次笑到停不下来是因为什么？'), findsOneWidget);

    // 切换主题题包「走心八卦」
    await tap(t, '走心八卦');
    expect(find.text('手机里最舍不得删的一张照片是什么？'), findsOneWidget);
    expect(find.text('最近一次笑到停不下来是因为什么？'), findsNothing);

    // 删除第 1 张牌
    final removeFirst = find.byKey(const ValueKey('truth_card_remove_0'));
    await t.ensureVisible(removeFirst);
    await t.pumpAndSettle();
    await t.tap(removeFirst);
    await t.pumpAndSettle();
    expect(find.text('3 / 12 张'), findsOneWidget);

    // 切换大冒险（独立保留 4 张），再切回真心话仍为 3 张
    final dareTab = find.byKey(const ValueKey('truth_mode_大冒险'));
    await t.ensureVisible(dareTab);
    await t.pumpAndSettle();
    await t.tap(dareTab);
    await t.pumpAndSettle();
    expect(find.text('4 / 12 张'), findsOneWidget);
    expect(find.text('真心话 · 3张'), findsOneWidget);
    expect(find.text('大冒险 · 4张'), findsOneWidget);

    // 清空大冒险并拦截提交
    final clearBtn = find.byKey(const ValueKey('truth_clear_all'));
    await t.ensureVisible(clearBtn);
    await t.pumpAndSettle();
    await t.tap(clearBtn);
    await t.pumpAndSettle();
    expect(find.text('0 / 12 张'), findsOneWidget);
    await tap(t, '抽一张大冒险');
    expect(calls.any((b) => b['op'] == 'create'), isFalse);

    // 单行添题 + 防重 + 点击编辑题卡
    final input = find.byKey(const ValueKey('truth_option_input'));
    final addBtn = find.byKey(const ValueKey('truth_add_button'));
    await t.ensureVisible(input);
    await t.pumpAndSettle();
    await t.enterText(input, '清唱五秒钟');
    await t.tap(addBtn);
    await t.pumpAndSettle();
    await t.enterText(input, '清唱五秒钟');
    await t.tap(addBtn);
    await t.pumpAndSettle();
    expect(find.text('1 / 12 张'), findsOneWidget);

    await t.enterText(input, '发个语音表情');
    await t.tap(addBtn);
    await t.pumpAndSettle();
    expect(find.text('2 / 12 张'), findsOneWidget);

    await tap(t, '发个语音表情');
    await t.enterText(
      find.byKey(const ValueKey('truth_edit_dialog_input')),
      '用播音腔夸群主一句',
    );
    t.view.viewInsets = const FakeViewPadding(bottom: 260);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await tap(t, '保存');
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    expect(find.text('用播音腔夸群主一句'), findsOneWidget);
    expect(find.text('发个语音表情'), findsNothing);

    await tap(t, '抽一张大冒险');
    expect(calls.any((b) => b['op'] == 'create' && b['kind'] == 'truth'), isTrue);
    expect(saved['mode'], '大冒险');
    expect(saved['options'], ['清唱五秒钟', '用播音腔夸群主一句']);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('幸运转盘与真心话大冒险服务器模板：保存、下次复用与删除', (t) async {
    await host(t, 1);
    await tap(t, '群互动');
    await tap(t, '幸运转盘');
    await tap(t, '发起幸运转盘');

    // 清空并输入自定义选项，保存为服务器模板
    final clearBtn = find.byKey(const ValueKey('wheel_clear_all'));
    await t.ensureVisible(clearBtn);
    await t.pumpAndSettle();
    await t.tap(clearBtn);
    await t.pumpAndSettle();

    final input = find.byKey(const ValueKey('wheel_option_input'));
    final addBtn = find.byKey(const ValueKey('wheel_add_button'));
    await t.ensureVisible(input);
    await t.pumpAndSettle();
    for (final item in const ['酸菜鱼', '湘菜馆', '兰州拉面']) {
      await t.enterText(input, item);
      await t.tap(addBtn);
      await t.pumpAndSettle();
    }

    final saveBtn = find.byKey(const ValueKey('save_server_tpl'));
    await t.ensureVisible(saveBtn);
    await t.pumpAndSettle();
    await t.tap(saveBtn);
    await t.pumpAndSettle();

    await t.enterText(find.byKey(const ValueKey('tpl_name_input')), '公司午饭');
    await t.tap(find.byKey(const ValueKey('tpl_save_confirm_btn')));
    await t.pumpAndSettle();

    expect(
      calls.any(
        (b) =>
            b['op'] == 'tpl_save' &&
            b['kind'] == 'wheel' &&
            b['name'] == '公司午饭',
      ),
      isTrue,
    );
    expect(find.text('公司午饭'), findsOneWidget);

    // 退出编辑页并重新进入，验证从服务器自动拉取并一键复用
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await tap(t, '发起幸运转盘');

    expect(find.text('公司午饭'), findsOneWidget);
    await tap(t, '公司午饭');
    expect(find.text('酸菜鱼'), findsOneWidget);
    expect(find.text('湘菜馆'), findsOneWidget);
    expect(find.text('兰州拉面'), findsOneWidget);

    // 打开管理模板并删除
    await tap(t, '管理模板');
    final delBtn = find.byKey(const ValueKey('delete_server_tpl_101'));
    await t.tap(delBtn);
    await t.pumpAndSettle();
    expect(calls.any((b) => b['op'] == 'tpl_del' && b['id'] == 101), isTrue);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('公司午饭'), findsNothing);

    // 切换到真心话大冒险，验证按模式保存与复用
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await tap(t, '真心话大冒险');
    await tap(t, '发起真心话大冒险');

    final truthClear = find.byKey(const ValueKey('truth_clear_all'));
    await t.ensureVisible(truthClear);
    await t.pumpAndSettle();
    await t.tap(truthClear);
    await t.pumpAndSettle();

    final truthInput = find.byKey(const ValueKey('truth_option_input'));
    final truthAdd = find.byKey(const ValueKey('truth_add_button'));
    await t.ensureVisible(truthInput);
    await t.pumpAndSettle();
    for (final q in const ['最近看的一部好电影？', '最想去的旅行城市？']) {
      await t.enterText(truthInput, q);
      await t.tap(truthAdd);
      await t.pumpAndSettle();
    }

    final saveTruthBtn = find.byKey(const ValueKey('save_server_tpl'));
    await t.ensureVisible(saveTruthBtn);
    await t.pumpAndSettle();
    await t.tap(saveTruthBtn);
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('tpl_name_input')), '老友聚会题');
    await t.tap(find.byKey(const ValueKey('tpl_save_confirm_btn')));
    await t.pumpAndSettle();

    expect(
      calls.any(
        (b) =>
            b['op'] == 'tpl_save' &&
            b['kind'] == 'truth' &&
            b['mode'] == '真心话' &&
            b['name'] == '老友聚会题',
      ),
      isTrue,
    );
    expect(find.text('老友聚会题'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
}

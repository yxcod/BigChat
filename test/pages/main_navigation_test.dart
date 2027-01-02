import 'package:flutter/material.dart';
import 'package:flutter_base/app/theme/app_theme.dart';
import 'package:flutter_base/pages/mainPages/chatMainWidget.dart';
import 'package:flutter_base/pages/mainPages/chatPage.dart';
import 'package:flutter_base/pages/mainPages/friendsPage.dart';
import 'package:flutter_base/pages/mainPages/main_glass_navigation.dart';
import 'package:flutter_base/utils/gloabl.dart';
import 'package:flutter_test/flutter_test.dart';

Finder tab(int i) => find.byKey(ValueKey('main_tab_$i'));

void main() {
  Future<void> open(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 780);
    addTearDown(tester.view.reset);
    addTearDown(() => GlobalUtil().isOnChatTab = true);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const BigchatMainPage(autoRefresh: false),
      ),
    );
    await tester.pump();
  }

  int selected(WidgetTester tester) => tester
      .widget<MainGlassNavigation>(find.byType(MainGlassNavigation))
      .currentIndex;

  testWidgets('点击第三栏可打开星广场并返回聊天', (tester) async {
    await open(tester);
    await tester.tap(tab(2));
    await tester.pumpAndSettle();
    expect(selected(tester), 2);
    expect(find.text('推荐'), findsOneWidget);
    await tester.tap(tab(0));
    await tester.pumpAndSettle();
    expect(selected(tester), 0);
  });

  testWidgets('应用重新进入前台时保留当前导航模块', (tester) async {
    await open(tester);
    expect(selected(tester), 0);
    await tester.tap(tab(1));
    await tester.pump();
    expect(selected(tester), 1);
    expect(find.text('我的群聊'), findsOneWidget);
    expect(GlobalUtil().isOnChatTab, isFalse);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(selected(tester), 1);
  });

  testWidgets('跨栏、连点和拖动均以最后一次选择为准，保留聊天搜索内容', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField), '搜索词');
    await tester.pump();
    await tester.tap(tab(3));
    await tester.pump();
    expect(selected(tester), 3);
    expect(find.byKey(const ValueKey('profile_summary_card')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 175));
    await tester.tap(tab(1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(tab(0));
    await tester.pumpAndSettle();
    expect(selected(tester), 0);
    expect(GlobalUtil().isOnChatTab, isTrue);
    expect(find.text('搜索词'), findsOneWidget);
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
      isFalse,
    );

    await tester.dragFrom(tester.getCenter(tab(0)), const Offset(310, 0));
    await tester.pumpAndSettle();
    expect(selected(tester), 3);
    final drag = await tester.startGesture(tester.getCenter(tab(3)));
    await drag.moveBy(const Offset(-40, 0));
    await drag.moveBy(const Offset(-150, 0));
    await tester.pump();
    await drag.cancel();
    await tester.pumpAndSettle();
    expect(selected(tester), 3);
  });

  testWidgets('底部安全区、键盘和我的页面最后一行', (tester) async {
    tester.view.padding = const FakeViewPadding(bottom: 34);
    tester.view.viewPadding = const FakeViewPadding(bottom: 34);
    await open(tester);
    expect(tester.getBottomLeft(tab(0)).dy, 780 - 34);
    await tester.enterText(find.byType(TextField), '保留');
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.pumpAndSettle();
    expect(tab(0), findsNothing);
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pumpAndSettle();
    expect(find.text('保留'), findsOneWidget);
    await tester.tap(tab(3));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(
      tester.getBottomLeft(find.text('设置')).dy,
      lessThan(tester.getTopLeft(tab(0)).dy),
    );
  });

  testWidgets('长列表能滚到导航栏上方，字母索引末项可以点击', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 640);
    tester.view.padding = const FakeViewPadding(bottom: 24);
    tester.view.viewPadding = const FakeViewPadding(bottom: 24);
    addTearDown(tester.view.reset);
    Future<void> checkList(Widget page, Finder last) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            extendBody: true,
            body: page,
            bottomNavigationBar: MainGlassNavigation(
              currentIndex: page is Friendspage ? 1 : 0,
              onSelected: (_) {},
              unreadCount: 0,
              hasNewMoments: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -1450));
      await tester.pumpAndSettle();
      expect(last.hitTestable(), findsOneWidget);
      expect(
        tester.getBottomLeft(last).dy,
        lessThan(tester.getTopLeft(tab(0)).dy),
      );
      expect(
        find.byKey(const ValueKey('main_chat_unread_badge')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('main_moment_unread_dot')),
        findsNothing,
      );
    }

    await checkList(
      Chatpage(
        autoRefresh: false,
        chatList: List.generate(
          16,
          (i) => Chat(
            name: '会话$i',
            avatar: '',
            lastMessage: '消息',
            time: '09:30',
            userName: 'user$i',
            updateTime: 20 - i,
            unreadCount: 0,
          ),
        ),
      ),
      find.byKey(const ValueKey('chat_false_user15')),
    );
    await checkList(
      Friendspage(
        autoRefresh: false,
        friendListDate: List.generate(
          16,
          (i) => Friend(
            userName: 'user$i',
            name: i == 15 ? 'Zoe' : 'Ada$i',
            remark: '',
            nickName: '',
            avatar: '',
            previousAvatar: '',
            signature: '',
            time: '',
            isOnline: false,
          ),
        ),
      ),
      find.text('Zoe'),
    );
    expect(find.text('Z').hitTestable(), findsOneWidget);
    expect(
      tester.getBottomLeft(find.text('Z')).dy,
      lessThan(tester.getTopLeft(tab(0)).dy),
    );
  });

  testWidgets('窄屏深色大字下显示未读数和动态红点，减少动态效果时直接切换', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 600);
    addTearDown(tester.view.reset);
    int index = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: MediaQuery(
          data: const MediaQueryData(
            textScaler: TextScaler.linear(2.5),
            disableAnimations: true,
          ),
          child: StatefulBuilder(
            builder: (context, update) => Scaffold(
              bottomNavigationBar: MainGlassNavigation(
                currentIndex: index,
                unreadCount: 123,
                hasNewMoments: true,
                onSelected: (i) => update(() => index = i),
              ),
            ),
          ),
        ),
      ),
    );
    final count = find.byKey(const ValueKey('main_chat_unread_badge'));
    final dot = find.byKey(const ValueKey('main_moment_unread_dot'));
    expect(find.text('99+'), findsOneWidget);
    expect(find.bySemanticsLabel('聊天，123 条未读消息'), findsOneWidget);
    expect(find.bySemanticsLabel('我的，有新动态'), findsOneWidget);
    final before = [tester.getRect(count), tester.getRect(dot)];
    expect(before[0].right, lessThan(tester.getTopRight(tab(0)).dx));
    expect(before[1].size, const Size.square(10));
    await tester.tap(tab(3));
    await tester.pump();
    expect(index, 3);
    expect([tester.getRect(count), tester.getRect(dot)], before);
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
  });
}

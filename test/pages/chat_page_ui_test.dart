import 'package:flutter/material.dart';
import 'package:flutter_base/app/theme/app_colors.dart';
import 'package:flutter_base/app/theme/app_theme.dart';
import 'package:flutter_base/features/star_shop/skin.dart';
import 'package:flutter_base/features/groups/application/group_notification_settings_service.dart';
import 'package:flutter_base/pages/mainPages/chatPage.dart';
import 'package:flutter_base/utils/gloabl.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('聊天首页展示未读定位、在线状态和红色徽标', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Chatpage(
          autoRefresh: false,
          chatList: [
            Chat(
              name: '张威',
              avatar: '',
              lastMessage: '今晚一起吃饭吗？',
              time: '10:42',
              unreadCount: 2,
              userName: 'zhangwei',
              isOnline: true,
              updateTime: 200,
            ),
            Chat(
              name: '测试群 (12)',
              avatar: '',
              lastMessage: '文件已经上传好了',
              time: '09:36',
              unreadCount: 3,
              userName: '12',
              isGroup: true,
              lastSenderName: '叶翔',
              updateTime: 100,
            ),
          ],
        ),
      ),
    );
    await tester.pump();

    expect(find.text('聊天'), findsOneWidget);
    expect(find.text('搜索聊天记录'), findsOneWidget);
    expect(find.byKey(const Key('chat_create_group_button')), findsNothing);
    expect(find.byTooltip('创建群聊'), findsNothing);
    expect(find.byKey(const Key('chat_unread_summary')), findsOneWidget);
    expect(find.text('已收到 5 条新消息'), findsOneWidget);
    expect(find.text('一键已读'), findsOneWidget);
    expect(find.text('今晚一起吃饭吗？'), findsOneWidget);
    expect(find.text('叶翔：文件已经上传好了'), findsOneWidget);
    expect(find.byKey(const Key('chat_online_zhangwei')), findsOneWidget);

    final unreadBadge = tester.widget<Container>(
      find.byKey(const Key('chat_unread_badge_zhangwei')),
    );
    final decoration = unreadBadge.decoration! as BoxDecoration;
    expect(decoration.color, AppColors.danger);
    expect(tester.takeException(), isNull);
  });

  testWidgets('免打扰群只显示灰点且不计入红色未读数', (tester) async {
    SharedPreferences.setMockInitialValues({});
    GlobalUtil().userName = 'muted-chat-ui-owner';
    final settings = GroupNotificationSettingsService.instance;
    await settings.load(ownerId: 'muted-chat-ui-owner');
    await settings.setMuted(12001, true);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Chatpage(
          autoRefresh: false,
          chatList: [
            Chat(
              name: '免打扰群',
              avatar: '',
              lastMessage: '有一条新消息',
              time: '11:30',
              unreadCount: 4,
              userName: '12001',
              isGroup: true,
              updateTime: 300,
            ),
          ],
        ),
      ),
    );
    await tester.pump();

    expect(
      find.byKey(const Key('chat_muted_unread_dot_12001')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('chat_unread_badge_12001')), findsNothing);
    expect(find.byKey(const Key('chat_unread_summary')), findsNothing);
    expect(find.byIcon(Icons.notifications_off_outlined), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('@我的群会话使用独立颜色摘要', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Chatpage(
          autoRefresh: false,
          chatList: [
            Chat(
              name: '测试群',
              avatar: '',
              lastMessage: '@叶翔 提醒信息',
              time: '10:40',
              unreadCount: 1,
              userName: '12002',
              isGroup: true,
              lastSenderName: '王瑞',
              mentionedMe: true,
              updateTime: 400,
            ),
          ],
        ),
      ),
    );
    await tester.pump();

    expect(find.textContaining('[有人@我]'), findsOneWidget);
    expect(find.textContaining('王瑞：@叶翔 提醒信息'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('发布群公告在会话列表展示主题化群公告提醒徽章且全8套主题无异常', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    GlobalUtil().userName = 'notice-badge-tester';
    for (int suite = 0; suite <= 7; suite++) {
      await tester.pumpWidget(
        MaterialApp(
          theme: ShopSkin(
            List.filled(5, suite),
          ).apply(suite.isEven ? AppTheme.dark : AppTheme.light),
          home: Chatpage(
            autoRefresh: false,
            chatList: [
              Chat(
                name: '测试群',
                avatar: '',
                lastMessage: '【群互动 #88】公告板 · 周末聚餐通知',
                time: '22:26',
                unreadCount: 1,
                userName: '88001',
                isGroup: true,
                lastSenderName: '叶翔',
                updateTime: 500,
              ),
            ],
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('chat_group_notice_badge')), findsOneWidget);
      expect(find.text('群公告'), findsOneWidget);
      expect(find.textContaining('叶翔：周末聚餐通知'), findsOneWidget);
      expect(find.textContaining('【群互动 #88】'), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('会话列表左滑可置顶与取消置顶会话', (tester) async {
    SharedPreferences.setMockInitialValues({});
    GlobalUtil().userName = 'pin-tester';
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Chatpage(
          autoRefresh: false,
          chatList: [
            Chat(
              name: '最新好友',
              avatar: '',
              lastMessage: '最新消息',
              time: '12:00',
              unreadCount: 0,
              userName: 'friend_new',
              updateTime: 500,
            ),
            Chat(
              name: '较早群聊',
              avatar: '',
              lastMessage: '早些消息',
              time: '09:00',
              unreadCount: 0,
              userName: '9001',
              isGroup: true,
              updateTime: 100,
            ),
          ],
        ),
      ),
    );
    await tester.pump();

    expect(
      tester.getTopLeft(find.text('最新好友')).dy,
      lessThan(tester.getTopLeft(find.text('较早群聊')).dy),
    );

    // Swipe left on the older group chat and tap 置顶
    await tester.drag(find.text('较早群聊'), const Offset(-180, 0));
    await tester.pumpAndSettle();
    expect(find.text('置顶'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('swipe_pin_action')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('chat_pinned_icon_9001')), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('较早群聊')).dy,
      lessThan(tester.getTopLeft(find.text('最新好友')).dy),
    );

    // Swipe left again and tap 取消置顶
    await tester.drag(find.text('较早群聊'), const Offset(-180, 0));
    await tester.pumpAndSettle();
    expect(find.text('取消置顶'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('swipe_pin_action')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('chat_pinned_icon_9001')), findsNothing);
    expect(
      tester.getTopLeft(find.text('最新好友')).dy,
      lessThan(tester.getTopLeft(find.text('较早群聊')).dy),
    );
    expect(tester.takeException(), isNull);
  });
}

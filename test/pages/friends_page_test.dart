import 'package:flutter/material.dart';
import 'package:flutter_base/app/theme/app_theme.dart';
import 'package:flutter_base/features/star_shop/space_theme_fx.dart';
import 'package:flutter_base/pages/mainPages/friendsPage.dart';
import 'package:flutter_base/pages/groupPages/groupChatListPage.dart';
import 'package:flutter_base/model/friendInfoModel.dart';
import 'package:flutter_base/model/userInfoModel.dart';
import 'package:flutter_base/utils/gloabl.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final friends = [
    Friend(
      userName: 'linxia',
      remark: '',
      name: '林夏',
      nickName: '林夏',
      avatar: '👤',
      previousAvatar: '',
      signature: '今天也要保持好心情',
      time: '',
      isOnline: true,
    ),
    Friend(
      userName: 'yexiang',
      remark: '',
      name: '叶翔',
      nickName: '叶翔',
      avatar: '👤',
      previousAvatar: '',
      signature: '保持热爱，奔赴山海',
      time: '',
      isOnline: false,
    ),
  ];

  Future<void> pumpFriendsPage(
    WidgetTester tester, {
    ThemeData? theme,
    Size size = const Size(390, 844),
    double textScale = 1.0,
    List<Friend>? list,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? AppTheme.light,
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(textScale),
          ),
          child: Friendspage(friendListDate: list ?? friends, autoRefresh: false),
        ),
        routes: {
          '/groupChatListPage': (_) =>
              const GroupChatListPage(autoRefresh: false),
        },
      ),
    );
    await tester.pump();
  }

  testWidgets('好友页采用方案C玉璃极简布局：2+1 Bento、轻浮好友行与字母索引', (tester) async {
    await pumpFriendsPage(tester);

    expect(find.text('好友'), findsOneWidget);
    expect(find.text('新的朋友'), findsOneWidget);
    expect(find.text('全部已读'), findsNothing);
    expect(find.text('添加好友'), findsOneWidget);
    expect(find.text('我的群聊'), findsOneWidget);
    expect(find.text('通讯录'), findsOneWidget);
    expect(find.text('在线优先'), findsOneWidget);
    expect(find.byKey(const ValueKey('friends_shortcut_card')), findsOneWidget);
    expect(find.byKey(const ValueKey('friends_list_surface')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('friends_alphabet_index')),
      findsOneWidget,
    );
    expect(find.text('林夏'), findsOneWidget);
    expect(find.text('叶翔'), findsOneWidget);
    expect(find.byTooltip('发消息'), findsNWidgets(2));
    expect(find.text('动态'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('没有服务器结果时优先展示内存中恢复的好友快照', (tester) async {
    GlobalUtil().userInfoModel = UserInfoModel(
      userName: 'owner',
      nickName: '我',
      avatar: '',
      signature: '',
      friendListData: [
        FriendInfoModel(
          userName: 'cached_friend',
          nickName: '缓存好友',
          remarks: '',
          avatar: '',
          signature: '',
          isOnline: false,
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Friendspage(friendListDate: [], autoRefresh: false),
      ),
    );
    await tester.pump();

    expect(find.text('缓存好友'), findsOneWidget);
  });

  testWidgets('好友页保留我的群聊入口，创建群聊仍在我的群聊页面', (tester) async {
    await pumpFriendsPage(tester);
    expect(find.byTooltip('更多操作'), findsNothing);
    expect(find.byIcon(Icons.add_rounded), findsNothing);
    expect(find.text('添加好友'), findsOneWidget);
    await tester.tap(find.text('我的群聊'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('创建群聊'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('搜索时隐藏Bento快捷入口并只显示匹配好友', (tester) async {
    await pumpFriendsPage(tester);

    await tester.enterText(find.byType(TextField), '叶');
    await tester.pump();

    expect(find.byKey(const ValueKey('friends_shortcut_card')), findsNothing);
    expect(find.byKey(const ValueKey('friends_alphabet_index')), findsNothing);
    expect(find.text('搜索结果'), findsOneWidget);
    expect(find.text('林夏'), findsNothing);
    expect(find.text('叶翔'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('窄屏深色大字模式下无布局溢出', (tester) async {
    await pumpFriendsPage(
      tester,
      theme: AppTheme.dark,
      size: const Size(320, 640),
      textScale: 1.6,
    );

    expect(find.text('好友'), findsOneWidget);
    expect(find.text('新的朋友'), findsOneWidget);
    expect(find.byKey(const ValueKey('friends_list_surface')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('好友列表展示方案A好友套装动态特效：流光头像框、渐变昵称、套装铭牌与微粒子', (tester) async {
    PeerOutfitCache.clear();
    PeerOutfitCache.remember('linxia', const [7, 7, 7, 7, 7]);
    PeerOutfitCache.remember('yexiang', const [4, 4, 4, 4, 4]);
    addTearDown(PeerOutfitCache.clear);

    final listWithPlain = [
      ...friends,
      Friend(
        userName: 'plain_user',
        remark: '',
        name: '普通好友',
        nickName: '普通好友',
        avatar: '👤',
        previousAvatar: '',
        signature: '默认样式对比',
        time: '',
        isOnline: false,
      ),
    ];

    await pumpFriendsPage(
      tester,
      theme: AppTheme.light,
      size: const Size(320, 640),
      textScale: 1.45,
      list: listWithPlain,
    );

    expect(find.byKey(const ValueKey('friend_suite_card_linxia')), findsOneWidget);
    expect(find.byKey(const ValueKey('friend_suite_card_yexiang')), findsOneWidget);
    expect(find.byKey(const ValueKey('friend_suite_card_plain_user')), findsNothing);
    expect(find.byKey(const ValueKey('friend_suite_badge_7')), findsOneWidget);
    expect(find.byKey(const ValueKey('friend_suite_badge_4')), findsOneWidget);
    expect(find.byKey(const ValueKey('friend_suite_fx_7')), findsOneWidget);
    expect(find.byKey(const ValueKey('friend_suite_fx_4')), findsOneWidget);
    expect(find.byType(FriendSuiteAvatarFrame), findsNWidgets(2));
    expect(find.byType(FriendSuiteNameText), findsNWidgets(2));
    expect(find.text('初夏绮梦'), findsOneWidget);
    expect(find.text('苍穹跃迁'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 深色窄屏同样无溢出
    await pumpFriendsPage(
      tester,
      theme: AppTheme.dark,
      size: const Size(320, 640),
      textScale: 1.6,
      list: listWithPlain,
    );
    expect(find.byKey(const ValueKey('friend_suite_fx_7')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('不同套装、在线无套装与离线无套装好友的头像中轴、昵称和签名左边缘严格 0px 对齐', (tester) async {
    PeerOutfitCache.clear();
    PeerOutfitCache.remember('suite7_on', const [7, 7, 7, 7, 7]);
    PeerOutfitCache.remember('suite5_off', const [5, 5, 5, 5, 5]);
    addTearDown(PeerOutfitCache.clear);

    final mixed = [
      Friend(
        userName: 'plain_on',
        remark: '',
        name: '在线无套装',
        nickName: '在线无套装',
        avatar: '👤',
        previousAvatar: '',
        signature: '在线无套装签名',
        time: '',
        isOnline: true,
      ),
      Friend(
        userName: 'suite7_on',
        remark: '',
        name: '在线七套',
        nickName: '在线七套',
        avatar: '👤',
        previousAvatar: '',
        signature: '在线七套签名',
        time: '',
        isOnline: true,
      ),
      Friend(
        userName: 'plain_off',
        remark: '',
        name: '离线无套装',
        nickName: '离线无套装',
        avatar: '👤',
        previousAvatar: '',
        signature: '离线无套装签名',
        time: '',
        isOnline: false,
      ),
      Friend(
        userName: 'suite5_off',
        remark: '',
        name: '离线五套',
        nickName: '离线五套',
        avatar: '👤',
        previousAvatar: '',
        signature: '离线五套签名',
        time: '',
        isOnline: false,
      ),
    ];

    await pumpFriendsPage(
      tester,
      theme: AppTheme.light,
      size: const Size(412, 860),
      list: mixed,
    );

    final users = ['plain_on', 'suite7_on', 'plain_off', 'suite5_off'];
    final names = ['在线无套装', '在线七套', '离线无套装', '离线五套'];
    final sigs = ['在线无套装签名', '在线七套签名', '离线无套装签名', '离线五套签名'];

    final baseAvatarCenterX = tester
        .getCenter(find.byKey(ValueKey('friend_avatar_slot_${users.first}')))
        .dx;
    final baseTextColX = tester
        .getTopLeft(find.byKey(ValueKey('friend_text_col_${users.first}')))
        .dx;
    final baseNameX = tester.getTopLeft(find.text(names.first)).dx;
    final baseSigX = tester.getTopLeft(find.text(sigs.first)).dx;

    for (var i = 1; i < users.length; i++) {
      expect(
        tester
            .getCenter(find.byKey(ValueKey('friend_avatar_slot_${users[i]}')))
            .dx,
        closeTo(baseAvatarCenterX, 0.01),
      );
      expect(
        tester
            .getTopLeft(find.byKey(ValueKey('friend_text_col_${users[i]}')))
            .dx,
        closeTo(baseTextColX, 0.01),
      );
      expect(
        tester.getTopLeft(find.text(names[i])).dx,
        closeTo(baseNameX, 0.01),
      );
      expect(
        tester.getTopLeft(find.text(sigs[i])).dx,
        closeTo(baseSigX, 0.01),
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('在线好友不显示头像右下角绿色小点，仅保留右侧在线文字标签', (tester) async {
    PeerOutfitCache.clear();
    PeerOutfitCache.remember('suite7_on', const [7, 7, 7, 7, 7]);
    addTearDown(PeerOutfitCache.clear);

    final list = [
      Friend(
        userName: 'plain_on',
        remark: '',
        name: '在线普通好友',
        nickName: '在线普通好友',
        avatar: '👤',
        previousAvatar: '',
        signature: '在线测试',
        time: '',
        isOnline: true,
      ),
      Friend(
        userName: 'suite7_on',
        remark: '',
        name: '在线套装好友',
        nickName: '在线套装好友',
        avatar: '👤',
        previousAvatar: '',
        signature: '套装在线测试',
        time: '',
        isOnline: true,
      ),
    ];

    await pumpFriendsPage(tester, list: list);

    expect(find.text('在线'), findsNWidgets(2));
    for (final user in const ['plain_on', 'suite7_on']) {
      final slot = find.byKey(ValueKey('friend_avatar_slot_$user'));
      expect(slot, findsOneWidget);
      final dots = find.descendant(
        of: slot,
        matching: find.byWidgetPredicate((widget) {
          if (widget is! Container) return false;
          final decoration = widget.decoration;
          if (decoration is! BoxDecoration) return false;
          return decoration.shape == BoxShape.circle &&
              decoration.color == const Color(0xFF10B981);
        }),
      );
      expect(dots, findsNothing);
    }
    expect(tester.takeException(), isNull);
  });
}

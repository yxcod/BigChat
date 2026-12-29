import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_base/api/getInfoAPI.dart';
import 'package:flutter_base/app/theme/app_theme.dart';
import 'package:flutter_base/model/friendInfoModel.dart';
import 'package:flutter_base/model/userInfoModel.dart';
import 'package:flutter_base/pages/friendManage/searchFriendPage.dart';
import 'package:flutter_base/utils/gloabl.dart';
import 'package:flutter_test/flutter_test.dart';

UserInfoModel _user(String id) => UserInfoModel(
  userName: id,
  nickName: '小青',
  avatar: 'init',
  signature: '海边散步',
  region: '山东省 青岛市',
  friendListData: const [],
);

void main() {
  testWidgets(
    'small dark screen keeps search aligned and the profile scrollable above the keyboard',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      tester.view.viewInsets = const FakeViewPadding(bottom: 240);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: SearchFriendPage(userLoader: (query) async => _user(query)),
        ),
      );
      await tester.pumpAndSettle();
      final bar = find.byKey(const Key('friend_search_bar'));
      final submit = find.byKey(const Key('friend_search_submit'));
      final center = tester.getCenter(bar).dy;
      for (final item in [
        submit,
        find.byType(TextField),
        find.byIcon(Icons.search_rounded),
      ]) {
        expect(tester.getCenter(item).dy, closeTo(center, 1));
      }
      expect(find.text('全信账号或手机号'), findsOneWidget);
      expect(find.text('可通过账号或手机号查找用户'), findsNothing);
      await tester.enterText(find.byType(TextField), '13800138000');
      await tester.pump();
      expect(tester.getCenter(submit).dy, center);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      final nameX = tester.getTopLeft(find.text('小青')).dx;
      for (final label in ['账号：13800138000', '山东省 青岛市', '海边散步']) {
        expect(tester.getTopLeft(find.text(label)).dx, nameX);
      }
      final add = find.byKey(const Key('search_friend_add_button'));
      await tester.ensureVisible(add);
      await tester.pumpAndSettle();
      expect(add.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'clearing and retyping rejects a late response even for the same query',
    (tester) async {
      final slow = Completer<UserInfoModel>();
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: SearchFriendPage(
            userLoader: (query) =>
                ++calls == 1 ? slow.future : Future.value(_user('new')),
          ),
        ),
      );
      Future<void> search() async {
        await tester.enterText(find.byType(TextField), 'friend');
        await tester.pump();
        await tester.tap(find.text('搜索'));
        await tester.pump();
      }

      await search();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.byTooltip('清除'));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await search();
      slow.complete(_user('old'));
      await tester.pumpAndSettle();
      expect(find.text('账号：new'), findsOneWidget);
      expect(find.text('账号：old'), findsNothing);
      await tester.tap(find.byTooltip('清除'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('search_friend_result_card')), findsNothing);
      expect(
        tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
        isTrue,
      );
    },
  );

  testWidgets(
    'missing account and request failure have distinct inline feedback',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: SearchFriendPage(
            userLoader: (name) async {
              if (name == 'missing') throw const UserNotFoundException();
              throw Exception('offline');
            },
          ),
        ),
      );
      for (final entry in {
        'missing': '未找到该用户，请核对账号或手机号',
        'offline': '搜索失败，请稍后重试',
      }.entries) {
        await tester.enterText(find.byType(TextField), entry.key);
        await tester.pump();
        await tester.tap(find.text('搜索'));
        await tester.pumpAndSettle();
        expect(find.text(entry.value), findsOneWidget);
        expect(find.byType(SnackBar), findsNothing);
      }
    },
  );

  testWidgets('search result uses a compact public profile card', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SearchFriendPage(
          userLoader: (userName) async => UserInfoModel(
            userName: userName,
            nickName: '测试用户',
            avatar: '',
            signature: '签名',
            friendListData: const [],
          ),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), '13800138000');
    await tester.tap(find.text('搜索'));
    await tester.pump();

    final card = find.byKey(const Key('search_friend_result_card'));
    expect(card, findsOneWidget);
    expect(tester.getSize(card).height, lessThan(220));
    expect(tester.getSize(card).height, greaterThanOrEqualTo(140));
    expect(find.text('仅会展示对方公开的基本资料'), findsOneWidget);
  });

  testWidgets('existing friend is marked as added and cannot be added again', (
    tester,
  ) async {
    GlobalUtil().userInfoModel = UserInfoModel(
      userName: 'me',
      nickName: '我',
      avatar: '',
      signature: '',
      friendListData: [
        FriendInfoModel(
          userName: '18699998888',
          nickName: '已添加用户',
          remarks: '',
          avatar: '',
          signature: '',
          isOnline: false,
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: SearchFriendPage(
          userLoader: (userName) async => UserInfoModel(
            userName: userName,
            nickName: '已添加用户',
            avatar: '',
            signature: '',
            friendListData: const [],
          ),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), '18699998888');
    await tester.tap(find.text('搜索'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('search_friend_added_status')), findsOneWidget);
    expect(find.text('已添加'), findsOneWidget);
    expect(find.byKey(const Key('search_friend_add_button')), findsNothing);
  });

  testWidgets('tapping account card opens the profile instead of adding', (
    tester,
  ) async {
    GlobalUtil().userInfoModel = UserInfoModel(
      userName: 'me',
      nickName: '我',
      avatar: '',
      signature: '',
      friendListData: const [],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: SearchFriendPage(
          userLoader: (userName) async => UserInfoModel(
            userName: userName,
            nickName: '陌生用户',
            avatar: '',
            signature: '',
            friendListData: const [],
          ),
          profileBuilder: (userData) =>
              const Scaffold(body: Center(child: Text('陌生人资料页'))),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), '13900139000');
    await tester.tap(find.text('搜索'));
    await tester.pump();
    await tester.tap(find.byKey(const Key('search_friend_result_card')));
    await tester.pumpAndSettle();

    expect(find.text('陌生人资料页'), findsOneWidget);
  });

  testWidgets('defers keyboard focus until route transition completes', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) =>
                      SearchFriendPage(userLoader: (query) async => _user(query)),
                ),
              ),
              child: const Text('打开添加好友'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开添加好友'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final fieldMidTransition = tester.widget<TextField>(find.byType(TextField));
    expect(fieldMidTransition.focusNode!.hasFocus, isFalse);

    await tester.pumpAndSettle();
    final fieldAfterTransition = tester.widget<TextField>(
      find.byType(TextField),
    );
    expect(fieldAfterTransition.focusNode!.hasFocus, isTrue);
  });
}

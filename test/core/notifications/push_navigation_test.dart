import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_base/core/notifications/push_notification_service.dart';
import 'package:flutter_base/features/groups/data/group_data_cache.dart';
import 'package:flutter_base/model/groupInfoModel.dart';
import 'package:flutter_base/model/userInfoModel.dart';
import 'package:flutter_base/model/friendInfoModel.dart';
import 'package:flutter_base/utils/GlobalNavigatorKey.dart';
import 'package:flutter_base/utils/gloabl.dart';
import 'package:flutter_base/utils/storageUtil.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await StorageUtil.init();
    GlobalUtil().userName = '17';
    GlobalUtil().userInfoModel = UserInfoModel(
      userName: '17',
      nickName: 'me',
      avatar: '',
      signature: '',
      friendListData: [
        FriendInfoModel(
          userName: '42',
          nickName: 'friend',
          avatar: '',
          signature: '',
          remarks: '',
          isOnline: true,
        ),
      ],
    );
    await GroupDataCache().saveGroups('17', [
      GroupInfoModel(groupId: 9, groupName: '研发', creatorId: '17'),
    ]);
  });
  const click = MethodChannel('com.yxcod.bigchat/push_click');
  const sdk = MethodChannel('com.yxcod.bigchat/sdk');
  for (final kind in ['private', 'group', 'logout']) {
    testWidgets('通知在隐私锁期间不导航，解锁时核对会话 $kind', (tester) async {
      final service = PushNotificationService.androidForTest();
      final bus = tester.binding.defaultBinaryMessenger;
      bus.setMockMethodCallHandler(
        click,
        (call) async => kind == 'group'
            ? {'eventType': 'groupMessage', 'groupId': '9'}
            : {
                'eventType': 'privateMessage',
                'senderId': '42',
                'recipientId': '17',
              },
      );
      bus.setMockMethodCallHandler(sdk, (call) async => '');
      addTearDown(() {
        service.endSession();
        click.setMethodCallHandler(null);
        GlobalUtil().setAppForeground(true);
      });
      GlobalUtil().setAppForeground(false);
      final opened = <RouteSettings>[];
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: GlobalNavigatorKey.navigatorKey,
          home: const Text('home'),
          onGenerateRoute: (settings) {
            opened.add(settings);
            return MaterialPageRoute<void>(
              builder: (_) => const Text('conversation'),
            );
          },
        ),
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await service.initialize();
      await tester.pumpAndSettle();
      expect(opened, isEmpty);
      if (kind == 'logout') service.endSession();
      GlobalUtil().setAppForeground(true);
      service.flushPendingNavigation();
      service.flushPendingNavigation();
      await tester.pumpAndSettle();
      if (kind == 'logout') {
        expect(opened, isEmpty);
        return;
      }
      expect(
        opened.single.name,
        kind == 'group' ? '/groupChatDialog' : '/chatDialog',
      );
      expect(
        opened.single.arguments,
        kind == 'group' ? {'groupId': 9, 'groupName': '研发'} : '42',
      );
      expect(find.text('conversation'), findsOneWidget);
    });
  }
}

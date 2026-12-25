import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_base/core/navigation/app_route_observer.dart';
import 'package:flutter_base/pages/chatDialog.dart';
import 'package:flutter_base/pages/groupPages/groupChatDialog.dart';
import 'package:flutter_base/shared/widgets/top_aligned_reversed_list.dart';
import 'package:flutter_base/utils/WebSocketManager.dart';
import 'package:flutter_base/utils/gloabl.dart';
import 'package:flutter_base/utils/storageUtil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../support/photo_cache.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  final global = GlobalUtil();
  late Directory cache;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    cache = Directory.systemTemp.createTempSync('chat_view_');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (_) async => cache.path,
    );
    await StorageUtil.init();
    global.userName = 'alice';
    global.token = 'test';
  });
  tearDown(() {
    WebSocketManager().disconnect();
    global.resetSessionState();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    cache.deleteSync(recursive: true);
  });

  Future<void> enter(WidgetTester tester, bool group) async {
    installPhotoCache();
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: nav,
        navigatorObservers: [appRouteObserver],
        home: const Scaffold(),
      ),
    );
    nav.currentState!.push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(arguments: 'bob'),
        builder: (_) => group
            ? GroupChatDialogPage(groupId: 9, groupName: '测试')
            : ChatDialogPage(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> leave(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    WebSocketManager().disconnect();
    await tester.pump(const Duration(seconds: 7));
  }

  final input = find.byType(TextField);
  final media = find.byKey(const ValueKey('chat_media_button'));
  final more = find.byKey(const ValueKey('chat_more_button'));
  final blank = find.byType(TopAlignedReversedList);
  Future<void> openKeyboard(WidgetTester tester, {double inset = 350}) async {
    await tester.tap(input);
    await tester.pump();
    expect(tester.testTextInput.isVisible, isTrue);
    tester.view.viewInsets = FakeViewPadding(bottom: inset);
    await tester.pump();
  }

  void checkClosed(WidgetTester tester) {
    expect(tester.widget<TextField>(input).focusNode!.hasFocus, isFalse);
    expect(tester.testTextInput.isVisible, isFalse);
  }

  for (final group in [false, true]) {
    final name = group ? '群聊' : '私聊';
    testWidgets(
      '$name 图片菜单避让未收完的键盘，取消后不回弹、保留草稿且可重新输入',
      (tester) async {
        await enter(tester, group);
        await openKeyboard(tester);
        tester.testTextInput.updateEditingValue(
          const TextEditingValue(
            text: '拼音ni',
            selection: TextSelection.collapsed(offset: 4),
            composing: TextRange(start: 2, end: 4),
          ),
        );
        await tester.pump();
        // Touching Send must not count as leaving the editor. Cancel the
        // gesture before release to avoid sending anything from the test.
        await tester.pump(const Duration(milliseconds: 200));
        final send = await tester.startGesture(
          tester.getCenter(find.byKey(const ValueKey('chat_send_button'))),
        );
        await tester.pump();
        expect(tester.testTextInput.isVisible, isTrue);
        await send.cancel();
        await tester.pump();
        await tester.tap(media);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 450));
        checkClosed(tester);
        expect(find.text('选择图片'), findsOneWidget);
        expect(tester.getBottomLeft(find.text('选择视频')).dy, lessThan(932 - 350));
        tester.view.resetViewInsets();
        await tester.pump();
        expect(tester.getTopLeft(find.text('选择图片')).dy, greaterThan(932 - 350));
        await tester.tapAt(const Offset(100, 200));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 450));
        checkClosed(tester);
        expect(tester.widget<TextField>(input).controller!.text, '拼音ni');
        await openKeyboard(tester);
        await tester.tapAt(tester.getCenter(blank));
        await tester.pump();
        checkClosed(tester);
        await leave(tester);
      },
      variant: TargetPlatformVariant(<TargetPlatform>{
        TargetPlatform.iOS,
        TargetPlatform.android,
      }),
    );
    testWidgets(
      '$name 点击空白、滑动、更多、拍摄和重新编辑',
      (tester) async {
        await enter(tester, group);
        await openKeyboard(tester);
        await tester.tapAt(tester.getCenter(blank));
        await tester.pump();
        checkClosed(tester);
        tester.view.resetViewInsets();
        await tester.pump();
        await openKeyboard(tester);
        await tester.dragFrom(tester.getCenter(blank), const Offset(0, 90));
        await tester.pump();
        checkClosed(tester);
        tester.view.resetViewInsets();
        await tester.pump();
        await openKeyboard(tester, inset: 0);
        await tester.tap(more);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        checkClosed(tester);
        await tester.tap(find.text('拍摄'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 450));
        checkClosed(tester);
        expect(find.text('拍摄照片'), findsOneWidget);
        await tester.tapAt(const Offset(100, 200));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 450));
        await openKeyboard(tester);
        await leave(tester);
      },
      variant: TargetPlatformVariant(<TargetPlatform>{
        TargetPlatform.iOS,
        TargetPlatform.android,
      }),
    );
    testWidgets(
      '$name 小屏键盘收起中点更多不溢出，连续切换编辑框和菜单不会重复弹出',
      (tester) async {
        await enter(tester, group);
        tester.view.physicalSize = const Size(375, 667);
        await tester.pump();
        await openKeyboard(tester, inset: 330);
        await tester.tap(more);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('照片/视频'), findsNothing);
        checkClosed(tester);
        expect(tester.takeException(), isNull);
        tester.view.resetViewInsets();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('照片/视频'), findsOneWidget);
        await tester.tap(input);
        await tester.pump();
        tester.view.viewInsets = const FakeViewPadding(bottom: 330);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        tester.view.resetViewInsets();
        await tester.pump();
        expect(find.text('照片/视频'), findsNothing);
        expect(tester.testTextInput.isVisible, isTrue);
        for (var i = 0; i < 3; i++) {
          await tester.tap(media);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          checkClosed(tester);
          expect(find.text('选择图片'), findsOneWidget);
          await tester.binding.handlePopRoute();
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));
          checkClosed(tester);
          await openKeyboard(tester, inset: 0);
        }
        await leave(tester);
      },
      variant: TargetPlatformVariant(<TargetPlatform>{
        TargetPlatform.iOS,
        TargetPlatform.android,
      }),
    );
  }
}

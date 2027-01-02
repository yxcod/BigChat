import 'dart:async';
import 'dart:convert';
import 'package:geolocator/geolocator.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_base/app/theme/app_theme.dart';
import 'package:flutter_base/features/star_shop/skin.dart';
import 'package:flutter_base/features/flash/flash.dart';
import 'package:flutter_base/model/userInfoModel.dart';
import 'package:flutter_base/shared/widgets/user_avatar.dart';
import 'package:flutter_base/utils/gloabl.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_base/utils/storageUtil.dart';

const id = 10000005;
FlashData makeRoom(String state) => {
  'state': state,
  'id': id,
  'name': '周末骑行',
  'owner': 'tom',
  'members': {
    'tom': {'name': '阿森'},
    'jan': {'name': '小雨'},
  },
  'expires': DateTime.now().millisecondsSinceEpoch + 86000000,
  'created': 1,
};
Future<void> allowIO(WidgetTester t) async {
  for (int i = 0; i < 45; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 3)),
    );
    await t.pump(const Duration(milliseconds: 10));
  }
}

void main() {
  test('面对面跳过过期及低精度定位，超时不创建错误大厅', () async {
    Position fix(double accuracy, int age) => Position(
      latitude: 31,
      longitude: 121,
      accuracy: accuracy,
      timestamp: DateTime.now().subtract(Duration(seconds: age)),
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );
    final fresh = fix(20, 0);
    expect(
      await selectLobbyFix(
        Stream.fromIterable([fix(10, 60), fix(150, 0), fresh]),
      ),
      same(fresh),
    );
    expect(
      await selectLobbyFix(Stream.fromIterable([fix(51, 0), fix(0, 0)])),
      isNull,
    );
  });
  test('超时或离开页面后停止定位', () async {
    for (final cancel in [null, Future<void>.value()]) {
      final fixes = StreamController<Position>();
      expect(
        await selectLobbyFix(
          fixes.stream,
          cancel: cancel,
          limit: const Duration(milliseconds: 10),
        ),
        isNull,
      );
      expect(fixes.hasListener, isFalse);
      await fixes.close();
    }
  });
  testWidgets('普通群创建成功后跨两层路由返回刷新标志', (t) async {
    bool? result;
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (c) => TextButton(
              onPressed: () async {
                result = await Navigator.push<bool>(
                  c,
                  MaterialPageRoute<bool>(
                    builder: (_) => FlashCreatePage(
                      normal: (ctx) => Scaffold(
                        body: TextButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('完成'),
                        ),
                      ),
                    ),
                  ),
                );
              },
              child: const Text('创建'),
            ),
          ),
        ),
      ),
    );
    for (final label in ['创建', '普通群聊', '完成']) {
      await t.tap(find.text(label));
      await t.pumpAndSettle();
    }
    expect(result, isTrue);
  });
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await StorageUtil.init();
    GlobalUtil().userName = 'tom';
    const recordChannel = MethodChannel('com.llfbandit.record/messages');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(recordChannel, (_) async => null);
  });
  late Directory temp;
  late List<FlashData> calls;
  late FlashStore store;
  late String state;
  int seq = 0;
  Future<FlashData> request(FlashData data) async {
    calls.add(data);
    final op = data['op'];
    final now = DateTime.now().millisecondsSinceEpoch;
    final key = (++seq).toString().padLeft(64, '0');
    return {
      'code': 100,
      'now': now,
      if (op == 'list') 'rooms': [makeRoom(state)],
      if (op == 'create') 'room': makeRoom(state),
      if (op == 'send')
        'packet': {
          'type': 'flashPacket',
          'raw': jsonEncode({
            ...data,
            'sender': 'tom',
            'room': id,
            'key': key,
            'at': now,
          }),
          'mac': 'test',
        },
    };
  }

  FlashStore fresh() => FlashStore()
    ..testPath = temp
    ..request = request
    ..testAccount = 'tom';
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    flash.resetForTest();
    temp = Directory.systemTemp.createTempSync('flash-test');
    calls = [];
    state = 'live';
    store = fresh();
  });
  tearDown(() {
    if (temp.existsSync()) temp.deleteSync(recursive: true);
  });
  test('本地加密、重启保留、退出登录隔离、右划删除后迟到数据不可复活', () async {
    await store.action('create');
    expect(calls.first['temporary'], true);
    await store.send(id, {'kind': 'text', 'body': 'private-body-146'});
    expect(calls.where((v) => v['op'] == 'import'), isEmpty);
    for (final f in temp.listSync(recursive: true).whereType<File>()) {
      expect(
        utf8.decode(f.readAsBytesSync(), allowMalformed: true),
        isNot(contains('private-body-146')),
      );
    }
    await expectLater(store.erase(id), throwsA(isA<String>()));
    store = fresh();
    await store.bind();
    await store.local(id);
    expect(store.records[id]!.single['body'], 'private-body-146');
    final packet = store.records[id]!.single['proof'];
    store.testAccount = 'other';
    await store.bind();
    expect(store.rooms, isEmpty);
    store.testAccount = 'tom';
    await store.bind();
    state = 'closed';
    await store.sync();
    expect(store.tiles.single['state'], 'closed');
    await expectLater(
      store.send(id, {'kind': 'text', 'body': 'x'}),
      throwsA(isA<String>()),
    );
    await store.erase(id);
    state = 'live';
    store = fresh();
    await store.sync();
    await store.receive({...packet, 'type': 'flashPacket'});
    expect(store.rooms, isEmpty);
    expect(
      temp.listSync(recursive: true).whereType<File>().single.path,
      endsWith('.gone'),
    );
  });
  test('仅正式群补交，失败重试，重启不重复提交', () async {
    await store.sync();
    await store.send(id, {'kind': 'text', 'body': 'hello'});
    expect(calls.last['op'], 'send');
    state = 'formal';
    store.request = (b) async =>
        b['op'] == 'import' ? {'code': 503} : request(b);
    await store.sync();
    while (store.syncing.isNotEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
    expect(store.failed, contains(id));
    store.request = request;
    await store.migrate(id);
    expect(store.failed, isEmpty);
    store = fresh();
    await store.bind();
    await store.migrate(id);
    expect(calls.where((v) => v['op'] == 'import').length, 1);
  });
  test('分片附件在手机重组且完整性校验通过', () async {
    await store.sync();
    final bytes = Uint8List.fromList(List.generate(50000, (i) => i % 251));
    store.request = (b) async {
      final r = await request(b);
      if (b['op'] == 'send') {
        final p = r['packet'];
        p['raw'] = jsonEncode({...jsonDecode(p['raw']), 'key': 'a' * 64});
      }
      return r;
    };
    await store.send(id, {'kind': 'image', 'body': 'test.jpg'}, bytes: bytes);
    await store.local(id);
    expect(await store.media(id, store.records[id]!.single), bytes);
    expect(calls.where((v) => v['op'] == 'import'), isEmpty);
  });
  testWidgets('已解散群保留会话，点击永久删除后不再出现', (t) async {
    await t.runAsync(() async {
      flash.testPath = temp;
      flash.request = request;
      await flash.sync();
      await flash.send(id, {'kind': 'text', 'body': '明早八点集合'});
      state = 'closed';
      await flash.sync();
    });
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: ListenableBuilder(
            listenable: flash,
            builder: (c, _) => ListView(
              children: [for (final room in flash.tiles) FlashTile(room)],
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('已解散'), findsOneWidget);
    await t.tap(find.text('周末骑行'));
    await t.pumpAndSettle();
    await allowIO(t);
    await t.pump();
    expect(find.text('明早八点集合'), findsOneWidget);
    expect(find.text('仅可浏览本机历史聊天记录'), findsOneWidget);
    expect(find.byTooltip('发送'), findsNothing);
    await t.pageBack();
    await t.pumpAndSettle();
    await t.drag(find.byType(Dismissible), const Offset(780, 0));
    await t.pumpAndSettle();
    await t.tap(find.text('永久删除'));
    await t.pumpAndSettle();
    await allowIO(t);
    await t.pumpAndSettle();
    expect(find.text('周末骑行'), findsNothing);
    expect(flash.tiles, isEmpty);
    flash.request = null;
    flash.testPath = null;
  });
  for (int i = 0; i < 8; i++) {
    testWidgets('套装$i 建群、四位码、归档删除确认', (t) async {
      t.view.physicalSize = const Size(320, 640);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final theme = ShopSkin(
        List.filled(5, i),
      ).apply(i.isEven ? AppTheme.dark : AppTheme.light);
      Widget host(Widget child) => MaterialApp(
        theme: theme,
        builder: (c, w) => MediaQuery(
          data: MediaQuery.of(
            c,
          ).copyWith(textScaler: TextScaler.linear(i == 0 ? 1.45 : 1)),
          child: w!,
        ),
        home: child,
      );
      await t.pumpWidget(
        host(FlashCreatePage(normal: (_) => const SizedBox.shrink())),
      );
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('面对面建群'));
      await t.tap(find.text('面对面建群'));
      await t.pumpAndSettle();
      for (final key in ['8', '6', '2', '5']) {
        final k = find.widgetWithText(TextButton, key);
        await t.ensureVisible(k);
        await t.tap(k);
        await t.pumpAndSettle();
      }
      expect(
        t
            .widget<FilledButton>(find.widgetWithText(FilledButton, '进入等待大厅'))
            .onPressed,
        isNotNull,
      );
      await t.pageBack();
      await t.pumpAndSettle();
      final r = makeRoom('closed');
      await t.pumpWidget(
        host(Scaffold(body: ListView(children: [FlashTile(r)]))),
      );
      await t.pumpAndSettle();
      await t.drag(find.byType(Dismissible), const Offset(310, 0));
      await t.pumpAndSettle();
      expect(find.textContaining('删除后无法恢复'), findsOneWidget);
      await t.tap(find.text('取消'));
      await t.pumpAndSettle();
      expect(find.text('周末骑行'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('创建闪聊群方案A：规则弹窗、群名输入、搜索过滤、悬浮好友卡片勾选与提交', (t) async {
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);

    final prevUserInfo = GlobalUtil().userInfoModel;
    GlobalUtil().userInfoModel = UserInfoModel.formJSON({
      'friendListData': [
        {
          'userName': '18856617422',
          'nickName': '张威',
          'remark': '',
          'avatar': '',
          'signature': '',
          'onlineStatus': true,
        },
        {
          'userName': '13120501137',
          'nickName': '测试用户2',
          'remark': '老铁',
          'avatar': '',
          'signature': '',
          'onlineStatus': true,
        },
      ],
    });
    addTearDown(() {
      GlobalUtil().userInfoModel = prevUserInfo;
      flash.request = null;
      flash.testPath = null;
    });
    flash.testPath = temp;
    flash.request = request;

    await t.pumpWidget(
      MaterialApp(
        theme: ShopSkin(List.filled(5, 3)).apply(AppTheme.light),
        builder: (c, w) => MediaQuery(
          data: MediaQuery.of(
            c,
          ).copyWith(textScaler: const TextScaler.linear(1.3)),
          child: w!,
        ),
        home: const FlashCreatePage(),
      ),
    );
    await t.pumpAndSettle();

    await t.tap(find.text('创建闪聊群'));
    await t.pumpAndSettle();

    // 规则说明弹窗可打开并关闭
    expect(find.text('24 小时闪聊'), findsOneWidget);
    expect(find.text('仅在线转发'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('flash_rule_btn')));
    await t.pumpAndSettle();
    expect(find.text('24 小时闪聊说明'), findsOneWidget);
    await t.tap(find.text('我知道了'));
    await t.pumpAndSettle();

    // 输入群名，查看内嵌字数计数
    await t.enterText(
      find.byKey(const ValueKey('flash_group_name_input')),
      '周末开黑',
    );
    await t.pumpAndSettle();
    expect(find.text('4/18'), findsOneWidget);

    // 勾选好友卡片并检查已选头像胶囊条
    final card1 = find.byKey(const ValueKey('flash_friend_card_18856617422'));
    await t.ensureVisible(card1);
    await t.pumpAndSettle();
    await t.tap(card1);
    await t.pumpAndSettle();
    expect(find.text('已选 1 人'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('flash_selected_chip_18856617422')),
      findsOneWidget,
    );

    // 搜索过滤仅剩备注匹配的好友
    await t.enterText(find.byKey(const ValueKey('flash_friend_search')), '老铁');
    await t.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('flash_friend_card_13120501137')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('flash_friend_card_18856617422')),
      findsNothing,
    );

    // 点击勾选第二个好友，按钮文案显示（2）
    final card2 = find.byKey(const ValueKey('flash_friend_card_13120501137'));
    await t.ensureVisible(card2);
    await t.pumpAndSettle();
    await t.tap(card2);
    await t.pumpAndSettle();
    expect(find.text('创建闪聊群（2）'), findsOneWidget);

    // 点已选胶囊移除一人，变为（1）
    final chip1 = find.byKey(const ValueKey('flash_selected_chip_18856617422'));
    await t.ensureVisible(chip1);
    await t.pumpAndSettle();
    await t.tap(chip1);
    await t.pumpAndSettle();
    expect(find.text('创建闪聊群（1）'), findsOneWidget);

    // 点击提交创建闪聊群
    await t.tap(find.byKey(const ValueKey('flash_create_submit')));
    await allowIO(t);
    await t.pump();
    await t.pump(const Duration(milliseconds: 350));
    expect(
      calls.any(
        (b) =>
            b['op'] == 'create' &&
            b['name'] == '周末开黑' &&
            (b['users'] as List).contains('13120501137'),
      ),
      isTrue,
    );
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await allowIO(t);
  });

  testWidgets('闪聊聊天室方案A：头像直显、图片内联直出、无顶部加载横条、精简+面板与独立设置页', (t) async {
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);

    // Minimal valid 1x1 transparent PNG
    final png1x1 = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+X2dIAAAAASUVORK5CYII=',
    );

    await t.runAsync(() async {
      flash.testAccount = 'tom';
      flash.testPath = temp;
      flash.request = (b) async {
        final r = await request(b);
        if (b['op'] == 'send') {
          final p = r['packet'] as FlashData;
          final raw = jsonDecode(p['raw'] as String) as FlashData;
          // Use stable key per nonce so multi-part media shares one packet key
          raw['key'] = raw['nonce'].toString().padRight(64, 'a').substring(0, 64);
          p['raw'] = jsonEncode(raw);
        }
        return r;
      };
      await flash.sync();
      await flash.send(id, {'kind': 'text', 'body': '群聊同款气泡测试'});
      await flash.send(id, {'kind': 'image', 'body': 'menu.png'}, bytes: png1x1);
      await flash.send(
        id,
        {'kind': 'audio', 'body': '语音.m4a', 'durationMs': 6000},
        bytes: Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8]),
      );
      await flash.send(
        id,
        {'kind': 'file', 'body': '周末出行安排.pdf'},
        bytes: Uint8List.fromList(utf8.encode('%PDF-1.4 sample')),
      );
    });
    addTearDown(() async {
      flash.request = null;
      flash.testPath = null;
      flash.testAccount = null;
    });

    Future<void> pumpFrame() async {
      await t.pump();
      await t.pump(const Duration(milliseconds: 350));
    }

    await t.pumpWidget(
      MaterialApp(
        theme: ShopSkin(List.filled(5, 3)).apply(AppTheme.light),
        home: Scaffold(
          body: ListenableBuilder(
            listenable: flash,
            builder: (c, _) => ListView(
              children: [for (final room in flash.tiles) FlashTile(room)],
            ),
          ),
        ),
      ),
    );
    await pumpFrame();

    // Enter flash chat room
    await t.tap(find.text('周末骑行'));
    await pumpFrame();
    await allowIO(t);
    await pumpFrame();

    // 1. Floating countdown pill visible & NO top LinearProgressIndicator
    expect(find.byKey(const ValueKey('flash_countdown_pill')), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);

    // 2. Avatars & DressedAvatar rendered alongside messages
    expect(find.byType(UserAvatar), findsWidgets);
    expect(find.byType(DressedAvatar), findsWidgets);

    // 3. Inline photo rendered directly as Image (NOT '[图片]' text placeholder)
    expect(find.text('[图片]'), findsNothing);
    expect(find.byType(Image), findsWidgets);

    // 4. Inline voice duration & sculpted PDF file card rendered
    expect(find.text('6″'), findsOneWidget);
    expect(find.text('周末出行安排.pdf'), findsOneWidget);
    expect(find.text('PDF'), findsOneWidget);

    // 5. Sending text has zero LinearProgressIndicator
    await t.enterText(find.byType(TextField).first, '刚发的实时消息');
    await t.pump();
    await t.tap(find.byKey(const ValueKey('chat_send_button')));
    await allowIO(t);
    await pumpFrame();
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.text('刚发的实时消息'), findsOneWidget);

    // 6. Slimmed '+' drawer shows flash-only 5 items, excludes heavy group items
    await t.tap(find.byKey(const ValueKey('chat_more_button')));
    await pumpFrame();
    expect(find.byKey(const ValueKey('flash_more_drawer')), findsOneWidget);
    expect(find.text('照片/视频'), findsOneWidget);
    expect(find.text('拍摄'), findsOneWidget);
    expect(find.text('文件'), findsOneWidget);
    expect(find.text('提醒成员'), findsOneWidget);
    expect(find.text('入群码'), findsOneWidget);
    expect(find.text('群互动'), findsNothing);
    expect(find.text('星贝福袋'), findsNothing);

    // 7. Open independent Flash Settings page
    await t.tap(find.byKey(const ValueKey('flash_settings_button')));
    await pumpFrame();
    expect(find.text('闪聊设置'), findsOneWidget);
    expect(find.text('闪聊成员'), findsOneWidget);
    expect(find.text('消息免打扰'), findsOneWidget);
    expect(find.text('查找本机记录'), findsOneWidget);
    expect(find.text('转为正式群聊'), findsOneWidget);
    expect(find.text('提前解散闪聊群'), findsOneWidget);

    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
}

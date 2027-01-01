import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_base/features/drive/drive.dart';
import 'package:flutter_base/features/star_shop/skin.dart';
import 'package:flutter_base/app/theme/app_theme.dart';
import 'package:flutter_base/utils/gloabl.dart';
import 'package:flutter_base/utils/storageUtil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory cache;

  setUpAll(() async {
    cache = Directory.systemTemp.createTempSync('plan_test_');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (_) async => cache.path,
    );
    SharedPreferences.setMockInitialValues({});
    await StorageUtil.init();
    GlobalUtil().userName = 'alice';
  });
  tearDownAll(() {
    driveOverride = null;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    cache.deleteSync(recursive: true);
  });
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({driveNoticeKey('alice'): 'ack'});
    driveOverride = (req) async => {
      'code': 100,
      if (req['op'] == 'lockStatus') 'enabled': false,
      'used': 42,
      'items': [
        if (req['op'] == 'list')
          for (int i = 0; i < 4; i++)
            <String, dynamic>{
              'id': '${i + 1}',
              'parent': '',
              'folder': i == 0,
              'name': ['出游', '方案.pdf', '文件.zip', '读书.txt'][i],
              'bytes': i * 7,
              'state': 'ready',
              'created': i + 100,
            },
      ],
    };
  });
  test('云盘卡片、分类、容量', () {
    expect(sizeText(5368709120), '5 GB');
    expect(isDriveCard('[全信云盘] ${"a" * 32}'), isTrue);
    expect(isDriveCard('[全信云盘] ${"a" * 32}!'), isFalse);
    expect(driveType('clip.MOV'), '视频');
    expect(driveType('img.heic'), '照片');
    expect(driveType('memo.DOCX'), '文档');
    expect(driveType('img.png.zip'), '其他');

    final t0 = DateTime(2026, 12, 29, 17, 38, 5);
    expect(
      driveDefaultUploadName(
        'image_picker_7B4C91A2-8E3D-4F12-9A61-3C8F2E1A7D09-12345-000001A2B3C4D5E6.MOV',
        now: t0,
      ),
      '视频_1229_173805.mov',
    );
    expect(
      driveDefaultUploadName(
        'trim.8A23F1C0-5E4B-41D9-B3C2-1F8E9D0A2B3C.MP4',
        now: t0,
      ),
      '视频_1229_173805.mp4',
    );
    expect(
      driveDefaultUploadName('IMG_20261229_173805_987654321.HEIC', now: t0),
      '照片_1229_173805.heic',
    );
    expect(
      driveDefaultUploadName('a1b2c3d4e5f60718293a4b5c6d7e8f90.pdf', now: t0),
      '文档_1229_173805.pdf',
    );
    expect(
      driveDefaultUploadName(
        '关于2026年度全公司数字化转型项目实施方案及阶段性验收评审报告（最终修订版）.pdf',
        now: t0,
      ),
      '关于2026年度全公司数字化转型.pdf',
    );
    expect(driveDefaultUploadName('旅行vlog.mp4', now: t0), '旅行vlog.mp4');
    expect(driveDefaultUploadName('方案.pdf', now: t0), '方案.pdf');

    final used = <String>{'视频_1229_173805.mov'};
    expect(
      driveDeduplicateName('视频_1229_173805.mov', used),
      '视频_1229_173805_2.mov',
    );
    expect(
      driveDeduplicateName('视频_1229_173805.mov', used),
      '视频_1229_173805_3.mov',
    );
  });
  test('仅 Wi-Fi 时无可用网络则暂停，开关按用户隔离', () async {
    const network = MethodChannel('com.yxcod.bigchat/network');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      network,
      (_) async => false,
    );
    final q = DriveQueue.forOwner('alice');
    await q.setWifiOnly(true);
    expect(DriveQueue.forOwner('bob').wifiOnly, isFalse);
    final t = DriveTask({'source': 'unread', 'state': '等待中'});
    await q.run(t);
    expect(t.state, '已暂停');
    expect(t.error, contains('Wi-Fi'));
    await q.setWifiOnly(false);
    binding.defaultBinaryMessenger.setMockMethodCallHandler(network, null);
  });
  Future<void> host(WidgetTester t, int suite, {double scale = 1}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 680);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: ShopSkin(
          List.filled(5, suite),
        ).apply(suite.isEven ? AppTheme.dark : AppTheme.light),
        builder: (c, w) => MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
          child: w!,
        ),
        home: const DrivePage(),
      ),
    );
    await t.pump();
  }

  Future<void> tap(WidgetTester t, String label) async {
    final f = find.text(label).last;
    await t.ensureVisible(f);
    await t.pump();
    await t.tap(f);
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    await t.pump();
  }

  for (int suite = 0; suite <= 7; suite++) {
    testWidgets('套装$suite 保险箱独立入口与创建引导', (t) async {
      driveOverride = (r) async => {
        'code': 100,
        'enabled': false,
        'items': [],
        'used': 0,
        'recovery': '',
      };
      await host(t, suite, scale: suite == 0 ? 1.5 : 1);
      await t.pumpAndSettle();
      await tap(t, '安全手册');
      expect(find.text('云盘安全手册'), findsOneWidget);
      await tap(t, '知道了');
      await tap(t, '隐私保险箱');
      expect(find.text('立即创建'), findsOneWidget);
      expect(find.text('分享给好友或群聊'), findsNothing);
      await tap(t, '立即创建');
      expect(find.text('验证全信登录密码'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
    testWidgets('套装$suite 扩容确认与容量回显', (t) async {
      int purchases = 0;
      driveOverride = (q) async {
        if (q['op'] == 'capacityBuy') {
          expect(q['sku'], 1);
          expect(q['revision'], 3);
          expect(q['beforeGB'], 0);
          expect(q.containsKey('price'), isFalse);
          expect(q['request'], hasLength(64));
          purchases++;
        }
        return {
          'code': 100,
          'enabled': false,
          'items': [],
          'used': 0,
          'quota': (5 + purchases * 10) * 1073741824,
          'balance': 200 - purchases * 150,
          'extraGB': purchases * 10,
          'maxExtraGB': 10240,
          'products': [
            {'sku': 1, 'revision': 3, 'name': '相册扩容包', 'price': 150, 'gb': 10},
          ],
        };
      };
      await host(t, suite, scale: suite == 0 ? 1.5 : 1);
      await t.pump();
      await tap(t, '星贝扩容');
      await t.pumpAndSettle();
      await tap(t, '立即扩容');
      expect(purchases, 0);
      await tap(t, '取消');
      expect(purchases, 0);
      await tap(t, '立即扩容');
      await tap(t, '确认购买');
      expect(purchases, 1);
      expect(find.text('15 GB'), findsOneWidget);
      expect(find.text('星贝不足'), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(find.textContaining('共 15 GB'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
  for (int suite = 0; suite <= 7; suite++) {
    testWidgets('云盘套装 $suite 窄屏、搜索、分享、上传、空间管理', (t) async {
      await host(t, suite, scale: suite == 0 ? 1.5 : 1);
      await tap(t, '文档');
      expect(find.text('方案.pdf'), findsOneWidget);
      expect(find.text('文件.zip'), findsNothing);
      await t.tap(find.byTooltip('查找'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'zip');
      await t.pump();
      expect(find.text('文件.zip'), findsOneWidget);
      await tap(t, '分享');
      expect(find.text('收到的'), findsOneWidget);
      await tap(t, '传输');
      await tap(t, '上传文件');
      expect(find.text('新建文件夹'), findsOneWidget);
      Navigator.pop(t.element(find.text('新建文件夹')));
      await t.pumpAndSettle();
      await tap(t, '云盘');
      await tap(t, '42 B');
      expect(find.textContaining('回收站'), findsOneWidget);
      // Opening an action sheet must NOT trigger an indeterminate loading bar!
      final indeterminateBars = t
          .widgetList<LinearProgressIndicator>(
            find.byType(LinearProgressIndicator),
          )
          .where((bar) => bar.value == null);
      expect(indeterminateBars, isEmpty);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('隐私保险箱锁定页主次按钮等宽居中且无溢出', (t) async {
    driveOverride = (r) async => {
      'code': 100,
      'enabled': false,
      'items': [],
      'used': 0,
      'recovery': 'encrypted-recovery-blob',
    };
    await host(t, 7, scale: 1.2);
    await t.pumpAndSettle();
    await tap(t, '隐私保险箱');
    expect(find.text('仅限授权设备访问'), findsOneWidget);
    expect(find.text('端侧加密'), findsOneWidget);
    expect(find.text('解锁保险箱'), findsOneWidget);
    expect(find.text('使用恢复密钥'), findsOneWidget);
    final unlockBtn = find.ancestor(
      of: find.text('解锁保险箱'),
      matching: find.byType(FilledButton),
    );
    final recoverBtn = find.ancestor(
      of: find.text('使用恢复密钥'),
      matching: find.byType(OutlinedButton),
    );
    final unlockRect = t.getRect(unlockBtn);
    final recoverRect = t.getRect(recoverBtn);
    expect(unlockRect.width, closeTo(recoverRect.width, 1.0));
    expect(unlockRect.left, closeTo(recoverRect.left, 1.0));
    expect(recoverRect.top, greaterThan(unlockRect.bottom));
    expect(t.takeException(), isNull);
  });

  testWidgets('传输记录页面展示空状态与任务卡片无溢出', (t) async {
    final q = DriveQueue.forOwner('alice');
    final sampleTask = DriveTask({
      'upload': true,
      'name': '设计方案终稿.pdf',
      'size': 2097152,
      'state': '已暂停',
    })..bytes = 1048576;
    q.jobs.add(sampleTask);
    addTearDown(() => q.jobs.remove(sampleTask));
    await host(t, 2, scale: 1.2);
    await t.pumpAndSettle();
    await tap(t, '传输');
    expect(find.text('传输任务'), findsOneWidget);
    expect(find.text('仅用 Wi-Fi 上传'), findsOneWidget);
    expect(find.text('设计方案终稿.pdf'), findsOneWidget);
    expect(find.text('已暂停'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}

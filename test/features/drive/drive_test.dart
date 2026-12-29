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
    driveOverride = (req) async => {
      'code': 100,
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
}

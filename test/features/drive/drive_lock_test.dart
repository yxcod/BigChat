import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_base/features/drive/drive.dart';
import 'package:flutter_base/app/theme/app_theme.dart';
import 'package:flutter_base/features/star_shop/skin.dart';
import 'package:flutter_base/core/config/app_config.dart';
import 'package:flutter_base/utils/storageUtil.dart';
import 'package:flutter_base/utils/gloabl.dart';
import 'package:flutter_base/utils/GlobalNavigatorKey.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await StorageUtil.init();
  });
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({driveNoticeKey('lock-test'):'ack'});
    GlobalUtil().userName = 'lock-test';
    GlobalUtil().token = 'example-token';
  });
  tearDown(() {
    AppConfig.setDriveTicket(null, null);
    driveOverride = null;
  });
  Future<void> host(WidgetTester t, Widget page, {int suite = 0}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 680);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: GlobalNavigatorKey.navigatorKey,
        routes: {'/login': (_) => const Scaffold(body: Text('登录页'))},
        theme: ShopSkin(
          List.filled(5, suite),
        ).apply(suite.isEven ? AppTheme.dark : AppTheme.light),
        builder: (c, w) => MediaQuery(
          data: MediaQuery.of(
            c,
          ).copyWith(textScaler: TextScaler.linear(suite == 0 ? 1.5 : 1)),
          child: w!,
        ),
        home: page,
      ),
    );
    await t.pump();
    await t.pump();
  }

  Future<void> draw(WidgetTester t, [List<int> path = const [0, 2, 5]]) async {
    final pad = find.byKey(const Key('drive_pattern_pad'));
    await t.ensureVisible(pad);
    await t.pump();
    final r = t.getRect(pad);
    Offset point(int i) =>
        r.topLeft + Offset(i % 3 + .5, i ~/ 3 + .5) * (r.width / 3);
    final g = await t.startGesture(point(path.first));
    for (final i in path.skip(1)) {
      await g.moveTo(point(i));
    }
    await g.up();
    await t.pump();
    await t.pump();
  }

  Future<void> tap(WidgetTester t, String label) async {
    final finder = find.text(label).last;
    await t.ensureVisible(finder);
    await t.pump();
    await t.tap(finder);
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
  }

  test('凭证只用于当前登录的云盘接口', () {
    AppConfig.setDriveTicket('a', 'ticket');
    Map headers(String path, String token) => AppConfig.driveHeaders(
      Uri.parse('${AppConfig.apiBaseUrl}$path'),
      token,
    );
    expect(headers('/api/drive', 'a')['X-Drive-Grant'], 'ticket');
    expect(headers('/api/transfer?kind=drive', 'a'), isNotEmpty);
    expect(headers('/api/drive/download?id=1', 'a'), isNotEmpty);
    expect(headers('/api/drive', 'b'), isEmpty);
    expect(headers('/api/transfer?kind=chat', 'a'), isEmpty);
    expect(
      AppConfig.driveHeaders(Uri.parse('https://example.org/api/drive'), 'a'),
      isEmpty,
    );
  });
  for (int suite = 0; suite < 8; suite++) {
    testWidgets('套装$suite 手势验证前不读文件、自动经过中间点', (t) async {
      final ops = <String>[];
      driveOverride = (req) async {
        ops.add(req['op']);
        if (req['op'] == 'lockVerify') {
          expect(req['pattern'], '0125');
          return {'code': 422, 'remaining': 4};
        }
        return {'code': 100, 'enabled': true};
      };
      await host(t, const DrivePage(), suite: suite);
      await draw(t, [0, 1]);
      expect(ops, ['lockStatus']);
      await draw(t);
      expect(ops, ['lockStatus', 'lockVerify']);
      expect(find.textContaining('还可尝试 4 次'), findsOneWidget);
      await tap(t, '忘记手势？使用登录密码重置');
      await draw(t);
      await draw(t, [0, 6, 7]);
      expect(find.textContaining('两次手势不一致'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
  testWidgets('登录密码确认设置，关闭前可取消', (t) async {
    final ops = <String>[];
    driveOverride = (req) async {
      ops.add(req['op']);
      if (req['op'] == 'lockSet') {
        expect(req['password'], 'example');
        expect(req['pattern'], '0125');
        return {'code': 100, 'enabled': true};
      }
      return {'code': 100, 'enabled': false};
    };
    await host(t, const DriveLockSettingsPage());
    await tap(t, '开启手势密码');
    await draw(t);
    await draw(t);
    await t.enterText(find.byType(TextField), 'example');
    await tap(t, '验证并保存');
    await tap(t, '关闭手势密码');
    await t.enterText(find.byType(TextField), 'example');
    await tap(t, '关闭手势密码');
    await tap(t, '取消');
    expect(ops, ['lockStatus', 'lockSet']);
    expect(t.takeException(), isNull);
  });
  testWidgets('状态读取异常时不显示内容', (t) async {
    driveOverride = (q) async => {'code': 503};
    await host(t, const DrivePage());
    expect(find.text('重新检查'), findsOneWidget);
    expect(find.text('我的文件'), findsNothing);
  });
  testWidgets('解锁后才加载列表，到期后隐藏内容并再次验证', (t) async {
    final ops = <String>[];
    driveOverride = (req) async {
      ops.add(req['op']);
      return {
        'code': 100,
        'enabled': true,
        'ticket': 'a' * 32,
        'items': [],
        'used': 0,
      };
    };
    await host(t, const DrivePage(), suite: 2);
    await draw(t);
    await t.pump();
    expect(ops, ['lockStatus', 'lockVerify', 'list']);
    expect(find.byKey(const Key('drive_pattern_pad')), findsNothing);
    await t.pump(const Duration(minutes: 30));
    await t.pump();
    expect(find.byKey(const Key('drive_pattern_pad')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('第五次失败后退出全信并清除凭证', (t) async {
    int attempts = 0;
    driveOverride = (req) async {
      if (req['op'] == 'lockVerify') {
        attempts++;
        return {'code': attempts == 5 ? 440 : 422, 'remaining': 5 - attempts};
      }
      return {'code': 100, 'enabled': true};
    };
    await host(t, const DrivePage(), suite: 3);
    for (int i = 0; i < 5; i++) {
      await draw(t);
    }
    await t.pump(const Duration(seconds: 1));
    await t.pump();
    expect(find.text('登录页'), findsOneWidget);
    expect(GlobalUtil().token, isNull);
  });
}

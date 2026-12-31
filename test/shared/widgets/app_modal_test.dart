import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_base/app/theme/app_theme.dart';
import 'package:flutter_base/features/settings/presentation/settings_page.dart';
import 'package:flutter_base/features/star_shop/skin.dart';
import 'package:flutter_base/shared/widgets/app_modal.dart';
import 'package:flutter_base/utils/storageUtil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> openHost(
  WidgetTester tester,
  Size size,
  Widget home, {
  double scale = 1,
  bool dark = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: dark ? AppTheme.dark : AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: home,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await StorageUtil.init();
  });
  for (final dark in [false, true]) {
    testWidgets('隐私模式示例和操作在窄屏可见，取消不启用 dark=$dark', (tester) async {
      await openHost(
        tester,
        const Size(320, 640),
        const SettingsPage(),
        dark: dark,
      );
      final privacyTile = find.byKey(const Key('privacy_mode_switch'));
      await tester.ensureVisible(privacyTile);
      await tester.tap(privacyTile);
      await tester.pumpAndSettle();
      expect(find.byType(AppDialog), findsOneWidget);
      expect(find.text('09:05'), findsOneWidget);
      expect(find.textContaining('锁屏使用'), findsOneWidget);
      final cancel = find.text('取消');
      final accept = find.text('开启');
      expect(tester.getCenter(cancel).dy, tester.getCenter(accept).dy);
      expect(
        tester.getCenter(cancel).dx,
        lessThan(tester.getCenter(accept).dx),
      );
      await tester.tap(cancel);
      await tester.pumpAndSettle();
      expect(find.byType(AppDialog), findsNothing);
      final privacySwitch = find.descendant(
        of: privacyTile,
        matching: find.byType(Switch),
      );
      expect(tester.widget<Switch>(privacySwitch).value, isFalse);
      expect(tester.takeException(), isNull);
    });
  }
  for (final sheet in [false, true]) {
    testWidgets('横屏大字号长文可滚动且能返回结果 sheet=$sheet', (tester) async {
      late BuildContext host;
      await openHost(
        tester,
        const Size(568, 284),
        Builder(
          builder: (context) {
            host = context;
            return const Scaffold();
          },
        ),
        scale: 1.8,
        dark: true,
      );
      Widget panel(BuildContext context) {
        const title = Text('确认操作');
        final content = Text('请阅读以下内容。' * 100);
        final actions = [
          AppModalAction(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          AppModalAction(
            destructive: true,
            onPressed: () => Navigator.pop(context, true),
            child: const Text('确认删除'),
          ),
        ];
        return sheet
            ? AppSheet(title: title, content: content, actions: actions)
            : AppDialog(title: title, content: content, actions: actions);
      }

      final result = sheet
          ? showAppSheet<bool>(context: host, builder: panel)
          : showAppDialog<bool>(
              context: host,
              builder: panel,
              barrierDismissible: false,
            );
      await tester.pumpAndSettle();
      if (!sheet) {
        await tester.tapAt(const Offset(2, 2));
        await tester.pumpAndSettle();
        expect(find.byType(AppDialog), findsOneWidget);
      }
      await tester.ensureVisible(find.text('确认删除'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认删除'));
      await tester.pumpAndSettle();
      expect(await result, isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('底部引导适配键盘和大字号，取消时不返回选项', (tester) async {
    late BuildContext host;
    await openHost(
      tester,
      const Size(320, 640),
      Builder(
        builder: (context) {
          host = context;
          return const Scaffold();
        },
      ),
      scale: 1.5,
    );
    final result = showAppMenu<int>(
      context: host,
      title: '上传到群相册',
      items: (sheet) => [
        for (int i = 0; i < 6; i++)
          ListTile(
            leading: const Icon(Icons.photo),
            title: Text('选择照片 $i'),
            subtitle: const Text('支持 JPEG、PNG、WebP，最大 5MB'),
            onTap: () => Navigator.pop(sheet, i),
          ),
      ],
    );
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 310);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('取消'));
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(find.text('取消')).dy, lessThan(330));
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(await result, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('长列表按需构建，滚动时仍可关闭', (tester) async {
    late BuildContext host;
    await openHost(
      tester,
      const Size(360, 720),
      Builder(
        builder: (context) {
          host = context;
          return const Scaffold();
        },
      ),
    );
    var built = 0;
    final result = showAppSheet<bool>(
      context: host,
      builder: (sheet) => AppSheet(
        title: const Text('版本记录'),
        list: SliverList.builder(
          itemCount: 200,
          itemBuilder: (_, i) {
            built++;
            return SizedBox(height: 64, child: Text('更新记录 $i'));
          },
        ),
        actions: [
          AppModalAction(
            onPressed: () => Navigator.pop(sheet, true),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(built, lessThan(40));
    final close = find.text('关闭');
    final position = tester.getCenter(close);
    await tester.drag(find.text('更新记录 3'), const Offset(0, -320));
    await tester.pumpAndSettle();
    expect(tester.getCenter(close), position);
    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(await result, isTrue);
    expect(tester.takeException(), isNull);
  });

  test('新增弹窗使用公共入口，游戏页面加载公共样式', () {
    final raw = RegExp(
      r'\b(?:showDialog|showGeneralDialog|showAdaptiveDialog|showModalBottomSheet|showBottomSheet|showCupertinoDialog|showCupertinoModalPopup|showMenu|AlertDialog|SimpleDialog|Dialog|CupertinoAlertDialog|CupertinoActionSheet|PopupMenuButton)(?:\.\w+)?(?:<[^;()]+>)?\s*\(',
    );
    final bypasses = <String>[];
    for (final file in Directory(
      'lib',
    ).listSync(recursive: true).whereType<File>()) {
      final path = file.path.replaceAll('\\', '/');
      if (!path.endsWith('.dart') ||
          path == 'lib/shared/widgets/app_modal.dart') {
        continue;
      }
      final lines = file.readAsLinesSync();
      for (final (index, line) in lines.indexed) {
        if (!line.trimLeft().startsWith('//') && raw.hasMatch(line)) {
          bypasses.add('$path:${index + 1}');
        }
      }
    }
    expect(
      bypasses,
      isEmpty,
      reason: '请使用 app_modal.dart 中的 AppDialog、AppSheet 或 showAppMenu',
    );
    for (final file in Directory(
      'assets/games',
    ).listSync(recursive: true).whereType<File>()) {
      if (file.path.endsWith('game.html')) {
        expect(
          file.readAsStringSync(),
          contains('href="app-modal.css"'),
          reason: file.path,
        );
      }
    }
  });

  testWidgets('全套主题风格下 AppDialog 与 AppSheet 均可正常渲染无异常', (tester) async {
    for (final suite in [0, 1, 2, 3, 4, 5, 6, 7]) {
      final dark = suite == 2 || suite == 4;
      final base = dark ? AppTheme.dark : AppTheme.light;
      final themed = ShopSkin(List.filled(5, suite)).apply(base);
      late BuildContext host;
      await tester.pumpWidget(
        MaterialApp(
          theme: themed,
          home: Builder(
            builder: (context) {
              host = context;
              return const Scaffold();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      final dialogFuture = showAppDialog<bool>(
        context: host,
        builder: (ctx) => AppDialog(
          title: Text('套装 $suite 弹窗'),
          content: const Text('验证弹窗与主题套装样式同步'),
          actions: [
            AppModalAction(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消'),
            ),
            AppModalAction(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('确定'),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AppDialog), findsOneWidget);
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
      expect(await dialogFuture, isTrue);

      final sheetFuture = showAppSheet<bool>(
        context: host,
        builder: (ctx) => AppSheet(
          title: Text('套装 $suite 抽屉'),
          content: const Text('验证底部抽屉与主题套装样式同步'),
          actions: [
            AppModalAction(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('知道了'),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AppSheet), findsOneWidget);
      await tester.tap(find.text('知道了'));
      await tester.pumpAndSettle();
      expect(await sheetFuture, isTrue);
      expect(tester.takeException(), isNull);
    }
  });
}

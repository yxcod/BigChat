import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_base/features/plans/plans.dart';
import 'package:flutter_base/features/plans/route_planner.dart';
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
  late PlanData plan;
  final calls = <PlanData>[];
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
    planRequestOverride = null;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    cache.deleteSync(recursive: true);
  });
  setUp(() {
    calls.clear();
    plan = {
      'owner': 'alice',
      'title': '周末环湖骑行',
      'id': '42',
      'version': 2,
      'people': [
        {'id': 'alice', 'state': 'active'},
        {'id': 'bob', 'state': 'active'},
      ],
      'ended': false,
      'nodes': [
        for (int i = 0; i < 3; i++)
          <String, dynamic>{
            'title': '第$i站',
            'status': i == 0 ? 'late' : 'todo',
            'due': 1800000000000 + i * 60000,
            'assigned': ['alice', 'bob'],
            'marks': <String, dynamic>{},
            'count': 2,
            'done': 0,
            'who': '*',
            'photos': [],
            'place': '公园',
            'detail': '集合',
            'lat': 32.1 + i * .01,
            'lng': 118.1 + i * .02,
          },
      ],
    };
    planRequestOverride = (r) async {
      calls.add(r);
      return {
        'code': 100,
        'plan': plan,
        'plans': [plan],
        'id': '42',
      };
    };
  });
  test('只识别固定格式的分享卡片，照片剥离位置元数据', () {
    final valid = '[计划导图] ${'a' * 32}';
    expect(isPlanCard(valid), isTrue);
    expect(isPlanCard('$valid?'), isFalse);
    expect(isPlanCard('计划导图'), isFalse);
    expect(
      planJpeg(
        Uint8List.fromList([
          255,
          216,
          255,
          225,
          0,
          4,
          9,
          9,
          255,
          218,
          0,
          2,
          255,
          217,
        ]),
      ),
      [255, 216, 255, 218, 0, 2, 255, 217],
    );
    expect(() => planJpeg(Uint8List(12)), throwsA(isA<Exception>()));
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
        home: const ToolsPage(),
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
    testWidgets('套装 $suite 窄屏计划、旅程、地图、分享与节点补记', (t) async {
      await host(t, suite, scale: suite == 0 ? 1.4 : 1);
      await tap(t, '计划导图');
      await tap(t, '周末环湖骑行');
      await tap(t, '旅程');
      await tap(t, '地图路线');
      expect(find.textContaining('按选点坐标'), findsOneWidget);
      await tap(t, '时间轴');
      await tap(t, '第0站');
      await tap(t, '补记完成');
      expect(
        calls.any(
          (r) =>
              r['op'] == 'mark' &&
              r['version'] == 2 &&
              r['index'] == 0 &&
              r['status'] == 'done',
        ),
        isTrue,
      );
      await tap(t, '分享计划');
      await tap(t, '当前快照');
      expect(find.textContaining('只保留此刻'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
  testWidgets(
    '地图窄屏大字号切换、全屏、返回与复用行程',
    (t) async {
      addTearDown(() {
        planMapOverride = null;
      });
      var queries = 0;
      planMapOverride = (
        initialize: () async {},
        lookup: (a, b, m) async {
          queries++;
          return const Road(200, Duration(minutes: 3), []);
        },
      );
      await host(t, 0, scale: 1.4);
      await tap(t, '计划导图');
      await tap(t, '周末环湖骑行');
      await tap(t, '地图路线');
      expect(find.textContaining('400 米 · 约 6 分钟'), findsOneWidget);
      expect(queries, 2);
      Future<void> selectMode(String label) async {
        final chip = find.byKey(ValueKey('travel_mode_$label')).last;
        await t.ensureVisible(chip);
        await t.pump();
        await t.tap(chip);
        await t.pump();
        await t.pump(const Duration(milliseconds: 400));
      }

      await selectMode('步行');
      expect(queries, 4);
      final full = find.byTooltip('全屏查看');
      await t.ensureVisible(full);
      await t.pump();
      await t.tap(full);
      await t.pump();
      await t.pump(const Duration(milliseconds: 600));
      expect(find.byTooltip('全屏查看'), findsNothing);
      await selectMode('骑行');
      expect(queries, 6);
      Navigator.of(t.element(find.text('骑行').last)).pop();
      await t.pump();
      await t.pump(const Duration(milliseconds: 600));
      await t.pump();
      Scrollable.of(t.element(find.byTooltip('全屏查看'))).position.jumpTo(0);
      await t.pump();
      await tap(t, '旅程');
      await tap(t, '地图路线');
      expect(queries, 6);
      expect(
        t
            .widget<Semantics>(find.byKey(const ValueKey('travel_mode_骑行')))
            .properties
            .selected,
        isTrue,
      );
      await tap(t, '骑行 ▾');
      await tap(t, '公交');
      expect(queries, 7);
      expect(find.textContaining('混合出行'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets('无可见坐标的计划不会初始化地图或请求路线', (t) async {
    var initialized = false;
    planMapOverride = (
      initialize: () async {
        initialized = true;
      },
      lookup: (a, b, m) async => throw StateError('不能查询隐藏站点'),
    );
    addTearDown(() => planMapOverride = null);
    for (final n in plan['nodes']) {
      n.remove('lat');
      n.remove('lng');
      n.remove('place');
    }
    await host(t, 1);
    await tap(t, '计划导图');
    await tap(t, '周末环湖骑行');
    await tap(t, '地图路线');
    expect(find.textContaining('暂无可见坐标'), findsOneWidget);
    expect(initialized, isFalse);
  });

  testWidgets('创建节点、返回恢复草稿与发布', (t) async {
    await host(t, 3);
    await tap(t, '计划导图');
    await tap(t, '新建计划');
    await t.enterText(find.byType(TextField).first, '今天的计划');
    await t.pump();
    await tap(t, '添加节点');
    await t.enterText(find.byType(TextField).first, '跑步');
    await tap(t, '保存节点');
    await t.pageBack();
    await t.pumpAndSettle();
    await tap(t, '草稿 · 今天的计划');
    await tap(t, '生成计划导图');
    final request = calls.firstWhere((r) => r['op'] == 'create');
    expect(request['nodes'][0]['title'], '跑步');
    expect(request['nodes'][0]['who'], 'alice');
    expect(StorageUtil.getString('plan.draft.v1.alice'), isNull);
  });

  testWidgets('通知打开指定站点', (t) async {
    await host(t, 2);
    openPlan(t.element(find.byType(ToolsPage)), '42', station: 2);
    await t.pumpAndSettle();
    expect(find.text('2 · 第1站'), findsOneWidget);
    expect(find.text('标记完成'), findsOneWidget);
  });
  testWidgets('接受邀请之前不暴露节点', (t) async {
    plan = {
      'id': '42',
      'owner': 'bob',
      'title': '出发',
      'pending': true,
      'count': 3,
      'nodes': [],
      'ended': false,
    };
    await host(t, 1);
    await tap(t, '计划导图');
    await tap(t, '邀请');
    await tap(t, '出发');
    expect(find.text('加入计划'), findsOneWidget);
    expect(find.text('分享计划'), findsNothing);
    await tap(t, '加入计划');
    expect(calls.any((r) => r['op'] == 'join'), isTrue);
  });
  testWidgets('默认分享隐藏时间、位置、打卡和成员记录', (t) async {
    plan = {
      'title': '旅行',
      'snapshot': false,
      'copy': false,
      'ended': false,
      'nodes': [
        <String, dynamic>{
          'title': '集合',
          'done': 0,
          'count': 2,
          'photos': [],
          'status': 'todo',
        },
      ],
    };
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: PlanCard('[计划导图] ${'a' * 32}')),
      ),
    );
    await tap(t, '计划导图');
    expect(find.text('分享计划'), findsNothing);
    expect(find.text('复制为新计划'), findsNothing);
    await tap(t, '集合');
    expect(find.text('标记完成'), findsNothing);
    expect(find.text('知道了'), findsOneWidget);
  });
}

import 'dart:io';
import 'package:flutter_base/pages/mainPages/main_glass_navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_base/app/theme/app_theme.dart';
import 'package:flutter_base/features/star_shop/skin.dart';
import 'package:flutter_base/features/star_shop/space_theme_fx.dart';
import 'package:flutter_base/features/square/square.dart';
import 'package:flutter_base/model/userInfoModel.dart';
import 'package:flutter_base/shared/widgets/photo_preview.dart';
import 'package:flutter_base/utils/gloabl.dart';
import 'package:flutter_base/utils/storageUtil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const capture = bool.fromEnvironment('SQUARE_PREVIEW');
  test('单视频最多150MB，图片保持24MB，空附件和越界均不允许上传', () {
    const mb = 1024 * 1024;
    expect(squarePartCount(150 * mb, video: true), 400);
    expect(squarePartCount(24 * mb, video: false), 64);
    expect(squarePartCount(24 * mb + 1, video: true), 65);
    expect(
      () => squarePartCount(150 * mb + 1, video: true),
      throwsA(contains('150 MB')),
    );
    expect(
      () => squarePartCount(24 * mb + 1, video: false),
      throwsA(contains('24 MB')),
    );
    expect(() => squarePartCount(0, video: true), throwsA(contains('为空')));
  });
  final calls = <Sq>[];
  final author = {
    'name': '山野来信',
    'user': 'river',
    'avatar': '',
    'follow': '',
    'verified': '',
  };
  final post = <String, dynamic>{
    'author': author,
    'id': 1,
    'body': '沿着海岸线走到日落，今天的风里有橘子汽水的味道。你们最喜欢在哪儿看日落？',
    'category': '旅行',
    'city': '深圳',
    'stamp': 1798792500000,
    'tags': ['日落收集计划', '海边散步'],
    'liked': '',
    'saved': '',
    'likes': 32,
    'comments': 6,
    'shares': 2,
    'allowComment': true,
    'allowShare': true,
    'options': ['海边', '山顶', '家里的阳台'],
    'until': 2099999999999,
    'votes': {'0': 18, '1': 5},
  };
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await StorageUtil.init();
    if (capture) {
      final font = FontLoader('SquareTest')
        ..addFont(
          File(
            '/System/Library/Fonts/STHeiti Light.ttc',
          ).readAsBytes().then((b) => ByteData.sublistView(b)),
        );
      await font.load();
      final icons = FontLoader('MaterialIcons')
        ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
      await icons.load();
    }
  });
  setUp(() {
    GlobalUtil().userName = 'alice';
    calls.clear();
    squareRequestOverride = (b) async {
      calls.add(b);
      return {
        'code': 100,
        'images': 9,
        'categories': ['游戏', '摄影', '旅行'],
        'filters': [],
        'prefs': {'ready': true},
        'unread': 2,
        'topics': ['日落收集计划', '城市漫游', '游戏攻略'],
        'item': post,
        'rows': switch (b['op']) {
          'feed' => [post],
          'inbox' => [
            {
              'author': author,
              'type': '更新',
              'stamp': 1798792500000,
              'id': 9,
              'post': 1,
              'read': false,
            },
          ],
          _ => [],
        },
      };
    };
  });
  tearDown(() {
    squareRequestOverride = null;
    squareUnread.value = 0;
  });
  Future<void> host(WidgetTester t, int i, Widget page) async {
    t.view.physicalSize = capture ? const Size(390, 844) : const Size(320, 690);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    var theme = ShopSkin(
      List.filled(5, i),
    ).apply(i.isEven ? AppTheme.dark : AppTheme.light);
    if (capture) {
      theme = theme.copyWith(
        textTheme: theme.textTheme.apply(fontFamily: 'SquareTest'),
      );
    }
    await t.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme,
        builder: (c, w) => MediaQuery(
          data: MediaQuery.of(c).copyWith(
            textScaler: TextScaler.linear(i == 0 && !capture ? 1.35 : 1),
          ),
          child: w!,
        ),
        home: Scaffold(
          extendBody: true,
          bottomNavigationBar: capture
              ? MainGlassNavigation(
                  currentIndex: 2,
                  unreadCount: 0,
                  hasNewMoments: false,
                  onSelected: (_) {},
                )
              : null,
          body: page,
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  for (int i = 0; i < 8; i++) {
    testWidgets('星圈 $i 发现、进入、成员签到与设置', (t) async {
      final base = squareRequestOverride!;
      final hub = <String, dynamic>{
        'name': '光影收藏家',
        'id': 33,
        'members': 86,
        'recent': 1,
        'category': '摄影',
        'cover': 2,
        'bio': '用一点光，收藏城市的日常。',
        'role': 'owner',
        'official': true,
        'tags': ['夜景'],
        'notice': '周末一起看日落',
        'state': 0,
      };
      var signed = false;
      squareRequestOverride = (b) async {
        final r = await base(b);
        if (b['op'] == 'directory') {
          r['rows'] = [
            hub,
            {
              ...hub,
              'name': '远征攻略',
              'cover': 3,
              'official': false,
              'closed': true,
              'category': '游戏',
              'bio': '一起挑战更难的关卡',
              'role': 'member',
            },
          ];
          r['topics'] = [
            {'tag': '城市漫游', 'authors': 42},
            {'tag': '消灭BUG', 'authors': 23},
          ];
        }
        if (b['op'] == 'feed') {
          r['hub'] = hub;
          r['rows'] = [
            {...post, 'hub': 33, 'hubName': hub['name'], 'format': '提问'},
          ];
        }
        if (b['kind'] == 'sign') signed = true;
        if (b['kind'] == 'members') {
          r['hub'] = hub;
          r['rows'] = [
            {
              ...author,
              'user': 'alice',
              'role': 'owner',
              'level': 2,
              'xp': 25,
              'checked': signed,
              'medal': '初露锋芒',
            },
            {
              'role': 'request',
              'xp': 0,
              'name': '测试申请人',
              'user': '12345678901',
              'avatar': '',
            },
          ];
        }
        return r;
      };
      await host(t, i, const HubDirectory());
      if (capture && (i == 3 || i == 0)) {
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('/tmp/175-hubs-$i.png'),
        );
      }
      await t.ensureVisible(find.textContaining('光影收藏家').first);
      await t.pumpAndSettle();
      await t.tap(find.textContaining('光影收藏家').first);
      await t.pumpAndSettle();
      await t.tap(find.text('浏览星圈'));
      await t.pumpAndSettle();
      expect(find.text('周末一起看日落'), findsOneWidget);
      if (capture && i == 3) {
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('/tmp/175-feed.png'),
        );
      }
      await t.ensureVisible(find.text('签到 · 成员榜'));
      await t.pumpAndSettle();
      await t.tap(find.text('签到 · 成员榜'));
      await t.pumpAndSettle();
      await t.tap(find.text('每日签到'));
      await t.pumpAndSettle();
      expect(find.text('今天已签到'), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('管理'));
      await t.pumpAndSettle();
      await t.tap(find.text('管理'));
      await t.pumpAndSettle();
      expect(find.text('星圈设置'), findsOneWidget);
      await t.tap(find.text('入圈申请'));
      await t.pumpAndSettle();
      expect(find.text('测试申请人'), findsOneWidget);
      expect(find.textContaining('12345678901'), findsNothing);
      await t.tap(find.byTooltip('审核申请'));
      await t.pumpAndSettle();
      expect(find.text('同意加入'), findsOneWidget);
      expect(find.text('拒绝申请'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('套装 $i 推荐、投票、关注、发帖及键盘', (t) async {
      await host(t, i, const SquarePage());
      expect(find.text('山野来信'), findsOneWidget);
      if (capture && (i == 0 || i == 3)) {
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('/tmp/square-$i.png'),
        );
      }
      await t.tap(find.text('+ 关注'));
      await t.pumpAndSettle();
      expect(
        calls.any((e) => e['kind'] == 'follow' && e['target'] == 'river'),
        isTrue,
      );
      await t.ensureVisible(find.text('山顶'));
      await t.pumpAndSettle();
      await t.tap(find.text('山顶'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('投票'));
      await t.pumpAndSettle();
      await t.tap(find.text('投票'));
      await t.pumpAndSettle();
      expect(calls.any((e) => e['kind'] == 'vote'), isTrue);
      await t.drag(find.byType(ListView).first, const Offset(0, 1100));
      await t.pumpAndSettle();
      await t.tap(find.text('发帖'));
      await t.pumpAndSettle();
      expect(find.text('发布帖子'), findsOneWidget);
      t.view.viewInsets = const FakeViewPadding(bottom: 250);
      await t.enterText(find.byType(TextField).first, '周末出发');
      await t.pumpAndSettle();
      t.view.resetViewInsets();
      await t.pumpAndSettle();
      await t.tap(find.text('发布'));
      await t.pumpAndSettle();
      expect(
        calls.any((e) => e['op'] == 'publish' && e['body'] == '周末出发'),
        isTrue,
      );
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('私密圈发帖保留圈号、正文话题去重和提问类型', (t) async {
    await host(
      t,
      0,
      const SquareComposer(
        hub: {'id': 42, 'closed': true, 'name': '同好', 'category': '游戏'},
        initial: '',
      ),
    );
    expect(find.textContaining('仅圈内可见'), findsOneWidget);
    expect(find.text('仅圈内'), findsOneWidget);
    expect(find.text('公开'), findsNothing);
    await t.enterText(find.byType(TextField).first, '求助 #攻略 #攻略 #新手');
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.text('提问'),
      160,
      scrollable: find.byType(Scrollable).first,
    );
    await t.tap(find.text('提问'));
    await t.pumpAndSettle();
    await t.tap(find.text('发布'));
    await t.pumpAndSettle();
    final b = calls.singleWhere((x) => x['op'] == 'publish');
    expect(b['hub'], 42);
    expect(b['allowShare'], false);
    expect(b['tags'], ['攻略', '新手']);
    expect(b['format'], '提问');
  });
  testWidgets('从星广场进入星圈并创建审核圈', (t) async {
    final base = squareRequestOverride!;
    var attempt = 0;
    squareRequestOverride = (b) async {
      if (b['kind'] == 'create') {
        attempt++;
        if (attempt == 1) {
          return {
            'code': 429,
            'reason': 'hubCooldown',
            'retryAt': DateTime(2027, 1, 9, 14, 35, 12).millisecondsSinceEpoch,
          };
        }
        if (attempt == 2) {
          return {'code': 429, 'reason': 'hubLimit', 'limit': 3};
        }
      }
      final r = await base(b);
      if (b['op'] == 'directory') {
        r['topics'] = [];
        r['rows'] = [];
      }
      return r;
    };
    await host(t, 1, const SquarePage());
    await t.ensureVisible(find.text('星圈'));
    await t.pumpAndSettle();
    await t.tap(find.text('星圈'));
    await t.pumpAndSettle();
    await t.tap(find.text('创建星圈'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField).first, '星空摄影');
    await t.ensureVisible(find.textContaining('私密星圈'));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('私密星圈'));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.widgetWithText(FilledButton, '创建星圈'),
      130,
      scrollable: find.byType(Scrollable).first,
    );
    await t.tap(find.widgetWithText(FilledButton, '创建星圈'));
    await t.pumpAndSettle();
    expect(find.textContaining('1月9日 14:35:12'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, '创建星圈'));
    await t.pumpAndSettle();
    expect(find.textContaining('星圈持有上限'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, '创建星圈'));
    await t.pumpAndSettle();
    final b = calls.singleWhere((x) => x['kind'] == 'create');
    expect(b['name'], '星空摄影');
    expect(b['closed'], true);
  });
  testWidgets('消息中心阅读后进入详情', (t) async {
    await host(t, 1, const SquareInbox());
    await t.tap(find.textContaining('发布了新帖子'));
    await t.pumpAndSettle();
    expect(calls.any((e) => e['op'] == 'read' && e['id'] == 9), isTrue);
    expect(find.text('帖子详情'), findsOneWidget);
  });
  testWidgets('首次选择兴趣并保存偏好', (t) async {
    final normal = squareRequestOverride!;
    bool first = true;
    squareRequestOverride = (b) async {
      final r = await normal(b);
      if (b['op'] == 'init' && first) {
        first = false;
        r['prefs'] = {};
      }
      return r;
    };
    await host(t, 1, const SquarePage());
    await t.tap(find.text('摄影'));
    await t.pumpAndSettle();
    await t.tap(find.text('开启探索'));
    await t.pumpAndSettle();
    expect(
      calls.any((b) => b['op'] == 'prefs' && b['chosen'].contains('摄影')),
      isTrue,
    );
  });
  final run = <String, dynamic>{
    'stage': 7,
    'mode': 0,
    'progress': 100,
    'hero': 7,
    'at': 1798792500000,
    'score': 218600,
    'kills': 326,
    'seconds': 153,
  };
  for (int i = 0; i < 8; i++) {
    testWidgets('第三期 $i 战绩、官方标识与打赏确认', (t) async {
      final base = squareRequestOverride!;
      final card = {
        ...post,
        'body': '终于通关了！',
        'run': run,
        'options': null,
        'author': {
          ...author,
          'official': '游戏运营',
          'level': 4,
          'palette': i,
          'frame': i,
        },
      };
      squareRequestOverride = (b) async {
        final r = await base(b);
        if (b['op'] == 'feed') r['rows'] = [card];
        if (b['op'] == 'tipInfo') {
          r.addAll({
            'balance': 300,
            'enabled': true,
            'cap': 2000,
            'gifts': [
              for (final e in {
                '鲜花': 1,
                '咖啡': 6,
                '钻石': 18,
                '火箭': 66,
                '星球': 188,
                '皇冠': 520,
              }.entries)
                {'name': e.key, 'price': e.value},
            ],
          });
        }
        return r;
      };
      await host(t, i, const SquarePage());
      expect(find.text('霜璃'), findsOneWidget);
      expect(find.textContaining('游戏运营', findRichText: true), findsOneWidget);
      await t.ensureVisible(find.text('打赏'));
      await t.pumpAndSettle();
      if (capture && (i == 0 || i == 3)) {
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('/tmp/174card-$i.png'),
        );
      }
      await t.tap(find.text('打赏'));
      await t.pumpAndSettle();
      expect(calls.any((q) => q['op'] == 'tip'), isFalse);
      await t.ensureVisible(find.textContaining('咖啡'));
      await t.pumpAndSettle();
      await t.tap(find.textContaining('咖啡'));
      await t.pumpAndSettle();
      if (capture && i == 3) {
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('/tmp/174gift.png'),
        );
      }
      await t.ensureVisible(find.text('确认送出 6 星贝'));
      await t.pumpAndSettle();
      await t.tap(find.text('确认送出 6 星贝'));
      await t.pumpAndSettle();
      final order = calls.singleWhere((q) => q['op'] == 'tip');
      expect(order['price'], 6);
      expect(order['target'], 'river');
      expect(order['gift'], 1);
      expect(t.takeException(), isNull);
    });
    testWidgets('第三期 $i 主页装扮与简介', (t) async {
      final base = squareRequestOverride!;
      squareRequestOverride = (b) async {
        final r = await base(b);
        if (b['op'] == 'people') {
          r['author'] = {
            ...author,
            'user': 'alice',
            'level': 3,
            'xp': 74,
            'fans': 4,
            'following': 3,
            'posts': 5,
            'likes': 12,
            'bio': '记录每一次冒险',
            'frame': i,
            'cover': 3,
          };
        }
        return r;
      };
      await host(
        t,
        i,
        const SquarePage(title: '我的主页', user: 'alice', channel: 'author'),
      );
      await t.tap(find.text('装扮主页'));
      await t.pumpAndSettle();
      if (capture && i == 3) {
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('/tmp/174profile.png'),
        );
      }
      await t.tap(find.text('星轨'));
      await t.pumpAndSettle();
      await t.tap(find.text('简介与成长'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextFormField), '新的故事');
      await t.pumpAndSettle();
      await t.tap(find.text('保存主页'));
      await t.pumpAndSettle();
      expect(
        calls.any(
          (q) => q['op'] == 'profile' && q['cover'] == 2 && q['bio'] == '新的故事',
        ),
        isTrue,
      );
      expect(t.takeException(), isNull);
    });
  }
  testWidgets('战绩只发送结算时间，不采信客户端分数', (t) async {
    await host(t, 1, SquareComposer(run: run, initial: ''));
    await t.tap(find.text('发布'));
    await t.pumpAndSettle();
    final req = calls.singleWhere((q) => q['op'] == 'publish');
    expect(req['runAt'], run['at']);
    expect(req.containsKey('run'), isFalse);
  });

  test('星广场头像 URL 解析支持鉴权下载地址、完整 URL 与本人本地资料兜底', () {
    GlobalUtil().userName = 'alice';
    GlobalUtil().token = 'test-token-123';
    GlobalUtil().userInfoModel = UserInfoModel.formJSON({
      'userName': 'alice',
      'nickName': 'Alice',
      'avatar': 'self_avatar.jpg',
    });
    addTearDown(() {
      GlobalUtil().token = null;
      GlobalUtil().userInfoModel = UserInfoModel.formJSON({});
    });

    final peerUrl = resolveSquareAvatarUrl({
      'user': 'river',
      'avatar': 'river_head.png',
    });
    expect(peerUrl, contains('/api/image/download'));
    expect(peerUrl, contains('userName=river'));
    expect(peerUrl, contains('imageName=river_head.png'));

    expect(
      resolveSquareAvatarUrl({'user': 'river', 'avatar': 'init'}),
      isEmpty,
    );
    expect(
      resolveSquareAvatarUrl({'user': 'river', 'avatar': '👤'}),
      isEmpty,
    );
    expect(
      resolveSquareAvatarUrl({
        'user': 'river',
        'avatar': 'https://example.com/custom.png',
      }),
      'https://example.com/custom.png',
    );

    final selfFallback = resolveSquareAvatarUrl({
      'user': 'alice',
      'avatar': 'init',
    });
    expect(selfFallback, contains('userName=alice'));
    expect(selfFallback, contains('imageName=self_avatar.jpg'));
  });

  testWidgets('发帖作者头像通过带鉴权缓存的 PhotoPreview 加载并渲染套装特效', (t) async {
    GlobalUtil().userName = 'alice';
    GlobalUtil().token = 'test-token-123';
    addTearDown(() => GlobalUtil().token = null);

    final base = squareRequestOverride!;
    squareRequestOverride = (b) async {
      final r = await base(b);
      if (b['op'] == 'feed') {
        r['rows'] = [
          {
            ...post,
            'options': null,
            'author': {
              ...author,
              'avatar': 'river_real_avatar.jpg',
              'palette': 3,
              'frame': 3,
              'level': 4,
            },
          },
        ];
      }
      return r;
    };

    await host(t, 3, const SquarePage());
    expect(find.byType(PhotoPreview), findsWidgets);
    expect(find.byType(FriendSuiteAvatarFrame), findsWidgets);
    expect(find.byType(FriendSuiteRowFxOverlay), findsWidgets);
    expect(find.byType(FriendSuiteBadgePill), findsWidgets);
    await t.pump(const Duration(seconds: 3));
    expect(t.takeException(), isNull);
  });

  testWidgets('我的广场 Bento 弹窗与通知矩阵在窄屏下无溢出', (t) async {
    for (final s in const [0, 2, 4, 7]) {
      await t.pumpWidget(const SizedBox.shrink());
      await host(t, s, const SquarePage());
      await t.tap(find.byTooltip('我的广场'));
      await t.pumpAndSettle();
      expect(find.text('我的主页'), findsOneWidget);
      expect(find.text('收藏夹'), findsOneWidget);
      expect(find.text('浏览历史'), findsOneWidget);
      expect(find.text('草稿箱'), findsOneWidget);
      expect(find.text('通知设置'), findsOneWidget);
      if (capture && (s == 7 || s == 4)) {
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('/tmp/177-mysquare-$s.png'),
        );
      }
      await t.tap(find.text('通知设置'));
      await t.pumpAndSettle();
      expect(find.text('提醒类别'), findsOneWidget);
      expect(find.text('站内'), findsOneWidget);
      expect(find.text('推送'), findsOneWidget);
      if (capture && s == 7) {
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('/tmp/177-matrix-$s.png'),
        );
      }
      expect(t.takeException(), isNull);
    }
  });

  testWidgets('我的主页全景封面与消息中心5分组在多套主题下渲染正常', (t) async {
    final base = squareRequestOverride!;
    squareRequestOverride = (b) async {
      final r = await base(b);
      if (b['op'] == 'people') {
        r['author'] = {
          ...author,
          'user': 'alice',
          'name': '叶翔',
          'level': 3,
          'xp': 74,
          'fans': 12,
          'following': 8,
          'posts': 5,
          'likes': 46,
          'bio': '记录每一次冒险与灵感',
          'palette': 7,
          'frame': 7,
          'cover': 1,
        };
      }
      return r;
    };
    for (final s in const [0, 2, 4, 7]) {
      await host(
        t,
        s,
        const SquarePage(title: '我的主页', user: 'alice', channel: 'author'),
      );
      expect(find.text('装扮主页'), findsOneWidget);
      if (capture && (s == 7 || s == 2)) {
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('/tmp/177-myprofile-$s.png'),
        );
      }
      await host(t, s, const SquareInbox());
      expect(find.text('互动'), findsOneWidget);
      expect(find.text('打赏'), findsOneWidget);
      expect(find.text('星圈'), findsOneWidget);
      if (capture && s == 7) {
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('/tmp/177-inbox-$s.png'),
        );
      }
      expect(t.takeException(), isNull);
    }
  });

  testWidgets('方案A 发布帖子页与星翼发布按钮在多套主题下无溢出且交互完整', (t) async {
    for (final s in const [0, 1, 4, 7]) {
      await t.pumpWidget(const SizedBox.shrink());
      await host(t, s, const SquareComposer(initial: ''));
      expect(find.text('发布帖子'), findsOneWidget);
      expect(find.text('发布'), findsOneWidget);
      expect(find.text('普通'), findsOneWidget);
      expect(find.text('提问'), findsOneWidget);
      expect(find.text('连载'), findsOneWidget);
      if (capture && (s == 1 || s == 4 || s == 7)) {
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('/tmp/179-composer-$s.png'),
        );
      }
      await t.tap(find.byTooltip('投票'));
      await t.pumpAndSettle();
      expect(find.text('发起投票'), findsOneWidget);
      expect(t.takeException(), isNull);
    }
  });

  testWidgets('星圈帖子使用轻盈微星圈标与右上角小盾管理图标', (t) async {
    final base = squareRequestOverride!;
    squareRequestOverride = (b) async {
      final r = await base(b);
      if (b['op'] == 'feed') {
        r['rows'] = [
          {
            ...post,
            'options': null,
            'hub': 33,
            'hubName': '光影收藏家',
            'manager': true,
          },
        ];
      }
      return r;
    };
    await host(t, 3, const SquarePage());
    expect(find.text('光影收藏家'), findsOneWidget);
    expect(find.text('管理帖子'), findsNothing);
    expect(find.byTooltip('圈内管理'), findsOneWidget);
    await t.tap(find.byTooltip('圈内管理'));
    await t.pumpAndSettle();
    expect(find.text('圈内管理'), findsOneWidget);
    expect(find.text('圈内置顶'), findsOneWidget);
    expect(find.text('设为精华'), findsOneWidget);
    expect(find.text('移除违规帖'), findsOneWidget);
    await t.tap(find.byIcon(Icons.close_rounded).last);
    await t.pumpAndSettle();

    await t.tap(find.byTooltip('帖子选项'));
    await t.pumpAndSettle();
    expect(find.text('帖子选项'), findsOneWidget);
    expect(find.text('添加收藏'), findsOneWidget);
    expect(find.text('复制编号'), findsOneWidget);
    expect(find.text('不感兴趣'), findsOneWidget);
    expect(find.text('屏蔽作者'), findsOneWidget);
    expect(find.text('举报帖子'), findsOneWidget);
    if (capture) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('/tmp/181-post-options.png'),
      );
    }
    expect(t.takeException(), isNull);
  });

  testWidgets('方案A 创建星圈支持 8 款封面、可选星圈头像与公开私密双选卡', (t) async {
    final base = squareRequestOverride!;
    squareRequestOverride = (b) async {
      final r = await base(b);
      if (b['op'] == 'directory') {
        r['topics'] = [];
        r['rows'] = [];
      }
      return r;
    };
    await host(t, 1, const HubDirectory());
    await t.tap(find.text('创建星圈'));
    await t.pumpAndSettle();
    expect(find.text('星圈头像（选填）'), findsOneWidget);
    expect(find.text('落樱'), findsOneWidget);
    expect(find.text('熔岩'), findsOneWidget);
    expect(find.text('碧海'), findsOneWidget);
    expect(find.text('鎏金'), findsOneWidget);
    await t.tap(find.text('落樱'));
    await t.pumpAndSettle();
    if (capture) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('/tmp/182-hub-creator.png'),
      );
    }
    await t.enterText(find.byType(TextFormField).first, '樱花摄影社');
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.widgetWithText(FilledButton, '创建星圈'),
      160,
      scrollable: find.byType(Scrollable).first,
    );
    await t.ensureVisible(find.widgetWithText(FilledButton, '创建星圈'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, '创建星圈'));
    await t.pumpAndSettle();
    final b = calls.singleWhere((x) => x['kind'] == 'create');
    expect(b['name'], '樱花摄影社');
    expect(b['cover'], 4);
    expect(b.containsKey('avatar'), isFalse);
    expect(t.takeException(), isNull);
  });

  testWidgets('方案A 星广场沉浸式独立搜索页支持热议话题、热门星圈、历史记录与多维度检索', (t) async {
    final base = squareRequestOverride!;
    squareRequestOverride = (b) async {
      final r = await base(b);
      if (b['op'] == 'directory') {
        r['topics'] = [
          {'tag': '今日份绝美晚霞', 'authors': 128, 'score': 900},
          {'tag': '弹幕射手冲榜配置', 'authors': 94, 'score': 700},
          {'tag': '我的星广场新装扮', 'authors': 67, 'score': 500},
        ];
        r['rows'] = [
          {
            'id': 201,
            'name': '战绩研究所',
            'category': '游戏',
            'members': 342,
            'activity': 980,
            'cover': 2,
          },
          {
            'id': 202,
            'name': '光影收藏家',
            'category': '摄影',
            'members': 219,
            'activity': 820,
            'cover': 4,
          },
        ];
      }
      if (b['op'] == 'people' && b['kind'] == 'search') {
        r['rows'] = [
          {
            'user': 'u2',
            'name': '星海摄影师',
            'avatar': '',
            'level': 4,
            'palette': 1,
          },
        ];
      }
      return r;
    };
    await host(t, 1, const SquarePage());
    await t.tap(find.byTooltip('搜索'));
    await t.pumpAndSettle();
    expect(find.text('搜索星广场'), findsNothing);
    expect(find.text('广场热议话题'), findsOneWidget);
    expect(find.text('探索热门星圈'), findsOneWidget);
    expect(find.text('# 今日份绝美晚霞'), findsOneWidget);
    expect(find.text('战绩研究所'), findsOneWidget);
    if (capture) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('/tmp/183-square-search.png'),
      );
    }

    await t.enterText(find.byType(TextField).first, '星海');
    await t.tap(find.text('搜索'));
    await t.pumpAndSettle();
    expect(find.text('相关作者'), findsOneWidget);
    expect(find.text('星海摄影师'), findsOneWidget);
    expect(find.text('相关星圈'), findsOneWidget);
    expect(find.text('相关帖子'), findsOneWidget);

    await t.tap(find.byTooltip('清空输入'));
    await t.pumpAndSettle();
    expect(find.text('最近搜索'), findsOneWidget);
    expect(find.text('星海'), findsOneWidget);

    // Narrow 320px + 1.35x text scale + dark suite 4
    t.view.physicalSize = const Size(320, 680);
    t.view.devicePixelRatio = 1;
    await t.pumpWidget(const SizedBox.shrink());
    await host(
      t,
      4,
      const MediaQuery(
        data: MediaQueryData(
          size: Size(320, 680),
          textScaler: TextScaler.linear(1.35),
        ),
        child: SquarePage(),
      ),
    );
    await t.tap(find.byTooltip('搜索'));
    await t.pumpAndSettle();
    expect(find.text('广场热议话题'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('方案B 通顶全幅作者主页、双分栏装扮工坊与点击空白收起键盘修复', (t) async {
    final base = squareRequestOverride!;
    squareRequestOverride = (b) async {
      final r = await base(b);
      if (b['op'] == 'people') {
        r['author'] = {
          ...author,
          'user': 'alice',
          'name': '叶翔',
          'level': 2,
          'xp': 23,
          'fans': 48,
          'following': 12,
          'posts': 16,
          'likes': 236,
          'bio': '记录星海日常与灵感瞬间',
          'palette': 7,
          'frame': 7,
          'cover': 1,
        };
      }
      return r;
    };

    await host(
      t,
      7,
      const MediaQuery(
        data: MediaQueryData(
          size: Size(390, 844),
          padding: EdgeInsets.only(top: 59),
          viewPadding: EdgeInsets.only(top: 59),
        ),
        child: SquarePage(title: '我的主页', user: 'alice', channel: 'author'),
      ),
    );
    expect(find.text('装扮主页'), findsOneWidget);
    // Top-right dress-up button must sit strictly below the iPhone Dynamic Island/status bar (59px).
    expect(t.getTopLeft(find.text('装扮主页')).dy, greaterThanOrEqualTo(68));
    expect(find.text('全部帖子 · 16'), findsOneWidget);
    if (capture) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('/tmp/184-profile-b.png'),
      );
    }

    await t.tap(find.text('装扮主页'));
    await t.pumpAndSettle();
    expect(find.text('吸顶实时预览'), findsOneWidget);
    expect(find.text('封面与特效'), findsOneWidget);
    expect(find.text('简介与成长'), findsOneWidget);
    expect(find.text('重置'), findsOneWidget);
    expect(find.text('保存主页'), findsOneWidget);
    if (capture) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('/tmp/184-dress-b.png'),
      );
    }

    // Switch to Bio & Growth tab, focus bio field, then tap blank space to verify keyboard dismiss
    await t.tap(find.text('简介与成长'));
    await t.pumpAndSettle();
    await t.tap(find.byType(TextFormField));
    await t.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.hasPrimaryFocus, isTrue);

    // Tap on the pinned preview area outside TextFormField -> focus must unfocus!
    await t.tap(find.text('吸顶实时预览'));
    await t.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.context?.widget, isNot(isA<EditableText>()));

    // Verify reset restores cover & bio cleanly
    await t.enterText(find.byType(TextFormField), '临时修改');
    await t.pumpAndSettle();
    await t.tap(find.text('重置'));
    await t.pumpAndSettle();
    expect(find.text('记录星海日常与灵感瞬间'), findsAtLeastNWidgets(1));

    // Narrow 320px + 1.35x scale on dark suite 4
    t.view.physicalSize = const Size(320, 680);
    t.view.devicePixelRatio = 1;
    addTearDown(() {
      t.view.resetPhysicalSize();
      t.view.resetDevicePixelRatio();
    });
    await t.pumpWidget(const SizedBox.shrink());
    await host(
      t,
      4,
      const MediaQuery(
        data: MediaQueryData(
          size: Size(320, 680),
          textScaler: TextScaler.linear(1.35),
        ),
        child: SquarePage(title: '我的主页', user: 'alice', channel: 'author'),
      ),
    );
    expect(find.text('装扮主页'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('短评论下拉与切换排序重新请求，兼容旧账号字段和新版昵称', (t) async {
    final base = squareRequestOverride!;
    var requests = 0;
    squareRequestOverride = (b) async {
      final r = await base(b);
      if (b['op'] == 'detail') {
        requests++;
        r['item'] = {...post, 'body': '测试', 'options': [], 'tags': []};
        r['rows'] = [
          {
            'id': 9,
            'reply': 8,
            'floor': 2,
            if (requests == 1) 'to': '12345678901' else 'toName': '小雨',
            'body': '收到',
            'author': author,
            'stamp': 1798792500000,
            'likes': 0,
            'liked': '',
            'pinned': false,
          },
        ];
      }
      return r;
    };
    await host(t, 1, const SquarePage());
    await t.tap(find.textContaining('沿着海岸线').first);
    await t.pumpAndSettle();
    expect(find.textContaining('12345678901'), findsNothing);
    expect(find.textContaining('回复 @用户'), findsOneWidget);
    await t.drag(find.byType(ListView).first, const Offset(0, 400));
    await t.pumpAndSettle();
    expect(requests, 2);
    expect(find.textContaining('回复 @小雨'), findsOneWidget);
    await t.tap(find.text('热门').last);
    await t.pumpAndSettle();
    expect(requests, 3);
  });

  testWidgets('方案A 评论选项采用卡片抽屉样式且禁止举报自己的评论', (t) async {
    final base = squareRequestOverride!;
    squareRequestOverride = (b) async {
      final r = await base(b);
      if (b['op'] == 'detail') {
        r['item'] = {
          ...post,
          'author': {...author, 'user': 'alice', 'name': '叶翔'},
        };
        r['rows'] = [
          {
            'id': 502,
            'floor': 2,
            'body': '这是我自己发的评论',
            'stamp': 1798792700000,
            'likes': 5,
            'liked': '',
            'pinned': false,
            'author': {...author, 'user': 'alice', 'name': '叶翔'},
          },
          {
            'id': 501,
            'floor': 1,
            'body': '这是别人的评论',
            'stamp': 1798792500000,
            'likes': 1,
            'liked': '',
            'pinned': false,
            'author': {...author, 'user': 'bob', 'name': '张威'},
          },
        ];
      }
      return r;
    };

    await host(t, 1, const SquarePage());
    await t.tap(find.textContaining('沿着海岸线').first);
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.text('这是我自己发的评论'),
      160,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    final triggers = find.byTooltip('评论选项');
    expect(triggers, findsAtLeastNWidgets(1));

    // 1. Own comment -> must NOT show 举报评论!
    await t.tap(triggers.first);
    await t.pumpAndSettle();
    expect(find.text('评论选项'), findsOneWidget);
    expect(find.text('记录阅读位置'), findsOneWidget);
    expect(find.text('复制评论'), findsOneWidget);
    expect(find.text('置顶'), findsOneWidget);
    expect(find.text('删除评论'), findsOneWidget);
    expect(find.text('举报评论'), findsNothing);
    await t.tap(find.byIcon(Icons.close_rounded).last);
    await t.pumpAndSettle();

    // 2. Other user's comment -> shows 举报评论 + 删除评论 + tactile top tiles
    await t.scrollUntilVisible(
      find.text('这是别人的评论'),
      160,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('评论选项').last);
    await t.pumpAndSettle();
    expect(find.text('评论选项'), findsOneWidget);
    expect(find.text('记录阅读位置'), findsOneWidget);
    expect(find.text('复制评论'), findsOneWidget);
    expect(find.text('置顶'), findsOneWidget);
    expect(find.text('举报评论'), findsOneWidget);
    expect(find.text('删除评论'), findsOneWidget);
    if (capture) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('/tmp/188-comment-options.png'),
      );
    }
    expect(t.takeException(), isNull);
  });

  testWidgets('方案B 浮雕徽章居中星卡弹窗支持举报快捷标签、圆角输入槽与危险确认', (t) async {
    await host(t, 1, const SquarePage());
    await t.tap(find.byTooltip('帖子选项').first);
    await t.pumpAndSettle();
    await t.tap(find.text('举报帖子'));
    await t.pumpAndSettle();

    expect(find.text('举报'), findsOneWidget);
    expect(find.text('广告引流'), findsOneWidget);
    expect(find.text('不友善言论'), findsOneWidget);
    expect(find.text('违规内容'), findsOneWidget);
    expect(find.text('不实信息'), findsOneWidget);
    expect(find.text('0 / 100'), findsOneWidget);

    await t.tap(find.text('广告引流'));
    await t.pumpAndSettle();
    expect(find.text('4 / 100'), findsOneWidget);
    if (capture) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('/tmp/193-prompt-b.png'),
      );
    }

    await t.tap(find.text('确认'));
    await t.pumpAndSettle();
    expect(
      calls.any((q) => q['op'] == 'report' && q['reason'] == '广告引流'),
      isTrue,
    );

    // Narrow 320px + 1.35x scale + dark suite 4 danger confirm
    t.view.physicalSize = const Size(320, 680);
    t.view.devicePixelRatio = 1;
    addTearDown(() {
      t.view.resetPhysicalSize();
      t.view.resetDevicePixelRatio();
    });
    await t.pumpWidget(const SizedBox.shrink());
    await host(
      t,
      4,
      const MediaQuery(
        data: MediaQueryData(
          size: Size(320, 680),
          textScaler: TextScaler.linear(1.35),
        ),
        child: SquarePage(),
      ),
    );
    await t.tap(find.byTooltip('帖子选项').first);
    await t.pumpAndSettle();
    await t.tap(find.text('屏蔽作者'));
    await t.pumpAndSettle();
    expect(find.text('屏蔽后将取消双方的关注，继续吗？'), findsOneWidget);
    expect(find.text('操作后将立即生效，请确认是否继续'), findsOneWidget);
    await t.tap(find.text('取消'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  testWidgets('星广场全量质感升级：评论抽屉、表情回应、投票实时预览、打赏与偏好设置', (t) async {
    final base = squareRequestOverride!;
    squareRequestOverride = (b) async {
      final r = await base(b);
      if (b['op'] == 'tipInfo') {
        r.addAll({
          'balance': 300,
          'enabled': true,
          'cap': 2000,
          'gifts': [
            for (final e in {
              '鲜花': 1,
              '咖啡': 6,
              '钻石': 18,
              '火箭': 66,
              '星球': 188,
              '皇冠': 520,
            }.entries)
              {'name': e.key, 'price': e.value},
          ],
        });
      }
      return r;
    };
    await host(t, 1, const SquarePage());

    // 1. Open Post Detail -> Comment Composer Sheet
    await t.tap(find.textContaining('沿着海岸线').first);
    await t.pumpAndSettle();
    await t.tap(find.text('写下你的评论'));
    await t.pumpAndSettle();
    expect(find.text('写评论'), findsOneWidget);
    expect(find.text('0 / 400'), findsOneWidget);
    await t.enterText(find.byType(TextField).last, '这个质感升级太棒了');
    await t.pumpAndSettle();
    expect(find.text('9 / 400'), findsOneWidget);
    if (capture) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('/tmp/194-comment-sheet.png'),
      );
    }
    await t.tap(find.byIcon(Icons.close_rounded).last);
    await t.pumpAndSettle();

    // 2. Tipping Drawer Showcase (from post detail card)
    await t.ensureVisible(find.text('打赏').first);
    await t.pumpAndSettle();
    await t.tap(find.text('打赏').first);
    await t.pumpAndSettle();
    expect(find.text('心意星贝将全额送达作者'), findsOneWidget);
    expect(find.textContaining('余额 300 星贝'), findsOneWidget);
    await t.tap(find.textContaining('咖啡'));
    await t.pumpAndSettle();
    expect(find.text('确认送出 6 星贝'), findsOneWidget);
    if (capture) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('/tmp/194-tip-sheet.png'),
      );
    }
    await t.tap(find.byIcon(Icons.close_rounded).last);
    await t.pumpAndSettle();

    // 3. Composer Poll Editor with Live Option Preview Chips
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.text('发帖'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('投票'));
    await t.pumpAndSettle();
    expect(find.text('发起投票'), findsOneWidget);
    expect(find.text('0 / 10 项'), findsOneWidget);
    await t.enterText(
      find.byWidgetPredicate(
        (w) =>
            w is TextField &&
            w.decoration?.hintText == '每行一个选项，最多 10 项',
      ),
      '海风晨跑\n山顶日落',
    );
    await t.pumpAndSettle();
    expect(find.text('2 / 10 项'), findsOneWidget);
    expect(find.text('海风晨跑'), findsOneWidget);
    expect(find.text('山顶日落'), findsOneWidget);
    if (capture) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('/tmp/194-poll-editor.png'),
      );
    }
    await t.pageBack();
    await t.pumpAndSettle();

    // 4. Preferences (兴趣与隐私) upgraded cards & removable pills
    await t.tap(find.byTooltip('我的广场'));
    await t.pumpAndSettle();
    await t.tap(find.text('兴趣与隐私'));
    await t.pumpAndSettle();
    expect(find.text('你想多看些什么？'), findsOneWidget);
    expect(find.text('同城浏览'), findsOneWidget);
    expect(find.text('限制陌生人互动'), findsOneWidget);
    expect(find.text('已关注话题'), findsOneWidget);
    expect(find.text('重置推荐兴趣'), findsOneWidget);
    if (capture) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('/tmp/194-prefs.png'),
      );
    }
    expect(t.takeException(), isNull);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_base/app/theme/app_theme.dart';
import 'package:flutter_base/features/chat_effects/domain/chat_effect_sticker.dart';
import 'package:flutter_base/features/drive/drive.dart' show driveOverride;
import 'package:flutter_base/features/points/points_api.dart';
import 'package:flutter_base/features/star_shop/purchase_history_page.dart';
import 'package:flutter_base/features/star_shop/shop.dart';
import 'package:flutter_base/features/star_shop/shop_page.dart';
import 'package:flutter_base/features/star_shop/skin.dart';
import 'package:flutter_base/features/star_shop/themed_icons.dart';
import 'package:flutter_base/shared/widgets/chat_time_separator.dart';
import 'package:flutter_base/utils/gloabl.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

PointData snapshot() => {
  'catalog': 1,
  'balance': 1000,
  'revision': 0,
  'styles': emptyLook,
  'unlocked': [0, 0, 0],
  'spent': [0, 0, 0],
  'bundles': [588, 688, 628],
  'prices': [218, 168, 128, 138, 108],
  'orders': <PointData>[],
};
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    GlobalUtil().userName = 'tester';
    Wardrobe.clear();
  });
  test('星贝按实际支付抵扣，封顶后不再收费', () {
    final data = snapshot()
      ..['unlocked'] = [7, 4, 31]
      ..['spent'] = [514, 128, 628];
    final shop = ShopSnapshot(data);
    expect(shop.due(1, 3), 74);
    expect(shop.missingCost([1, 1, 1, 1, 1]), 74);
    expect(shop.missingCost([2, 1, 2, 1, 1]), 292);
    expect(shop.due(2, -1), 560);
    expect(shop.due(2, 2), 0);
    expect(shop.due(3, -1), 0);
    expect(shop.canWear([1, 1, 2, 3, 0]), isTrue);
    expect(shop.canWear([2, 1, 2, 3, 0]), isFalse);
    expect(
      () => ShopSnapshot(data..['styles'] = [2, 0, 0, 0, 0]),
      throwsA(isA<PointsError>()),
    );
  });
  test('只接受当前账号的最新搭配，清理会话后还原', () {
    final data = snapshot()
      ..['unlocked'] = [31, 0, 0]
      ..['spent'] = [588, 0, 0]
      ..['styles'] = [1, 1, 1, 1, 1]
      ..['revision'] = 1;
    Wardrobe.accept('other', ShopSnapshot(data));
    expect(Wardrobe.applied.value, emptyLook);
    Wardrobe.accept('tester', ShopSnapshot(data));
    Wardrobe.accept('tester', ShopSnapshot(snapshot()));
    expect(Wardrobe.applied.value.first, 1);
    Wardrobe.clear();
    expect(Wardrobe.applied.value, emptyLook);
  });
  testWidgets('点击预览和取消均不扣款，确认后只买一次，另行应用', (t) async {
    final data = snapshot();
    int bought = 0, wear = 0;
    Future<PointData> api(PointData q) async {
      expect(q['account'], 'tester');
      if (q['op'] == 'buyStyle') {
        expect(q['suite'], 1);
        expect(q['part'], 0);
        expect(q['amount'], 588);
        expect(q['key'], matches(RegExp(r'^[0-9a-f]{32}$')));
        bought++;
        data['balance'] = 412;
        data['unlocked'] = [31, 0, 0];
        data['spent'] = [588, 0, 0];
      }
      if (q['op'] == 'wearStyle') {
        expect(q['revision'], 0);
        wear++;
        data['styles'] = q['styles'];
        data['revision'] = 1;
      }
      return data;
    }

    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: StarShopPage(api: api),
      ),
    );
    await t.pumpAndSettle();
    Future<void> tap(String title) async {
      final f = find.text(title).first;
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pumpAndSettle();
    }

    await tap('试用套装');
    await tap('588 枚星贝 · 购买');
    expect(bought, 0);
    await tap('取消');
    expect(bought, 0);
    await tap('查看未购');
    await tap('海盐珍珠');
    await tap('取消');
    await tap('挑选整套');
    await tap('试用套装');
    await tap('588 枚星贝 · 购买');
    await tap('确认支付 588 枚');
    expect(bought, 1);
    expect(wear, 0);
    await tap('应用');
    expect(wear, 1);
    expect(Wardrobe.applied.value, [1, 1, 1, 1, 1]);
    await tap('逛商城');
    await tap('试用套装');
    await tap('前往搭配');
    expect(bought, 1);
  });
  testWidgets('窄屏大字、深色、单件和保存试搭', (t) async {
    t.view.physicalSize = const Size(320, 650);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        theme: const ShopSkin([2, 2, 2, 2, 2]).apply(AppTheme.dark),
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(
            c,
          ).copyWith(textScaler: const TextScaler.linear(1.35)),
          child: child!,
        ),
        home: StarShopPage(api: (q) async => snapshot()),
      ),
    );
    await t.pumpAndSettle();
    Future<void> tap(String title) async {
      final f = find.text(title).first;
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pumpAndSettle();
    }

    await tap('单件装扮');
    await tap('海盐珍珠');
    await tap('128 枚星贝 · 购买');
    await tap('取消');
    await tap('保存试搭');
    await tap('聊天气泡');
    await tap('丝带物语');
    await tap('预览');
    expect(find.byType(StyledBubble), findsWidgets);
    expect(t.takeException(), isNull);
  });
  for (final insufficient in [true, false]) {
    testWidgets(insufficient ? '余额不足不能确认支付' : '扣款后响应丢失只核对权益，不重复提交', (t) async {
      final data = snapshot();
      if (insufficient) data['balance'] = 587;
      var writes = 0;
      Future<PointData> api(PointData body) async {
        if (body['op'] == 'buyStyle') {
          writes++;
          data['unlocked'] = [31, 0, 0];
          data['spent'] = [588, 0, 0];
          data['balance'] = 412;
          throw Exception('lost response');
        }
        return data;
      }

      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: StarShopPage(api: api),
        ),
      );
      await t.pumpAndSettle();
      for (final title in ['试用套装', '588 枚星贝 · 购买', '确认支付 588 枚']) {
        final button = find.text(title).first;
        await t.ensureVisible(button);
        await t.pumpAndSettle();
        await t.tap(button);
        await t.pumpAndSettle();
      }
      if (insufficient) {
        expect(writes, 0);
        expect(find.text('星贝不足'), findsOneWidget);
      } else {
        expect(writes, 1);
        expect(find.text('应用'), findsOneWidget);
        expect(find.textContaining('已核实拥有'), findsOneWidget);
        expect(Wardrobe.applied.value, emptyLook);
      }
      await t.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('商城入口仅展示星贝商城，综合商城支持多品类频道与全套装特效渲染', (t) async {
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: ShopEntrances()),
      ),
    );
    expect(find.text('星贝商城'), findsOneWidget);
    expect(find.text('我的装扮'), findsNothing);

    await t.pumpWidget(
      MaterialApp(
        theme: const ShopSkin([1, 1, 1, 1, 1]).apply(AppTheme.light),
        home: StarShopPage(api: (q) async => snapshot()),
      ),
    );
    await t.pumpAndSettle();

    expect(find.text('精选'), findsOneWidget);
    expect(find.text('主题套装'), findsWidgets);
    expect(find.text('单件装扮'), findsOneWidget);
    expect(find.text('特效表情'), findsWidgets);
    expect(find.text('趣味道具'), findsWidgets);
    expect(find.text('游戏特权'), findsOneWidget);

    await t.tap(find.text('特效表情').first);
    await t.pumpAndSettle();
    expect(find.textContaining('全屏聊天特效表情'), findsOneWidget);
    expect(find.text('史诗浪漫 5 枚礼盒'), findsOneWidget);
    expect(find.text('金龙腾云'), findsOneWidget);

    await t.tap(find.text('趣味道具').first);
    await t.pumpAndSettle();
    expect(find.textContaining('筹备中'), findsWidgets);

    for (final s in [1, 2, 3]) {
      await t.pumpWidget(
        MaterialApp(
          theme: ShopSkin(List.filled(5, s)).apply(
            s == 2 ? AppTheme.dark : AppTheme.light,
          ),
          home: Scaffold(
            body: Stack(
              children: [
                ShopSuiteAmbientLayer(suite: s, animateInTests: false),
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DressedAvatar(
                        style: s,
                        child: const CircleAvatar(radius: 20),
                      ),
                      const SizedBox(height: 12),
                      StyledBubble(style: s, child: const Text('套装测试')),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await t.pump();
      expect(t.takeException(), isNull);
    }
  });

  testWidgets('默认主题保留原版图标，7套主题渲染全部 21 枚专属矢量图标与沉浸频道标签无异常', (t) async {
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: Column(
            children: [
              ShopThemedIcon(
                kind: ShopThemedIconKind.shop,
                fallback: Icons.storefront_rounded,
              ),
              ChatTimeSeparator(label: '19:10'),
            ],
          ),
        ),
      ),
    );
    expect(find.byIcon(Icons.storefront_rounded), findsOneWidget);
    expect(find.text('19:10'), findsOneWidget);

    expect(ShopThemedIconKind.values.length, 21);
    expect(ShopSkin.suiteSpec(4).distancePrefix, '轨道信号');
    expect(ShopSkin.suiteSpec(4).timeChannelTag, '轨道同步频道');

    for (final s in [1, 2, 3, 4, 5, 6, 7]) {
      final spec = ShopSkin.suiteSpec(s);
      expect(spec.distancePrefix, isNotEmpty);
      expect(spec.timeChannelTag, isNotEmpty);
      await t.pumpWidget(
        MaterialApp(
          theme: ShopSkin(List.filled(5, s)).apply(
            isDarkLockedSuite(s) ? AppTheme.dark : AppTheme.light,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  const ChatTimeSeparator(label: '19:10'),
                  Wrap(
                    children: [
                      for (final kind in ShopThemedIconKind.values)
                        ShopThemedIcon(
                          kind: kind,
                          fallback: Icons.circle_outlined,
                          size: 24,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('19:10 · ${spec.timeChannelTag}'), findsOneWidget);
      expect(find.byIcon(Icons.circle_outlined), findsNothing);
      expect(
        find.descendant(
          of: find.byType(ShopThemedIcon),
          matching: find.byType(CustomPaint),
        ),
        findsNWidgets(ShopThemedIconKind.values.length),
      );
      expect(t.takeException(), isNull);
    }
  });

  testWidgets('支持 7 套主题完整渲染（含夏森幽语与初夏绮梦）且兼容旧版服务端', (t) async {
    // 兼容旧版仅返回 3 套的服务端数据，客户端依然可完整浏览与试穿 4..7 套
    final legacyShop = ShopSnapshot(snapshot());
    expect(legacyShop.serverSuiteCount, 3);
    expect(legacyShop.isAvailableOnServer(3), isTrue);
    expect(legacyShop.isAvailableOnServer(4), isFalse);
    expect(legacyShop.due(4, -1), 728);
    expect(legacyShop.due(5, -1), 698);
    expect(legacyShop.due(6, -1), 658);
    expect(legacyShop.due(7, -1), 688);

    // 新版 7 套服务端完整支持购买与穿戴
    final data7 = snapshot()
      ..['unlocked'] = [0, 0, 0, 31, 0, 31, 31]
      ..['spent'] = [0, 0, 0, 728, 0, 658, 688]
      ..['bundles'] = [588, 688, 628, 728, 698, 658, 688]
      ..['styles'] = [6, 6, 6, 6, 6];
    final shop7 = ShopSnapshot(data7);
    expect(shop7.serverSuiteCount, 7);
    expect(shop7.owns(4, -1), isTrue);
    expect(shop7.owns(6, -1), isTrue);
    expect(shop7.owns(7, -1), isTrue);
    expect(shop7.due(6, -1), 0);
    expect(shop7.due(7, -1), 0);
    expect(shop7.due(5, -1), 698);
    expect(shop7.canWear([6, 6, 6, 6, 6]), isTrue);
    expect(shop7.canWear([7, 7, 7, 7, 7]), isTrue);
    expect(ShopSkin.suiteSpec(6).ambientMotif, ShopAmbientMotif.summerForest);
    expect(ShopSkin.suiteSpec(6).iconPack, 6);
    expect(ShopSkin.suiteSpec(7).ambientMotif, ShopAmbientMotif.youthfulPrism);
    expect(ShopSkin.suiteSpec(7).iconPack, 7);

    await t.pumpWidget(
      MaterialApp(
        theme: const ShopSkin([6, 6, 6, 6, 6]).apply(AppTheme.light),
        home: StarShopPage(api: (q) async => data7),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('苍穹跃迁'), findsWidgets);
    expect(find.text('星海晨曦'), findsWidgets);
    expect(find.text('夏森幽语'), findsWidgets);
    expect(find.text('初夏绮梦'), findsWidgets);

    for (final s in [4, 5, 6, 7]) {
      await t.pumpWidget(
        MaterialApp(
          theme: ShopSkin(List.filled(5, s)).apply(
            isDarkLockedSuite(s) ? AppTheme.dark : AppTheme.light,
          ),
          home: Scaffold(
            body: Stack(
              children: [
                ShopSuiteAmbientLayer(suite: s, animateInTests: false),
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DressedAvatar(
                        style: s,
                        child: const CircleAvatar(radius: 20),
                      ),
                      const SizedBox(height: 12),
                      StyledBubble(style: s, child: Text(suiteNames[s])),
                      const SizedBox(height: 8),
                      Charm(s, size: 22),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    }
  });

  testWidgets('支持服务端动态下发第 8 套全新云端主题（免发版热加载与穿戴）', (t) async {
    final dynamicPayload = <String, dynamic>{
      'catalog': 1,
      'balance': 2000,
      'revision': 2,
      'styles': [8, 8, 8, 8, 8],
      'prices': [218, 168, 128, 138, 108],
      'orders': <PointData>[],
      'suites': [
        {
          'id': 1,
          'name': '浅海鲸歌',
          'tagline': '潮汐青',
          'badge': '首发',
          'bundlePrice': 588,
          'piecePrices': [218, 168, 128, 138, 108],
          'pieceNames': ['潮汐青', '浅海鲸歌', '海盐珍珠', '贝壳花冠', '水珠飞溅'],
          'wallpaperUrl': 'asset:bg0',
          'status': 1,
          'sortOrder': 10,
          'unlocked': 0,
          'spent': 0,
          'theme': <String, dynamic>{},
        },
        {
          'id': 8,
          'name': '竹林水墨',
          'tagline': '青竹细雨 · 东方禅意',
          'badge': '云端热上新',
          'bundlePrice': 768,
          'piecePrices': [228, 188, 138, 148, 118],
          'pieceNames': ['青竹墨', '竹林烟雨', '青瓷气泡', '竹叶玉环', '竹叶飘落'],
          'wallpaperUrl': 'asset:bg0',
          'status': 1,
          'sortOrder': 5,
          'unlocked': 31,
          'spent': 768,
          'theme': {
            'darkLocked': false,
            'accentLight': '#15803D',
            'accentDark': '#4ADE80',
            'accentEndLight': '#059669',
            'highlight': '#86EFAC',
            'lightBg': '#ECFDF3',
            'darkBg': '#0A1C12',
            'deep': '#103421',
            'motif': 'summerForest',
            'iconPack': 6,
          },
        },
      ],
    };

    final dynShop = ShopSnapshot(dynamicPayload);
    expect(dynShop.owns(8, -1), isTrue);
    expect(ShopCatalog.nameOf(8), '竹林水墨');
    expect(ShopCatalog.pieceNameOf(8, 2), '青瓷气泡');
    expect(ShopSkin.suiteSpec(8).accentLight, const Color(0xFF15803D));
    expect(ShopSkin.suiteSpec(8).ambientMotif, ShopAmbientMotif.summerForest);
    expect(ShopSkin.suiteSpec(8).iconPack, 6);

    await t.pumpWidget(
      MaterialApp(
        theme: const ShopSkin([8, 8, 8, 8, 8]).apply(AppTheme.light),
        home: StarShopPage(api: (q) async => dynamicPayload),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('竹林水墨'), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('购买记录作为独立主题页面打开，展示商品缩略图、消费概览与分类筛选', (t) async {
    t.view.physicalSize = const Size(360, 760);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);

    final nowMs = DateTime(2026, 12, 27, 20, 30).millisecondsSinceEpoch;
    final data = snapshot()
      ..['balance'] = 412
      ..['unlocked'] = [31, 4, 8]
      ..['spent'] = [588, 128, 138]
      ..['orders'] = <PointData>[
        {
          'id': 1001,
          'suite': 1,
          'part': 0,
          'at': nowMs,
          'amount': 588,
          'note': '浅海鲸歌 · 完整套装',
          'after': 412,
        },
        {
          'id': 1002,
          'suite': 2,
          'part': 3,
          'at': nowMs - 60000,
          'amount': 128,
          'note': '星环漫游 · 聊天气泡',
          'after': 1000,
        },
        {
          'id': 1003,
          'suite': 3,
          'part': 4,
          'at': nowMs - 120000,
          'amount': 138,
          'note': '樱糖云梦 · 头像框',
          'after': 1128,
        },
      ];

    await t.pumpWidget(
      MaterialApp(
        theme: const ShopSkin([4, 4, 4, 4, 4]).apply(AppTheme.dark),
        home: StarShopPage(api: (q) async => data),
      ),
    );
    await t.pumpAndSettle();

    await t.tap(find.text('购买记录'));
    await t.pumpAndSettle();

    // Opened as a standalone full-screen page, not a bottom sheet
    expect(find.byType(StarShopHistoryPage), findsOneWidget);
    expect(find.text('商城累计消费'), findsOneWidget);
    expect(find.text('共 3 笔订单'), findsOneWidget);
    expect(find.text('浅海鲸歌 · 完整套装'), findsOneWidget);
    expect(find.text('星环漫游 · 聊天气泡'), findsOneWidget);
    expect(find.text('樱糖云梦 · 头像框'), findsOneWidget);

    // Every item displays its bespoke thumbnail preview
    expect(find.byKey(const ValueKey('order_thumb_1_0')), findsOneWidget);
    expect(find.byKey(const ValueKey('order_thumb_2_3')), findsOneWidget);
    expect(find.byKey(const ValueKey('order_thumb_3_4')), findsOneWidget);

    // Filter chips work accurately
    await t.tap(find.text('完整套装 (1)'));
    await t.pumpAndSettle();
    expect(find.text('浅海鲸歌 · 完整套装'), findsOneWidget);
    expect(find.text('星环漫游 · 聊天气泡'), findsNothing);

    await t.tap(find.text('单件装扮 (2)'));
    await t.pumpAndSettle();
    expect(find.text('浅海鲸歌 · 完整套装'), findsNothing);
    expect(find.text('星环漫游 · 聊天气泡'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('商城特效表情支持免费试看、星贝购买解锁与购买记录展示', (t) async {
    Wardrobe.clear();
    GlobalUtil().userName = 'alice';
    var balance = 500;
    final owned = <String>{};
    final fxOrders = <PointData>[];

    PointData buildShop() => {
      ...snapshot(),
      'balance': balance,
      'ownedEffects': owned.toList(),
      'effects': [
        for (var i = 0; i < ChatEffectSticker.mallStickers.length; i++)
          {
            'id': ChatEffectSticker.mallStickers[i].id,
            'title': ChatEffectSticker.mallStickers[i].title,
            'subtitle': ChatEffectSticker.mallStickers[i].subtitle,
            'badge': ChatEffectSticker.mallStickers[i].badge,
            'category': ChatEffectSticker.mallStickers[i].category,
            'price': ChatEffectSticker.mallStickers[i].defaultPrice,
            'status': 1,
            'sortOrder': (i + 1) * 10,
            'owned': owned.contains(ChatEffectSticker.mallStickers[i].id),
          },
      ],
      'effectBundles': [
        {
          'id': 'bundle:epic',
          'group': 'epic',
          'title': '史诗浪漫 5 枚礼盒',
          'price': 498,
          'regularPrice': 640,
          'spent': owned.contains('dragon') ? 168 : 0,
          'due': owned.contains('dragon') ? 330 : 498,
          'ownedCount': owned.contains('dragon') ? 1 : 0,
          'totalCount': 5,
        },
      ],
      'effectOrders': fxOrders,
    };

    Future<PointData> api(PointData q) async {
      if (q['op'] == 'buyEffect') {
        final id = q['effectId'] as String;
        final amt = q['amount'] as int;
        balance -= amt;
        owned.add(id);
        fxOrders.insert(0, {
          'id': '8801',
          'kind': 'effect',
          'effectId': id,
          'bundleGroup': '',
          'grantedIds': id,
          'at': 1798500000000,
          'amount': amt,
          'note': '特效表情 · 金龙腾云',
          'after': balance,
        });
      }
      return buildShop();
    }

    await t.pumpWidget(
      MaterialApp(
        theme: const ShopSkin([0, 0, 0, 0, 0]).apply(AppTheme.light),
        home: StarShopPage(
          initialChannel: StarShopChannel.effects,
          api: api,
        ),
      ),
    );
    await t.pumpAndSettle();

    expect(find.byKey(const ValueKey('mall_effect_card_dragon')), findsOneWidget);
    expect(Wardrobe.ownsEffect(ChatEffectSticker.dragon), isFalse);

    // 1. Free full-screen preview right inside Star Shop
    await t.ensureVisible(find.byKey(const ValueKey('mall_effect_preview_dragon')));
    await t.tap(find.byKey(const ValueKey('mall_effect_preview_dragon')));
    await t.pump();
    expect(find.byKey(const ValueKey('chat_effect_canvas_dragon')), findsOneWidget);
    await t.pumpAndSettle();

    // 2. Purchase 'dragon' for 168 Star Shells
    await t.ensureVisible(find.byKey(const ValueKey('mall_effect_buy_dragon')));
    await t.tap(find.byKey(const ValueKey('mall_effect_buy_dragon')));
    await t.pumpAndSettle();
    expect(find.text('确认支付 168 枚'), findsOneWidget);
    await t.tap(find.text('确认支付 168 枚'));
    await t.pumpAndSettle();

    expect(balance, 332);
    expect(Wardrobe.ownsEffect(ChatEffectSticker.dragon), isTrue);
    expect(find.text('已拥有'), findsWidgets);

    // 3. Verify effect order renders in Purchase History under 特效表情 filter
    await t.pumpWidget(
      MaterialApp(
        theme: const ShopSkin([0, 0, 0, 0, 0]).apply(AppTheme.light),
        home: StarShopHistoryPage(
          initialShop: ShopSnapshot(buildShop()),
          api: api,
          owner: 'alice',
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('特效表情 (1)'));
    await t.pumpAndSettle();
    expect(find.text('特效表情 · 金龙腾云'), findsOneWidget);
  });

  testWidgets('云盘扩容下架时商城自动隐藏，上架后可在精选与专属频道直接星贝购买', (t) async {
    t.view.physicalSize = const Size(320, 650);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(() => driveOverride = null);

    GlobalUtil().userName = 'tester';
    var balance = 1000;
    var extraGB = 0;
    var buyCalls = 0;
    var listed = false;

    Map<String, dynamic> driveSnapshot() => {
      'code': 100,
      'balance': balance,
      'extraGB': extraGB,
      'maxExtraGB': 200,
      'quota': (5 + extraGB) * 1024 * 1024 * 1024,
      'products': listed
          ? [
              {
                'sku': 1,
                'revision': 2,
                'name': '轻享扩容包',
                'gb': 10,
                'price': 120,
                'listed': true,
              },
              {
                'sku': 2,
                'revision': 1,
                'name': '畅存扩容包',
                'gb': 50,
                'price': 1200,
                'listed': true,
              },
            ]
          : <Map<String, dynamic>>[],
    };

    driveOverride = (req) async {
      final op = req['op'] as String;
      if (op == 'mallCapacityShop') {
        return driveSnapshot();
      }
      if (op == 'mallCapacityBuy') {
        expect(req['sku'], 1);
        expect(req['revision'], 2);
        expect(req['beforeGB'], 0);
        expect(req['request'], matches(RegExp(r'^[0-9a-f]{64}$')));
        buyCalls++;
        balance -= 120;
        extraGB += 10;
        return driveSnapshot();
      }
      return {'code': 400};
    };

    Future<PointData> shopApi(PointData q) async => {
      ...snapshot(),
      'balance': balance,
    };

    // 1. All capacity packs off-shelf -> hidden from Star Shop
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: StarShopPage(api: shopApi),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('mall_tab_storage')), findsNothing);
    expect(find.byKey(const ValueKey('mall_featured_drive_section')), findsNothing);

    // 2. Admin lists capacity packs -> visible in Featured & Storage tab,
    //    and works cleanly on narrow screen + 1.35x text scale
    listed = true;
    await t.pumpWidget(
      MaterialApp(
        theme: const ShopSkin([2, 2, 2, 2, 2]).apply(AppTheme.dark),
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(
            c,
          ).copyWith(textScaler: const TextScaler.linear(1.35)),
          child: child!,
        ),
        home: StarShopPage(
          key: const ValueKey('listed_shop'),
          api: shopApi,
        ),
      ),
    );
    await t.pumpAndSettle();

    expect(find.byKey(const ValueKey('mall_tab_storage')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('mall_featured_drive_section')),
      findsOneWidget,
    );

    // Switch to 云盘扩容 channel tab
    final storageTab = find.byKey(const ValueKey('mall_tab_storage'));
    await t.ensureVisible(storageTab);
    await t.pumpAndSettle();
    await t.tap(storageTab);
    await t.pumpAndSettle();

    expect(find.byKey(const ValueKey('mall_storage_channel')), findsOneWidget);
    expect(find.text('5 GB'), findsOneWidget);
    expect(find.text('轻享扩容包'), findsOneWidget);
    expect(find.text('畅存扩容包'), findsOneWidget);

    // Clicking insufficient pack (1200 > 1000) shows 星贝不足 and blocks purchase
    final priceyBtn = find.byKey(const ValueKey('mall_drive_buy_2'));
    await t.ensureVisible(priceyBtn);
    await t.pumpAndSettle();
    await t.tap(priceyBtn);
    await t.pumpAndSettle();
    expect(find.text('星贝不足'), findsWidgets);
    await t.tap(find.text('取消'));
    await t.pumpAndSettle();
    expect(buyCalls, 0);

    // Buy +10 GB pack (120 Star Shells)
    final buyBtn = find.byKey(const ValueKey('mall_drive_buy_1'));
    await t.ensureVisible(buyBtn);
    await t.pumpAndSettle();
    await t.tap(buyBtn);
    await t.pumpAndSettle();
    expect(find.text('确认购买云盘扩容'), findsOneWidget);
    expect(find.textContaining('5 GB → 15 GB'), findsOneWidget);
    await t.tap(find.text('确认支付 120 枚'));
    await t.pumpAndSettle();

    expect(buyCalls, 1);
    expect(balance, 880);
    expect(extraGB, 10);
    expect(find.text('15 GB'), findsOneWidget);
    expect(find.text('880 枚星贝'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}

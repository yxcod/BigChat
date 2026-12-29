import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_base/app/theme/app_theme.dart';
import 'package:flutter_base/features/points/points_api.dart';
import 'package:flutter_base/features/star_shop/shop.dart';
import 'package:flutter_base/features/star_shop/skin.dart';
import 'package:flutter_base/features/star_shop/theme_pack_manager.dart';
import 'package:flutter_base/features/star_shop/themed_icons.dart';
import 'package:flutter_base/utils/gloabl.dart';
import 'package:flutter_base/utils/storageUtil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Valid 1x1 transparent PNG bytes for local FileImage rendering tests.
final Uint8List _kTinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8/5+hHgAHggJ/PchI7wAAAABJRU5ErkJggg==',
);

void main() {
  late Directory tempRoot;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    GlobalUtil().userName = 'tester';
    Wardrobe.clear();
    tempRoot = await Directory.systemTemp.createTemp('bigchat_theme_packs_');
    ThemePackManager.instance.configureForTest(dirProvider: () async => tempRoot);
  });

  tearDown(() async {
    ThemePackManager.instance.resetForTest();
    Wardrobe.clear();
    if (await tempRoot.exists()) {
      await tempRoot.delete(recursive: true);
    }
  });

  testWidgets('静默下载、SHA-256校验并热安装全新云端主题包（含自定义壁纸/图标/挂件/声明式动效）', (t) async {
    final wallBytes = Uint8List.fromList([..._kTinyPng, 1]);
    final iconBytes = Uint8List.fromList([..._kTinyPng, 2]);
    final charmBytes = Uint8List.fromList([..._kTinyPng, 3]);
    final wallSha = sha256.convert(wallBytes).toString();
    final iconSha = sha256.convert(iconBytes).toString();
    final charmSha = sha256.convert(charmBytes).toString();

    final downloads = <String>[];
    ThemePackManager.instance.configureForTest(
      dirProvider: () async => tempRoot,
      downloader: (packId, relPath, hash) async {
        downloads.add('$packId:$relPath:$hash');
        return switch (relPath) {
          'wallpaper.png' => wallBytes,
          'icons/shop.png' => iconBytes,
          'ornaments/charm.png' => charmBytes,
          _ => throw StateError('unexpected $relPath'),
        };
      },
    );

    final payload = <String, dynamic>{
      'catalog': 1,
      'balance': 3000,
      'revision': 5,
      'styles': [9, 9, 9, 9, 9],
      'prices': [218, 168, 128, 138, 108],
      'orders': <PointData>[],
      'suites': [
        {
          'id': 9,
          'name': '秋枫物语',
          'tagline': '漫山红叶 · 暖阳微风 · 免发版热装',
          'badge': '热装新包',
          'bundlePrice': 668,
          'piecePrices': [218, 168, 128, 138, 108],
          'pieceNames': ['枫叶橙', '秋枫物语', '落叶琥珀', '金枫花冠', '枫叶飞舞'],
          'wallpaperUrl': 'pack://autumn_maple/wallpaper.png',
          'status': 1,
          'sortOrder': 80,
          'unlocked': 31,
          'spent': 668,
          'theme': {
            'darkLocked': false,
            'accentLight': '#C2410C',
            'accentDark': '#FDBA74',
            'accentEndLight': '#EA580C',
            'highlight': '#FDE68A',
            'lightBg': '#FFF7ED',
            'darkBg': '#23120B',
            'deep': '#431407',
            'motif': 'none',
            'iconPack': 6,
            'pack': {
              'id': 'autumn_maple',
              'version': 1,
              'hash': 'abc1234567890def',
              'wallpaper': 'wallpaper.png',
              'icons': {'shop': 'icons/shop.png'},
              'ornaments': {'charm': 'ornaments/charm.png'},
              'files': [
                {'path': 'wallpaper.png', 'size': wallBytes.length, 'sha256': wallSha},
                {'path': 'icons/shop.png', 'size': iconBytes.length, 'sha256': iconSha},
                {'path': 'ornaments/charm.png', 'size': charmBytes.length, 'sha256': charmSha},
              ],
            },
            'fx': {
              'rays': {
                'color1': '#FDE68A',
                'color2': '#FDBA74',
                'opacity': 0.25,
                'count': 2,
                'angle': 'topRight',
              },
              'emitters': [
                {
                  'kind': 'fall',
                  'shape': 'leaf',
                  'count': 8,
                  'colors': ['#EA580C', '#F59E0B', '#FDE68A'],
                  'sizeMin': 5,
                  'sizeMax': 9,
                  'sway': 16,
                  'opacity': 0.65,
                },
                {
                  'kind': 'orbit',
                  'shape': 'heart',
                  'count': 4,
                  'colors': ['#FB7185'],
                  'sizeMin': 4,
                  'sizeMax': 6,
                  'sway': 8,
                  'opacity': 0.5,
                },
              ],
              'tapBurst': {
                'shape': 'leaf',
                'colors': ['#EA580C', '#FDE68A'],
                'count': 8,
              },
              'bubbleGradient': ['#FFF7ED', '#FED7AA'],
            },
          },
        },
      ],
    };

    final ok = await t.runAsync(() async {
      ShopSnapshot(payload);
      final manifest = ThemePackManager.instance.manifestOf(9)!;
      return ThemePackManager.instance.ensureInstalled(manifest);
    });
    expect(ok, isTrue);
    expect(downloads.length, 3);
    expect(
      ThemePackManager.instance.isPackInstalled('autumn_maple', 'abc1234567890def'),
      isTrue,
    );

    // Local FileImage wallpaper & custom bubble gradient take effect immediately
    expect(wallImageProvider(9), isA<FileImage>());
    expect(
      StyledBubble.colorsFor(9),
      const [Color(0xFFFFF7ED), Color(0xFFFED7AA)],
    );

    // Repeat sync does NOT re-download already cached pack
    final okAgain = await t.runAsync(() async {
      final manifest = ThemePackManager.instance.manifestOf(9)!;
      return ThemePackManager.instance.ensureInstalled(manifest);
    });
    expect(okAgain, isTrue);
    expect(downloads.length, 3);

    // Render ambient declarative FX, custom file icon, custom charm, and bubble
    await t.pumpWidget(
      MaterialApp(
        theme: const ShopSkin([9, 9, 9, 9, 9]).apply(AppTheme.light),
        home: Scaffold(
          body: TapSparkles(
            preview: 9,
            child: Stack(
              children: [
                const ShopSuiteAmbientLayer(suite: 9, animateInTests: false),
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: const [
                      ShopThemedIcon(
                        kind: ShopThemedIconKind.shop,
                        fallback: Icons.storefront_rounded,
                        suiteOverride: 9,
                      ),
                      Charm(9, size: 22),
                      StyledBubble(style: 9, child: Text('秋枫热更新测试')),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await t.pump();
    // custom icon + standalone charm + StyledBubble corner charm
    expect(find.byType(Image), findsNWidgets(3));
    expect(t.takeException(), isNull);
  });

  test('校验和被篡改的主题包文件将被拒绝安装', () async {
    final goodBytes = Uint8List.fromList([1, 2, 3, 4]);
    final badBytes = Uint8List.fromList([9, 9, 9, 9]);
    ThemePackManager.instance.configureForTest(
      dirProvider: () async => tempRoot,
      downloader: (_, _, _) async => badBytes,
    );
    final manifest = ThemePackManifest(
      id: 'tampered_pack',
      version: 1,
      hash: '1111222233334444',
      wallpaper: 'wallpaper.webp',
      icons: const {},
      particles: const [],
      ornaments: const {},
      files: [
        ThemePackFile(
          path: 'wallpaper.webp',
          size: goodBytes.length,
          sha256Hex: sha256.convert(goodBytes).toString(),
        ),
      ],
    );
    final ok = await ThemePackManager.instance.ensureInstalled(manifest);
    expect(ok, isFalse);
    expect(ThemePackManager.instance.isPackInstalled('tampered_pack', '1111222233334444'), isFalse);
  });

  testWidgets('冷启动零闪烁：无网络前即可从本地缓存立即恢复用户套装、云端目录与已安装主题包', (t) async {
    await t.runAsync(() => StorageUtil.init());

    final wallBytes = Uint8List.fromList([..._kTinyPng, 7]);
    final wallSha = sha256.convert(wallBytes).toString();

    ThemePackManager.instance.configureForTest(
      dirProvider: () async => tempRoot,
      downloader: (_, _, _) async => wallBytes,
    );

    final payload = <String, dynamic>{
      'catalog': 1,
      'balance': 3000,
      'revision': 3,
      'styles': [9, 9, 9, 9, 9],
      'prices': [218, 168, 128, 138, 108],
      'orders': <PointData>[],
      'suites': [
        {
          'id': 9,
          'name': '秋枫物语',
          'tagline': '漫山红叶 · 暖阳微风',
          'badge': '热装新包',
          'bundlePrice': 668,
          'piecePrices': [218, 168, 128, 138, 108],
          'pieceNames': ['枫叶橙', '秋枫物语', '落叶琥珀', '金枫花冠', '枫叶飞舞'],
          'wallpaperUrl': 'pack://autumn_maple/wallpaper.png',
          'status': 1,
          'sortOrder': 80,
          'unlocked': 31,
          'spent': 668,
          'theme': {
            'darkLocked': true,
            'accentLight': '#C2410C',
            'accentDark': '#FDBA74',
            'accentEndLight': '#EA580C',
            'highlight': '#FDE68A',
            'lightBg': '#FFF7ED',
            'darkBg': '#23120B',
            'deep': '#431407',
            'motif': 'none',
            'pack': {
              'id': 'autumn_maple',
              'version': 1,
              'hash': 'coldstart9999aaaa',
              'wallpaper': 'wallpaper.png',
              'files': [
                {'path': 'wallpaper.png', 'size': wallBytes.length, 'sha256': wallSha},
              ],
            },
            'fx': {
              'bubbleGradient': ['#FFF7ED', '#FED7AA'],
            },
          },
        },
      ],
    };

    // 1. User equips suite 9 and installs its theme pack while online.
    await t.runAsync(() async {
      final snap = ShopSnapshot(payload);
      final manifest = ThemePackManager.instance.manifestOf(9)!;
      final installed = await ThemePackManager.instance.ensureInstalled(manifest);
      expect(installed, isTrue);
      Wardrobe.accept('tester', snap);
      // Let unawaited SharedPreferences writes flush.
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    expect(Wardrobe.applied.value, const [9, 9, 9, 9, 9]);

    // 2. Simulate full cold restart: clear in-memory Wardrobe, ShopCatalog & ThemePackManager
    //    (with NO downloader, proving zero network calls are needed).
    Wardrobe.clear();
    ThemePackManager.instance.configureForTest(
      dirProvider: () async => tempRoot,
    );
    expect(Wardrobe.applied.value, emptyLook);
    expect(ShopCatalog.of(9), isNull);

    // 3. Run the exact main.dart startup restoration sequence.
    await t.runAsync(() async {
      ShopCatalog.restoreCached();
      await Wardrobe.restoreCachedForCurrentUser();
    });

    expect(Wardrobe.applied.value, const [9, 9, 9, 9, 9]);
    expect(ShopCatalog.nameOf(9), '秋枫物语');
    expect(isDarkLockedSuite(9), isTrue);
    expect(
      ThemePackManager.instance.isPackInstalled('autumn_maple', 'coldstart9999aaaa'),
      isTrue,
    );
    expect(wallImageProvider(9), isA<FileImage>());
    expect(
      StyledBubble.colorsFor(9),
      const [Color(0xFFFFF7ED), Color(0xFFFED7AA)],
    );

    // 4. Subsequent server sync with revision 1 still overrides cached look cleanly.
    final updatedPayload = Map<String, dynamic>.from(payload)
      ..['revision'] = 1
      ..['styles'] = [4, 4, 4, 4, 4]
      ..['suites'] = [
        ...(payload['suites'] as List),
        {
          'id': 4,
          'name': '苍穹跃迁',
          'tagline': '曲率航道',
          'badge': '科幻限定',
          'bundlePrice': 728,
          'piecePrices': [218, 168, 128, 138, 108],
          'pieceNames': ['量子深空', '苍穹跃迁', '曲率脉冲', '轨道雷达环', '全息雷达'],
          'wallpaperUrl': 'asset:bg3',
          'status': 1,
          'sortOrder': 40,
          'unlocked': 31,
          'spent': 728,
          'theme': {'darkLocked': true},
        },
      ];
    Wardrobe.accept('tester', ShopSnapshot(updatedPayload));
    expect(Wardrobe.applied.value, const [4, 4, 4, 4, 4]);

    // 5. Logout clears anonymous startup splash keys, and another account does not inherit tester's look.
    await t.runAsync(() async {
      await StorageUtil.clearAuthenticatedSession();
      Wardrobe.clear();
      GlobalUtil().userName = 'other_user';
      await Wardrobe.restoreCachedForCurrentUser();
    });
    expect(Wardrobe.cachedStartupSuite(), 0);
    expect(Wardrobe.applied.value, emptyLook);
  });
}

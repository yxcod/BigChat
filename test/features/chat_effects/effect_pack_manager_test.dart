import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_base/app/theme/app_effects_controller.dart';
import 'package:flutter_base/features/chat_effects/data/effect_pack_manager.dart';
import 'package:flutter_base/features/chat_effects/domain/chat_effect_sticker.dart';
import 'package:flutter_base/features/chat_effects/presentation/chat_effect_overlay.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Valid 1x1 transparent PNG bytes.
final Uint8List _tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8/5+hHgAHggJ/PchI7wAAAABJRU5ErkJggg==',
);

void main() {
  late Directory tmpDir;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tmpDir = await Directory.systemTemp.createTemp('fx_pack_test_');
  });

  tearDown(() async {
    EffectPackManager.instance.configureForTest();
    if (await tmpDir.exists()) {
      await tmpDir.delete(recursive: true);
    }
  });

  testWidgets(
    'EffectPackManager hot-installs new server effect pack and plays all dynamic modes',
    (tester) async {
      final pngSha = sha256.convert(_tinyPng).toString();
      var downloads = 0;

      EffectPackManager.instance.configureForTest(
        rootDir: tmpDir,
        downloader: (packId, relPath, hash) async {
          downloads++;
          return _tinyPng;
        },
      );

      final rawEffect = <String, dynamic>{
        'id': 'phoenix_fire',
        'title': '浴火凤凰',
        'subtitle': '涅槃金焰 · 振翅凌空',
        'badge': '神话限定',
        'category': 'epic',
        'price': 188,
        'status': 1,
        'sortOrder': 15,
        'config': {
          'tokenName': '浴火凤凰',
          'emoji': '🔥',
          'scene': '高光祝贺 / 逆风翻盘',
          'primaryColor': '#F97316',
          'secondaryColor': '#E11D48',
          'durationMs': 1800,
          'shakeMarks': [0.15, 0.45],
          'fx': {
            'mode': 'heroWave',
            'particleCount': 20,
            'colors': ['#FEF08A', '#FB923C', '#F43F5E'],
            'shockwave': true,
            'words': ['燃爆!', '起飞!'],
          },
          'pack': {
            'id': 'phoenix_fire',
            'version': 1,
            'hash': 'abc123def4567890',
            'thumb': 'thumb.png',
            'hero': 'hero.png',
            'particles': ['particles/spark.png'],
            'files': [
              {'path': 'thumb.png', 'size': _tinyPng.length, 'sha256': pngSha},
              {'path': 'hero.png', 'size': _tinyPng.length, 'sha256': pngSha},
              {
                'path': 'particles/spark.png',
                'size': _tinyPng.length,
                'sha256': pngSha,
              },
            ],
          },
        },
      };

      await tester.runAsync(() async {
        await EffectPackManager.instance.syncRawEffects(
          [rawEffect],
          persist: false,
        );
      });

      expect(downloads, 3);
      final parsed = ChatEffectSticker.parse('[特效表情:浴火凤凰]');
      expect(parsed, isNotNull);
      expect(parsed!.kind, ChatEffectKind.dynamicPack);
      expect(parsed.id, 'phoenix_fire');
      expect(
        EffectPackManager.instance.thumbFile('phoenix_fire')?.existsSync(),
        isTrue,
      );
      expect(
        ChatEffectSticker.mallRegistered.any((s) => s.id == 'phoenix_fire'),
        isTrue,
      );

      // Re-sync with same hash should reuse verified local disk cache (zero re-downloads).
      await tester.runAsync(
        () => EffectPackManager.instance.syncRawEffects(
          [rawEffect],
          persist: false,
        ),
      );
      expect(downloads, 3);

      // Verify ChatEffectStage plays the hot-installed dynamic pack across all universal modes!
      final controller = ChatEffectOverlayController();
      addTearDown(controller.dispose);
      AppEffectsController.instance.setLocalEnabled(true);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChatEffectStage(
              controller: controller,
              child: const Center(child: Text('热更特效舞台')),
            ),
          ),
        ),
      );

      for (final mode in const [
        'heroWave',
        'rainBounce',
        'splatStamp',
        'impactStrike',
        'auroraDrift',
        'animatedWebp',
      ]) {
        final modEffect = Map<String, dynamic>.from(rawEffect);
        final modCfg = Map<String, dynamic>.from(rawEffect['config'] as Map);
        modCfg['fx'] = {
          ...(modCfg['fx'] as Map),
          'mode': mode,
          'shatter': mode == 'impactStrike',
        };
        modEffect['config'] = modCfg;
        await tester.runAsync(
          () => EffectPackManager.instance.syncRawEffects(
            [modEffect],
            persist: false,
          ),
        );

        controller.play(ChatEffectSticker.byId('phoenix_fire')!);
        await tester.pump();
        expect(
          find.byKey(const ValueKey('chat_effect_canvas_dynamicPack')),
          findsOneWidget,
        );
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pumpAndSettle();
        expect(controller.active, isNull);
        expect(tester.takeException(), isNull);
      }
    },
  );
}

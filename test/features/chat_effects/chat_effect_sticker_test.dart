import 'package:flutter/material.dart';
import 'package:flutter_base/app/theme/app_effects_controller.dart';
import 'package:flutter_base/features/chat_effects/domain/chat_effect_sticker.dart';
import 'package:flutter_base/features/chat_effects/presentation/chat_effect_bubble.dart';
import 'package:flutter_base/features/chat_effects/presentation/chat_effect_overlay.dart';
import 'package:flutter_base/features/chat_effects/presentation/chat_emoji_panel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses all registered effect sticker wire tokens and formats previews', () {
    expect(ChatEffectSticker.all.length, 12);
    expect(ChatEffectSticker.freeStickers.length, 3);
    expect(ChatEffectSticker.mallStickers.length, 9);
    for (final sticker in ChatEffectSticker.all) {
      expect(ChatEffectSticker.parse(sticker.wireToken), sticker);
      expect(
        ChatEffectSticker.formatPreview(sticker.wireToken),
        sticker.previewLabel,
      );
      if (!sticker.isFree) {
        expect(ChatEffectSticker.byId(sticker.id), sticker);
      }
    }
    expect(ChatEffectSticker.parse('普通消息'), isNull);
    expect(ChatEffectSticker.formatPreview('普通消息'), '普通消息');
  });

  testWidgets('ChatEmojiPanel picks common emojis, backspaces, and sends effects', (
    tester,
  ) async {
    final picked = <String>[];
    var backspaces = 0;
    final effects = <ChatEffectSticker>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: ChatEmojiPanel(
              onEmojiSelected: picked.add,
              onBackspace: () => backspaces++,
              onEffectSelected: effects.add,
            ),
          ),
        ),
      ),
    );

    expect(find.text('常用表情'), findsOneWidget);
    expect(find.text('特效表情'), findsOneWidget);

    await tester.tap(find.text('😀').first);
    await tester.pump();
    expect(picked, ['😀']);

    await tester.tap(find.byKey(const ValueKey('emoji_backspace_button')));
    await tester.pump();
    expect(backspaces, 1);

    await tester.tap(find.byKey(const ValueKey('emoji_tab_effects')));
    await tester.pumpAndSettle();

    expect(find.text('璀璨烟花'), findsOneWidget);
    expect(find.text('漫天爱心'), findsOneWidget);
    expect(find.text('玉璃流星'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('effect_sticker_fireworks')));
    await tester.pump();
    expect(effects, [ChatEffectSticker.fireworks]);
  });

  testWidgets('ChatEffectStage plays all 3 full-screen effects and respects toggle', (
    tester,
  ) async {
    final controller = ChatEffectOverlayController();
    addTearDown(controller.dispose);
    AppEffectsController.instance.setLocalEnabled(true);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChatEffectStage(
            controller: controller,
            child: const Center(child: Text('聊天正文')),
          ),
        ),
      ),
    );

    for (final sticker in ChatEffectSticker.all) {
      controller.play(sticker);
      await tester.pump();
      expect(
        find.byKey(ValueKey('chat_effect_canvas_${sticker.kind.name}')),
        findsOneWidget,
      );
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pumpAndSettle();
      expect(controller.active, isNull);
    }

    // Auto-play respects disabled effects preference, while forced replay plays.
    AppEffectsController.instance.setLocalEnabled(false);
    addTearDown(() => AppEffectsController.instance.setLocalEnabled(true));
    controller.play(ChatEffectSticker.hearts);
    await tester.pump();
    expect(controller.active, isNull);

    controller.play(ChatEffectSticker.hearts, force: true);
    await tester.pump();
    expect(controller.active, ChatEffectSticker.hearts);
    await tester.pumpAndSettle();
    expect(controller.active, isNull);
  });

  testWidgets('ChatEffectStickerBubble triggers replay on tap', (tester) async {
    var replayed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: ChatEffectStickerBubble(
              sticker: ChatEffectSticker.jadeMeteor,
              isMe: true,
              onReplay: () => replayed++,
            ),
          ),
        ),
      ),
    );

    expect(find.text('玉璃流星'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('chat_effect_bubble_jadeMeteor')));
    await tester.pump();
    expect(replayed, 1);
  });
}

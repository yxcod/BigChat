import 'package:flutter/material.dart';
import 'package:flutter_base/app/theme/app_theme.dart';
import 'package:flutter_base/core/media/voice_message.dart';
import 'package:flutter_base/features/star_shop/skin.dart';
import 'package:flutter_base/shared/widgets/app_voice_message.dart';
import 'package:flutter_base/shared/widgets/hold_to_record_field.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeVoiceRecorder implements VoiceRecorderController {
  bool started = false;
  bool stopped = false;

  @override
  Future<void> start() async => started = true;

  @override
  Future<VoiceRecordingResult?> stop() async {
    stopped = true;
    return const VoiceRecordingResult(path: '/tmp/voice.m4a', durationMs: 1000);
  }

  @override
  Future<void> cancel() async {}

  @override
  Future<void> dispose() async {}
}

void main() {
  testWidgets('chat input shows the voice recording hint by default', (
    tester,
  ) async {
    final controller = TextEditingController();
    final focusNode = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focusNode.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HoldToRecordField(
            controller: controller,
            focusNode: focusNode,
            onChanged: (_) {},
            onSubmitted: (_) {},
            onRecorded: (_) async {},
            onError: (_) {},
          ),
        ),
      ),
    );

    expect(find.text('长按发送语音'), findsOneWidget);
  });

  testWidgets('holding anywhere on the editor starts and sends recording', (
    tester,
  ) async {
    final controller = TextEditingController();
    final focusNode = FocusNode();
    final recorder = _FakeVoiceRecorder();
    VoiceRecordingResult? recorded;
    addTearDown(controller.dispose);
    addTearDown(focusNode.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HoldToRecordField(
            controller: controller,
            focusNode: focusNode,
            recorder: recorder,
            onChanged: (_) {},
            onSubmitted: (_) {},
            onRecorded: (result) async => recorded = result,
            onError: (_) {},
          ),
        ),
      ),
    );

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(HoldToRecordField)),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(recorder.started, isFalse);

    await tester.pump(const Duration(milliseconds: 30));
    await tester.pump();
    expect(recorder.started, isTrue);
    final recordingIndicator = tester.widgetList(
      find.byWidgetPredicate(
        (widget) =>
            widget is Icon && widget.icon == Icons.mic && widget.size == 16.0,
      ),
    );
    expect(recordingIndicator, isNotEmpty);

    await gesture.up();
    await tester.pump();
    expect(recorder.stopped, isTrue);
    expect(recorded?.durationMs, 1000);
  });

  testWidgets('holding the focused editor keeps native text selection mode', (
    tester,
  ) async {
    final controller = TextEditingController(text: '可粘贴内容');
    final focusNode = FocusNode();
    final recorder = _FakeVoiceRecorder();
    addTearDown(controller.dispose);
    addTearDown(focusNode.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HoldToRecordField(
            controller: controller,
            focusNode: focusNode,
            recorder: recorder,
            onChanged: (_) {},
            onSubmitted: (_) {},
            onRecorded: (_) async {},
            onError: (_) {},
          ),
        ),
      ),
    );

    focusNode.requestFocus();
    await tester.pump();
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(HoldToRecordField)),
    );
    await tester.pump(const Duration(milliseconds: 400));

    expect(recorder.started, isFalse);
    expect(
      tester
          .widget<TextField>(find.byType(TextField))
          .enableInteractiveSelection,
      isTrue,
    );

    await gesture.up();
    await tester.pump();
  });

  testWidgets('语音消息条同步套装气泡与主题配色，长按语音条兼容全部套装', (tester) async {
    const payload = VoiceMessagePayload(
      audioName: 'demo.m4a',
      durationMs: 8000,
      ownerId: 'me',
    );
    for (final suite in [0, 1, 2, 3, 4, 5]) {
      final base = suite == 2 || suite == 4 ? AppTheme.dark : AppTheme.light;
      await tester.pumpWidget(
        MaterialApp(
          theme: ShopSkin(List.filled(5, suite)).apply(base),
          home: Scaffold(
            body: Column(
              children: [
                AppVoiceMessage(
                  source: 'https://example.com/a.m4a',
                  payload: payload,
                  isMe: true,
                  cacheEnabled: false,
                  bubbleStyle: suite,
                ),
                AppVoiceMessage(
                  source: 'https://example.com/b.m4a',
                  payload: payload,
                  isMe: false,
                  cacheEnabled: false,
                  bubbleStyle: 0,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      if (suite > 0) {
        expect(find.byType(StyledBubble), findsOneWidget);
      } else {
        expect(find.byType(StyledBubble), findsNothing);
      }
      expect(find.text('8″'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    }
  });
}

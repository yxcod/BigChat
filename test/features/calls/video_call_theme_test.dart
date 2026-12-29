import 'package:flutter/material.dart';
import 'package:flutter_base/app/theme/app_theme.dart';
import 'package:flutter_base/features/calls/application/call_coordinator.dart';
import 'package:flutter_base/features/calls/domain/call_signal.dart';
import 'package:flutter_base/features/calls/presentation/call_suite_backdrop.dart';
import 'package:flutter_base/features/star_shop/skin.dart';
import 'package:flutter_base/pages/videoCallInviteWaitingPage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() {
    CallCoordinator.instance.activeSession.value = null;
  });

  testWidgets('CallSuiteBackdrop 在默认玉璃与全部 5 套主题下均正常渲染', (tester) async {
    for (final suite in [0, 1, 2, 3, 4, 5]) {
      final base = suite == 2 || suite == 4 ? AppTheme.dark : AppTheme.light;
      await tester.pumpWidget(
        MaterialApp(
          theme: ShopSkin(List.filled(5, suite)).apply(base),
          home: const Scaffold(body: CallSuiteBackdrop()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey('call_suite_backdrop_$suite')), findsOneWidget);
      if (suite != 0) {
        expect(find.byType(ShopSuiteAmbientLayer), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('视频通话呼叫等待页同步当前套装背景与主题按钮', (tester) async {
    CallCoordinator.instance.activeSession.value = const AppCallSession(
      signal: AppCallSignal(
        callId: 'c1',
        kind: AppCallKind.group,
        action: AppCallAction.invite,
        channelName: 'ch_test',
        senderId: 'alice',
        senderName: '林浅',
        groupId: 9,
        groupName: '星海小队',
      ),
      phase: AppCallPhase.incomingRinging,
      isCaller: false,
    );

    for (final suite in [0, 1, 4]) {
      final base = suite == 4 ? AppTheme.dark : AppTheme.light;
      await tester.pumpWidget(
        MaterialApp(
          theme: ShopSkin(List.filled(5, suite)).apply(base),
          home: const VideoCallInviteWaitingPage(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CallSuiteBackdrop), findsOneWidget);
      expect(find.byKey(ValueKey('call_suite_backdrop_$suite')), findsOneWidget);
      expect(find.text('星海小队'), findsOneWidget);
      expect(find.text('拒绝'), findsOneWidget);
      expect(find.text('接听'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}

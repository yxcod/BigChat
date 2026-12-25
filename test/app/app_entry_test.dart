import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_base/main.dart';
import 'package:flutter_base/core/network/app_connection_monitor.dart';
import 'package:flutter_base/features/privacy/presentation/calculator_decoy_page.dart';

void main() {
  testWidgets('应用只创建一个 MaterialApp 并显示登录页', (tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pump();

    expect(find.byType(MaterialApp), findsOneWidget);
    expect(find.byType(SelectionArea), findsNothing);
    expect(find.text('登录'), findsWidgets);
  });

  testWidgets('普通页面不再使用跨页面文字全选区域', (tester) async {
    await tester.pumpWidget(const MyApp(initialRoute: '/login'));
    await tester.pump();

    await tester.longPress(find.text('全信'));
    await tester.pumpAndSettle();

    expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);
    final context = tester.element(find.text('全信'));
    final localizations = MaterialLocalizations.of(context);
    expect(localizations.selectAllButtonLabel, '全选');
    expect(localizations.copyButtonLabel, '复制');
  });

  test('已恢复的登录会话选择主界面作为启动路由', () {
    expect(appInitialRoute(true), '/mainWidget');
    expect(appInitialRoute(false), '/login');
  });

  test('仅开启隐私模式的已登录账号冷启动上锁', () {
    for (final auth in [true, false]) {
      for (final enabled in [true, false]) {
        expect(
          appRequiresPrivacyUnlock(
            hasAuthenticatedSession: auth,
            privacyEnabled: enabled,
          ),
          auth && enabled,
        );
      }
    }
  });

  testWidgets('计算器前导零、算式、错误重试、跨分钟、后台重新锁定', (tester) async {
    var now = DateTime(2026, 1, 1, 0, 0);
    final monitor = AppConnectionMonitor(backendProbe: () async => true);
    await tester.pumpWidget(
      MyApp(
        initiallyPrivacyLocked: true,
        connectionMonitor: monitor,
        privacyLockRequired: () => true,
        privacyClock: () => now,
      ),
    );
    await tester.pump();
    Future<void> enter(String input) async {
      for (final k in input.split('')) {
        await tester.tap(find.byKey(ValueKey('calc_$k')));
        await tester.pump();
      }
    }

    expect(find.text('登录'), findsNothing);
    await enter('3×4=');
    expect(find.text('12'), findsOneWidget);
    await enter('C1111C2222C3333C000');
    expect(find.text('000'), findsOneWidget);
    now = DateTime(2026, 1, 1, 0, 1);
    await enter('0');
    expect(find.text('0000'), findsOneWidget);
    await enter('⌫1');
    expect(find.byType(CalculatorDecoyPage), findsNothing);
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
      await tester.pump();
    }
    expect(find.byType(CalculatorDecoyPage), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byType(CalculatorDecoyPage), findsOneWidget);
    now = DateTime(2026, 1, 1, 23, 59);
    await enter('2359');
    monitor.dispose();
    expect(find.byType(CalculatorDecoyPage), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('断线和恢复时分别显示一次全局提示弹窗', (tester) async {
    final monitor = AppConnectionMonitor(
      backendProbe: () async => false,
      probeInterval: const Duration(hours: 1),
    );
    await tester.pumpWidget(
      MyApp(connectionMonitor: monitor, connectionNoticeDelay: Duration.zero),
    );
    await tester.pump();

    monitor.reportHttpUnavailable();
    expect(monitor.status, AppConnectionStatus.disconnected);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('连接已断开'), findsOneWidget);

    monitor.reportHttpReachable();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('连接已恢复'), findsOneWidget);
    expect(find.text('连接已断开'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    monitor.dispose();
  });

  testWidgets('后台挂起后恢复连接不会显示断开或恢复弹窗', (tester) async {
    final monitor = AppConnectionMonitor(
      backendProbe: () async => true,
      probeInterval: const Duration(hours: 1),
      resumeGracePeriod: const Duration(milliseconds: 30),
    );
    await tester.pumpWidget(
      MyApp(
        connectionMonitor: monitor,
        connectionNoticeDelay: const Duration(milliseconds: 10),
      ),
    );
    monitor.expectRealtimeConnection(true);
    monitor.reportRealtimeConnected();
    await tester.pump();

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    monitor.reportRealtimeUnavailable();
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.text('连接已断开'), findsNothing);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    monitor.reportRealtimeConnected();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('连接已断开'), findsNothing);
    expect(find.text('连接已恢复'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    monitor.dispose();
  });
}

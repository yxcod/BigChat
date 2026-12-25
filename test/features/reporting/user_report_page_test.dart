import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_base/features/reporting/presentation/user_report_page.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final submit = find.byKey(const Key('report_submit_button'));
  final description = find.byKey(const Key('report_description_field'));
  Future<void> form(WidgetTester tester, ReportSender send) async {
    await tester.pumpWidget(
      MaterialApp(
        home: UserReportPage(
          userName: '10001',
          displayName: '小李',
          sender: send,
        ),
      ),
    );
    expect(find.text('账号：10001'), findsOneWidget);
    await tester.tap(find.byKey(const Key('report_reason_2')));
    await tester.scrollUntilVisible(
      submit,
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(description, '  多次发送辱骂消息  ');
  }

  testWidgets('真实提交参数、等待确认、防止重复点击', (tester) async {
    final result = Completer<int>();
    final calls = <List<String>>[];
    await form(tester, (target, category, text) {
      calls.add([target, category, text]);
      return result.future;
    });
    await tester.tap(submit);
    await tester.pump();
    await tester.tap(submit);
    expect(calls, [
      ['10001', '骚扰辱骂', '多次发送辱骂消息'],
    ]);
    expect(find.text('举报已提交'), findsNothing);
    result.complete(100);
    await tester.pumpAndSettle();
    expect(find.text('举报已提交'), findsOneWidget);
  });
  testWidgets('网络异常保留输入，重试时区分已存在的举报', (tester) async {
    var attempts = 0;
    await form(tester, (_, _, _) async {
      if (++attempts == 1) throw Exception();
      return 409;
    });
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('未能提交举报'), findsOneWidget);
    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(description).controller!.text.trim(),
      '多次发送辱骂消息',
    );
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('已有待处理举报'), findsOneWidget);
    expect(find.text('举报已提交'), findsNothing);
  });
}

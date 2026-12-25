import 'package:flutter/material.dart';
import 'package:flutter_base/app/theme/app_theme.dart';
import 'package:flutter_base/pages/LoginPages/forgot_password_page.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('申请安全码只提交账号，切换账号后清空安全码', (tester) async {
    final requests = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: ForgotPasswordPage(
          requestCode: (account) async {
            requests.add(account);
            return 100;
          },
        ),
      ),
    );
    await tester.tap(find.text('获取安全码'));
    await tester.pump();
    expect(requests, isEmpty);
    final account = _fieldInside(const Key('forgot_password_account_field'));
    await tester.enterText(account, ' fixture ');
    await tester.tap(find.text('获取安全码'));
    await tester.pumpAndSettle();
    expect(requests, ['fixture']);
    expect(find.textContaining('申请已提交'), findsOneWidget);
    await tester.enterText(
      _fieldInside(const Key('forgot_password_security_code_field')),
      '0012',
    );
    await tester.enterText(account, 'another');
    await tester.pump();
    expect(find.text('0012'), findsNothing);
    expect(find.text('获取安全码'), findsOneWidget);
  });

  testWidgets('安全码不足4位时在输入框下提示且不请求重置密码', (tester) async {
    var requestCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: ForgotPasswordPage(
          passwordResetter: (userName, newPassword, securityCode) async {
            requestCount += 1;
            return 100;
          },
        ),
      ),
    );

    await tester.enterText(
      _fieldInside(const Key('forgot_password_account_field')),
      '13800138000',
    );
    await tester.enterText(
      _fieldInside(const Key('forgot_password_security_code_field')),
      '123',
    );
    await tester.enterText(
      _fieldInside(const Key('forgot_password_new_password_field')),
      'new-password',
    );
    await tester.tap(find.byKey(const Key('forgot_password_submit_button')));
    await tester.pump();

    expect(find.text('请输入4位安全码'), findsOneWidget);
    expect(requestCount, 0);
  });

  testWidgets('提交时保留前导零并处理服务端到期提示', (tester) async {
    String? submittedAccount;
    String? submittedPassword;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: ForgotPasswordPage(
          passwordResetter: (userName, newPassword, securityCode) async {
            expect(securityCode, '0031');
            submittedAccount = userName;
            submittedPassword = newPassword;
            return 104;
          },
        ),
      ),
    );

    await tester.enterText(
      _fieldInside(const Key('forgot_password_account_field')),
      '13800138000',
    );
    await tester.enterText(
      _fieldInside(const Key('forgot_password_security_code_field')),
      '0031',
    );
    await tester.enterText(
      _fieldInside(const Key('forgot_password_new_password_field')),
      'new-password',
    );
    await tester.tap(find.byKey(const Key('forgot_password_submit_button')));
    await tester.pumpAndSettle();

    expect(submittedAccount, '13800138000');
    expect(submittedPassword, 'new-password');
    expect(find.text('安全码已过期或未申请，请重新获取'), findsOneWidget);
  });

  testWidgets('忘记密码页在深色主题下使用深色表面', (tester) async {
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.dark, home: const ForgotPasswordPage()),
    );

    final card = tester.widget<Container>(
      find.byKey(const Key('forgot_password_form_card')),
    );
    final decoration = card.decoration! as BoxDecoration;
    expect(decoration.color, AppTheme.dark.colorScheme.surface);
    expect(decoration.color, isNot(Colors.white));
  });
}

Finder _fieldInside(Key key) {
  return find.descendant(
    of: find.byKey(key),
    matching: find.byType(TextFormField),
  );
}

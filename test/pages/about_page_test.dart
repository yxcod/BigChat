import 'package:flutter/material.dart';
import 'package:flutter_base/features/settings/presentation/about_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

void main() {
  testWidgets('关于全信展示已安装版本，不虚报检查更新结果', (tester) async {
    PackageInfo.setMockInitialValues(
      appName: '全信',
      packageName: 'test',
      version: '2.4.6',
      buildNumber: '42',
      buildSignature: '',
    );
    await tester.pumpWidget(const MaterialApp(home: AboutPage()));
    await tester.pumpAndSettle();
    expect(find.text('当前版本 2.4.6 (42)'), findsOneWidget);
    expect(find.text('当前已是最新版本'), findsNothing);
    expect(find.byKey(const Key('network_route')), findsOneWidget);
    expect(find.text('重新检测'), findsOneWidget);
    expect(find.text('用户协议'), findsOneWidget);
    expect(find.text('隐私政策'), findsOneWidget);
    expect(find.text('账户注销'), findsOneWidget);
  });
}

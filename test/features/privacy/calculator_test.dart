import 'package:flutter/material.dart';
import 'package:flutter_base/features/privacy/presentation/calculator_decoy_page.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final value in ['0000', '0009', '0905', '1200', '2359']) {
    testWidgets('四位输入保留前导零 $value', (tester) async {
      tester.view.physicalSize = const Size(640, 320);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      int count = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: CalculatorDecoyPage(
            onUnlocked: () => count++,
            clock: () => DateTime(
              2026,
              1,
              1,
              int.parse(value.substring(0, 2)),
              int.parse(value.substring(2)),
            ),
          ),
        ),
      );
      Future<void> keys(String s) async {
        for (final key in s.split('')) {
          await tester.tap(find.byKey(ValueKey('calc_$key')));
          await tester.pump();
        }
      }

      await keys('1+$value=');
      expect(count, 0);
      await keys('C9$value');
      expect(count, 0);
      await keys('C${value.substring(0, 3)}');
      expect(count, 0);
      await keys(value[3]);
      expect(count, 1);
      expect(tester.takeException(), isNull);
    });
  }
}

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_base/features/lan/lan_history.dart';
import 'package:flutter_base/features/lan/lan_page.dart';
import 'package:flutter_base/features/lan/lan_transfer.dart';
import 'package:flutter_base/shared/widgets/chat_more_actions_sheet.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'records stay local, isolate each direction and owner and support clearing',
    () async {
      final root = await Directory.systemTemp.createTemp();
      addTearDown(() => root.delete(recursive: true));
      final h = LanHistory('a', 'b', root: root);
      final src = await File('${root.path}/source').writeAsString('abc');
      const offer = Offer('同名.png', 3, 0);
      await h.save(src, offer, true);
      await h.save(src, offer, false);
      final rows = await LanHistory('a', 'b', root: root).load();
      expect(rows.length, 2);
      expect(rows.map((r) => r.isMe), unorderedEquals([true, false]));
      expect(rows.first.file.path, isNot(rows.last.file.path));
      expect(await LanHistory('b', 'a', root: root).load(), isEmpty);
      expect(await LanHistory('a', 'c', root: root).load(), isEmpty);
      await rows.last.remove();
      expect((await h.load()).length, 1);
      await h.clear();
      expect(await h.load(), isEmpty);
    },
  );
  testWidgets('private action is opt-in, no entry for groups', (tester) async {
    for (final enabled in [false, true]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChatMoreActionsSheet(onTransfer: enabled ? () {} : null),
          ),
        ),
      );
      expect(find.text('快速传输'), enabled ? findsOneWidget : findsNothing);
    }
  });
  testWidgets('small display with long nickname', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: LanPage(history: LanHistory('a', 'b'), title: '长昵称' * 20),
      ),
    );
    expect(find.text('接收'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

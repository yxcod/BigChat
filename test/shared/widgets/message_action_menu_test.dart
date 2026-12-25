import 'package:flutter/material.dart';
import 'package:flutter_base/shared/widgets/message_action_menu.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('message action sheet returns the selected action', (
    tester,
  ) async {
    MessageActionType? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  selected = await showMessageActionMenu(
                    context: context,
                    actions: const [
                      MessageActionItem(
                        type: MessageActionType.delete,
                        label: '删除',
                        icon: Icons.delete_outline,
                      ),
                      MessageActionItem(
                        type: MessageActionType.quote,
                        label: '引用',
                        icon: Icons.format_quote,
                      ),
                    ],
                  );
                },
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    expect(find.text('删除'), findsOneWidget);
    expect(find.text('引用'), findsOneWidget);
    final menuFinder = find.byKey(const ValueKey('message_action_menu'));
    expect(
      find.ancestor(of: menuFinder, matching: find.byType(BottomSheet)),
      findsOneWidget,
    );
    expect(find.text('取消'), findsOneWidget);
    expect(tester.getBottomLeft(menuFinder).dy, closeTo(600, 1));
    await tester.tap(find.byKey(const ValueKey('message_action_quote')));
    await tester.pumpAndSettle();
    expect(selected, MessageActionType.quote);
  });
}

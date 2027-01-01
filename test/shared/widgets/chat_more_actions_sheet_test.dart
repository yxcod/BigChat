import 'package:flutter/material.dart';
import 'package:flutter_base/shared/widgets/chat_more_actions_sheet.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'more actions sheet shows the reference actions and returns tap',
    (tester) async {
      ChatMoreActionType? selected;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  selected = await showModalBottomSheet<ChatMoreActionType>(
                    context: context,
                    builder: (_) => const ChatMoreActionsSheet(),
                  );
                },
                child: const Text('更多'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('更多'));
      await tester.pumpAndSettle();

      for (final label in ['照片/视频', '拍摄', '位置', '文件']) {
        expect(find.text(label), findsOneWidget);
      }
      for (final removedLabel in ['语音输入', '收藏', '个人名片', '音乐']) {
        expect(find.text(removedLabel), findsNothing);
      }

      await tester.tap(find.text('照片/视频'));
      await tester.pumpAndSettle();
      expect(selected, ChatMoreActionType.gallery);
    },
  );

  testWidgets('inline actions stay below the input and report selection', (
    tester,
  ) async {
    ChatMoreActionType? selected;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              const Spacer(),
              const Text('输入栏'),
              ChatMoreActionsSheet(onSelected: (action) => selected = action),
            ],
          ),
        ),
      ),
    );

    final inputTop = tester.getTopLeft(find.text('输入栏')).dy;
    final menuTop = tester.getTopLeft(find.text('照片/视频')).dy;
    expect(inputTop, lessThan(menuTop));

    await tester.tap(find.text('拍摄'));
    await tester.pump();

    expect(selected, ChatMoreActionType.capture);
    expect(find.text('输入栏'), findsOneWidget);
    expect(find.text('照片/视频'), findsOneWidget);
  });

  testWidgets('私聊六个入口按四列左对齐，星贝和快传各自回调', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    ChatMoreActionType? result;
    var transfers = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChatMoreActionsSheet(
            pointsLabel: '赠送星贝',
            onSelected: (type) => result = type,
            onTransfer: () => transfers++,
          ),
        ),
      ),
    );
    Offset center(String label) => tester.getCenter(find.text(label));
    // Row 1 has 4 aligned columns: 照片/视频, 拍摄, 位置, 文件
    expect(center('拍摄').dy, center('照片/视频').dy);
    expect(center('位置').dy, center('照片/视频').dy);
    expect(center('文件').dy, center('照片/视频').dy);
    // Row 2 aligns cleanly under column 1 and column 2
    expect(center('赠送星贝').dx, closeTo(center('照片/视频').dx, 0.5));
    expect(center('快速传输').dx, closeTo(center('拍摄').dx, 0.5));
    expect(center('快速传输').dy, center('赠送星贝').dy);
    expect(center('赠送星贝').dy, greaterThan(center('照片/视频').dy));
    expect(find.byType(ListTile), findsNothing);
    await tester.tap(find.text('赠送星贝'));
    expect(result, ChatMoreActionType.points);
    await tester.tap(find.text('快速传输'));
    expect(transfers, 1);
  });

  testWidgets('群聊入口包含群互动并按四列左对齐且没有快传入口', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var circleOpened = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: ChatMoreActionsSheet(
            pointsLabel: '星贝福袋',
            onCircle: () => circleOpened++,
            onSelected: (_) {},
          ),
        ),
      ),
    );
    expect(find.text('快速传输'), findsNothing);
    Offset center(String label) => tester.getCenter(find.text(label));
    // Row 1 holds 4 items cleanly aligned; row 2 holds 星贝福袋 & 群互动 under cols 1 & 2
    expect(center('文件').dy, center('照片/视频').dy);
    expect(center('星贝福袋').dx, closeTo(center('照片/视频').dx, 0.5));
    expect(center('群互动').dx, closeTo(center('拍摄').dx, 0.5));
    expect(center('群互动').dy, center('星贝福袋').dy);
    expect(center('星贝福袋').dy, greaterThan(center('照片/视频').dy));
    await tester.tap(find.text('群互动'));
    expect(circleOpened, 1);
  });
}

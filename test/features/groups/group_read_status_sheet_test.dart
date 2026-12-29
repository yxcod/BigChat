import 'package:flutter/material.dart';
import 'package:flutter_base/app/theme/app_theme.dart';
import 'package:flutter_base/features/groups/presentation/group_read_status_sheet.dart';
import 'package:flutter_base/features/star_shop/skin.dart';
import 'package:flutter_base/model/groupMemberModel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('群聊消息阅读情况弹窗在全部 6 套主题下正常展示已读/未读与动态特效', (tester) async {
    final readTime1 = DateTime(2026, 12, 28, 1, 20, 5).millisecondsSinceEpoch;
    final readTime2 = DateTime(2026, 12, 28, 1, 21, 18).millisecondsSinceEpoch;
    final members = [
      GroupMemberModel(
        userId: 'me',
        groupId: 10,
        groupNickName: '我',
        avatar: '',
        role: 2,
        joinTime: 0,
      ),
      GroupMemberModel(
        userId: 'u1',
        groupId: 10,
        groupNickName: '林浅',
        avatar: '',
        role: 0,
        joinTime: 0,
      ),
      GroupMemberModel(
        userId: 'u2',
        groupId: 10,
        groupNickName: '星海领航员',
        avatar: '',
        role: 0,
        joinTime: 0,
      ),
      GroupMemberModel(
        userId: 'u3',
        groupId: 10,
        groupNickName: '苏云',
        avatar: '',
        role: 0,
        joinTime: 0,
      ),
    ];

    for (final suite in [0, 1, 2, 3, 4, 5]) {
      final base = suite == 2 || suite == 4 ? AppTheme.dark : AppTheme.light;
      late BuildContext host;
      await tester.pumpWidget(
        MaterialApp(
          theme: ShopSkin(List.filled(5, suite)).apply(base),
          home: Builder(
            builder: (context) {
              host = context;
              return const Scaffold();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      final future = showGroupReadStatusSheet(
        context: host,
        readTimes: {'u1': readTime1, 'u2': readTime2},
        unreadCount: 1,
        members: members,
        senderId: 'me',
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(ValueKey('read_status_hero_suite_$suite')),
        findsOneWidget,
      );
      expect(find.text('消息阅读情况'), findsOneWidget);
      expect(find.text('2 人已读 · 1 人未读'), findsOneWidget);
      expect(find.text('林浅'), findsOneWidget);
      expect(find.text('最先已读'), findsOneWidget);
      expect(find.text('01:20:05'), findsOneWidget);

      if (suite > 0) {
        expect(find.byType(ShopSuiteAmbientLayer), findsOneWidget);
      }

      // Switch to unread tab and ensure sheet height stays locked (zero jump)
      final rectBefore = tester.getRect(find.byType(GroupReadStatusSheet));
      await tester.tap(find.text('未读 (1)'));
      await tester.pumpAndSettle();
      final rectAfter = tester.getRect(find.byType(GroupReadStatusSheet));
      expect(rectAfter.height, closeTo(rectBefore.height, 0.5));
      expect(rectAfter.top, closeTo(rectBefore.top, 0.5));
      expect(find.text('苏云'), findsOneWidget);
      expect(find.text('未读'), findsOneWidget);

      // Close cleanly
      await tester.tap(find.text('关闭'));
      await tester.pumpAndSettle();
      await future;
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('全员已读时展示纪念徽章与空未读祝贺态', (tester) async {
    final t1 = DateTime(2026, 12, 28, 1, 25, 0).millisecondsSinceEpoch;
    await tester.pumpWidget(
      MaterialApp(
        theme: const ShopSkin([4, 4, 4, 4, 4]).apply(AppTheme.dark),
        home: Scaffold(
          body: GroupReadStatusSheet(
            readEntries: [
              GroupReadReceiptEntry(
                userId: 'u1',
                displayName: '林浅',
                readAtMs: t1,
              ),
            ],
            unreadEntries: const [],
            unreadCount: 0,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('全员已读'), findsOneWidget);
    expect(find.text('全员 1 人均已阅读'), findsOneWidget);

    await tester.tap(find.text('未读 (0)'));
    await tester.pumpAndSettle();
    expect(find.text('全员已读，无一遗漏'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('成员缓存为空时通过服务端 unreaders 与自动拉取成员准确恢复未读人数与名单', (
    tester,
  ) async {
    late BuildContext host;
    await tester.pumpWidget(
      MaterialApp(
        theme: const ShopSkin([1, 1, 1, 1, 1]).apply(AppTheme.light),
        home: Builder(
          builder: (context) {
            host = context;
            return const Scaffold();
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    final future = showGroupReadStatusSheet(
      context: host,
      readTimes: const {},
      unreadUserIds: const ['u2', 'u3'],
      unreadCount: 0,
      members: const [],
      senderId: 'me',
      resolveUnreadCount: (activeCount) => activeCount > 1 ? activeCount - 1 : 0,
      loadMembers: () async => [
        GroupMemberModel(
          userId: 'me',
          groupId: 10,
          groupNickName: '我',
          role: 2,
        ),
        GroupMemberModel(
          userId: 'u2',
          groupId: 10,
          groupNickName: '星海领航员',
          role: 0,
        ),
        GroupMemberModel(
          userId: 'u3',
          groupId: 10,
          groupNickName: '苏云',
          role: 0,
        ),
        GroupMemberModel(
          userId: 'u_quit',
          groupId: 10,
          groupNickName: '已退群成员',
          isQuit: 1,
          role: 0,
        ),
      ],
    );
    await tester.pumpAndSettle();

    // Never falsely says 全员已读, and resolves exact 2 unread active members
    expect(find.text('全员已读'), findsNothing);
    expect(find.text('0 人已读 · 2 人未读'), findsOneWidget);
    expect(find.text('未读 (2)'), findsOneWidget);

    await tester.tap(find.text('未读 (2)'));
    await tester.pumpAndSettle();
    expect(find.text('星海领航员'), findsOneWidget);
    expect(find.text('苏云'), findsOneWidget);
    expect(find.text('已退群成员'), findsNothing);

    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    await future;
    expect(tester.takeException(), isNull);
  });
}

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_base/app/theme/app_theme.dart';
import 'package:flutter_base/features/notices/system_inbox.dart';
import 'package:flutter_base/features/notices/system_notice_page.dart';
import 'package:flutter_base/pages/mainPages/chatPage.dart';
import 'package:flutter_base/utils/gloabl.dart';
import 'package:flutter_base/utils/storageUtil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> page(int latest, int read, List<int> ids) => {
  'code': 100,
  'latest': latest,
  'read': read,
  'rows': [
    for (final i in ids)
      {
        'seq': i,
        'at': 1790000000000 + i,
        'ref': '42',
        'kind': i == 2
            ? 'group_removed'
            : i == 1
            ? 'bag_expired'
            : 'official_grant',
        'label': i == 2 ? '周末小队' : '奖励',
        'amount': i == 2 ? 0 : 1250,
      },
  ],
};

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory cache;
  int id = 0;
  late String owner;
  setUpAll(() async {
    cache = Directory.systemTemp.createTempSync('notice_test_');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async => cache.path,
    );
    SharedPreferences.setMockInitialValues({});
    await StorageUtil.init();
  });
  tearDownAll(() {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    cache.deleteSync(recursive: true);
  });
  setUp(() {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    owner = 'reader${++id}';
    GlobalUtil().userName = owner;
    GlobalUtil().token = 'test-only';
  });
  tearDown(() => GlobalUtil().resetSessionState());
  test(
    'older pages merge without duplicates and a missed page can be fetched after reconnect',
    () async {
      int latest = 4;
      final box = SystemInbox(
        owner,
        request: (q) async {
          if (q['before'] == 3) return page(4, 1, [2, 1]);
          return page(latest, 1, [latest, latest - 1]);
        },
      )..opened = true;
      addTearDown(box.dispose);
      await box.refresh();
      expect(box.more, isTrue);
      await box.older();
      await box.refresh();
      expect(box.rows.map((r) => r.seq), [4, 3, 2, 1]);
      expect(box.more, isFalse);
      latest = 28;
      await box.refresh();
      expect(box.rows.map((r) => r.seq), [28, 27]);
      expect(box.more, isTrue);
      expect(box.unread, 27);
    },
  );
  test(
    'a late read acknowledgement preserves newer arrivals and caches only this account',
    () async {
      int last = 1;
      final ack = Completer<Map<String, dynamic>>();
      final box = SystemInbox(
        owner,
        request: (q) async {
          if (q['op'] == 'read') {
            expect(q['through'], 1);
            return ack.future;
          }
          return page(last, 0, [last]);
        },
      );
      addTearDown(box.dispose);
      await box.refresh();
      final reading = box.markRead();
      last = 2;
      await box.refresh();
      ack.complete(page(2, 1, []));
      expect(await reading, isTrue);
      expect(box.unread, 1);
      await Future<void>.delayed(Duration.zero);
      final restored = SystemInbox(owner);
      addTearDown(restored.dispose);
      expect(restored.latest?.seq, 2);
      expect(restored.unread, 1);
      final other = SystemInbox('other');
      addTearDown(other.dispose);
      expect(other.latest, isNull);
    },
  );
  test('ignore in-flight response after switching accounts', () async {
    final response = Completer<Map<String, dynamic>>();
    final box = SystemInbox(owner, request: (_) => response.future);
    addTearDown(box.dispose);
    final pending = box.refresh();
    GlobalUtil().userName = 'switched';
    response.complete(page(1, 0, [1]));
    await pending;
    expect(box.latest, isNull);
  });
  testWidgets(
    'coalesce repeated realtime hints and cancel pending work on dispose',
    (t) async {
      int calls = 0;
      final box = SystemInbox(
        owner,
        request: (q) async {
          calls++;
          return page(0, 0, []);
        },
      );
      box.invalidate();
      box.invalidate();
      box.invalidate();
      await t.pump(const Duration(milliseconds: 150));
      expect(calls, 1);
      expect(box.latest, isNull);
      box.invalidate();
      box.dispose();
      await t.pump(const Duration(milliseconds: 150));
      expect(calls, 1);
    },
  );
  for (final all in [false, true]) {
    testWidgets(
      all
          ? 'bulk read includes system notices'
          : 'open conversation, read after display and return without a stale badge',
      (t) async {
        int reads = 0, total = -1;
        await t.pumpWidget(
          MaterialApp(
            theme: all ? AppTheme.dark : AppTheme.light,
            home: Chatpage(
              chatList: const [],
              loadPrivate: (_) async => [],
              loadGroupChats: (_) async => [],
              loadGroups: (_) async => [],
              onUnreadCountChanged: (v) => total = v,
              loadNotices: (q) async {
                switch (q['op']) {
                  case 'summary':
                    return page(2, 0, [2]);
                  case 'list':
                    return page(2, 0, [2, 1]);
                  default:
                    expect(q['through'], 2);
                    reads++;
                    return page(2, 2, []);
                }
              },
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(find.text('系统通知'), findsOneWidget);
        final row = find.byKey(const ValueKey('system_notice_conversation'));
        expect(
          t.widget<Material>(row).color,
          all ? const Color(0xC2182520) : const Color(0xE0FFFFFF),
        );
        expect(find.textContaining('周末小队'), findsOneWidget);
        expect(total, 2);
        expect(reads, 0);
        await t.tap(all ? find.text('一键已读') : find.text('系统通知'));
        await t.pumpAndSettle();
        if (!all) {
          expect(find.text('群聊移除通知'), findsOneWidget);
          expect(find.textContaining('剩余 1,250 枚星贝'), findsOneWidget);
          expect(find.byType(TextField), findsNothing);
          await t.pageBack();
          await t.pumpAndSettle();
        }
        expect(reads, 1);
        expect(total, 0);
        expect(find.byKey(const Key('chat_unread_summary')), findsNothing);
        await t.pumpWidget(const SizedBox.shrink());
      },
    );
  }
  testWidgets(
    'read failure leaves badge until manual retry in dark mode on narrow screen',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 640);
      addTearDown(t.view.reset);
      var reads = 0;
      final box = SystemInbox(
        owner,
        request: (q) async {
          if (q['op'] == 'list') return page(3, 2, [3]);
          if (++reads == 1) throw const SocketException('offline');
          return page(3, 3, []);
        },
      );
      addTearDown(box.dispose);
      await t.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.4)),
            child: SystemNoticePage(box),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(reads, 1);
      expect(box.unread, 1);
      expect(find.text('查看星贝明细'), findsOneWidget);
      await t.tap(find.text('已读状态同步失败，点击重试'));
      await t.pumpAndSettle();
      expect(box.unread, 0);
      expect(reads, 2);
    },
  );

  testWidgets('new notices stay unread while browsing older cards', (t) async {
    int latest = 20, read = 20;
    final box = SystemInbox(
      owner,
      request: (q) async {
        if (q['op'] == 'read') {
          read = q['through'] as int;
          return page(latest, read, []);
        }
        return page(latest, read, List.generate(20, (i) => latest - i));
      },
    );
    addTearDown(box.dispose);
    await t.pumpWidget(
      MaterialApp(theme: AppTheme.light, home: SystemNoticePage(box)),
    );
    await t.pumpAndSettle();
    await t.drag(find.byType(ListView), const Offset(0, 350));
    await t.pumpAndSettle();
    latest++;
    await box.refresh();
    await t.pumpAndSettle();
    expect(read, 20);
    await t.tap(find.text('1 条新通知'));
    await t.pumpAndSettle();
    expect(read, 21);
    await t.pumpWidget(const SizedBox.shrink());
    expect(box.rows.length, 1);
  });
  testWidgets('a background conversation does not read hidden notices', (
    t,
  ) async {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    final box = SystemInbox(
      owner,
      request: (q) async =>
          q['op'] == 'list' ? page(1, 0, [1]) : page(1, 1, []),
    );
    addTearDown(box.dispose);
    await t.pumpWidget(MaterialApp(home: SystemNoticePage(box)));
    await t.pumpAndSettle();
    expect(box.unread, 1);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await box.refresh();
    await t.pumpAndSettle();
    expect(box.unread, 0);
  });
}

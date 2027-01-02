import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_base/core/notifications/push_delivery.dart';

void main() {
  const dm = {
    'eventType': 'privateMessage',
    'senderId': '42',
    'sessionId': '42_17',
  };
  test('极光 Android 外层与内层 Map、JSON 点击都打开同一位好友', () {
    for (final input in [
      dm,
      {'extras': dm},
      {
        'extras': {'cn.jpush.android.EXTRA': dm},
      },
      {
        'extras': jsonEncode({'cn.jpush.android.EXTRA': jsonEncode(dm)}),
      },
      {'n_extras': jsonEncode(dm)},
    ]) {
      final target = pushChatDestination(pushPayload(input), '17');
      expect(target?.route, '/chatDialog');
      expect(target?.arguments, '42');
    }
  });
  test('群通知以群号路由，忽略发送者作为会话目标', () {
    final target = pushChatDestination(
      pushPayload({
        'extras': {
          'cn.jpush.android.EXTRA': {
            'eventType': 'groupMessage',
            'senderId': '42',
            'groupId': '371',
            'groupName': '研发',
          },
        },
      }),
      '17',
    );
    expect(target?.route, '/groupChatDialog');
    expect(target?.arguments, {'groupId': 371, 'groupName': '研发'});
    expect(target?.key, 'group:371');
  });
  test('拒绝账号错配、自己、空群、无效字段与错误 JSON', () {
    for (final input in [
      null,
      '{',
      {'extras': '[]'},
      {'eventType': 'privateMessage', 'senderId': '17'},
      {'eventType': 'privateMessage', 'senderId': '../42'},
      {'eventType': 'groupMessage', 'groupId': 0},
      {...dm, 'sessionId': '22_42'},
      {...dm, 'recipientId': '22'},
    ]) {
      expect(pushChatDestination(pushPayload(input), '17'), isNull);
    }
    expect(pushChatDestination(dm, ''), isNull);
  });
  test('后台重连重注册保持后台，重复生命周期通知只上报一次', () async {
    final writes = <(bool, bool)>[];
    final sync = PushStateSync((state, full) async {
      writes.add((state, full));
      return true;
    });
    await sync.update(true);
    await sync.update(false);
    await sync.update(false);
    await sync.update(false, register: true);
    expect(writes, [(true, true), (false, false), (false, true)]);
    sync.close();
  });
  test('慢注册不会覆盖随后到来的后台状态', () async {
    final first = Completer<bool>();
    final writes = <bool>[];
    final sync = PushStateSync((state, full) async {
      writes.add(state);
      return writes.length == 1 ? first.future : true;
    });
    final done = sync.update(true);
    unawaited(sync.update(false));
    unawaited(sync.update(false));
    expect(writes, [true]);
    first.complete(true);
    await done;
    expect(writes, [true, false]);
    sync.close();
  });
  test('快速来回切换只发送最终状态', () async {
    final first = Completer<bool>();
    final writes = <bool>[];
    final sync = PushStateSync((state, full) {
      writes.add(state);
      return first.future;
    });
    final done = sync.update(true);
    unawaited(sync.update(false));
    unawaited(sync.update(true));
    first.complete(true);
    await done;
    expect(writes, [true]);
    sync.close();
  });
  testWidgets('断网最多补偿两次，退出后取消重试', (tester) async {
    int calls = 0;
    final sync = PushStateSync((state, full) async {
      calls++;
      return false;
    });
    await sync.update(false);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 6));
    await tester.pump(const Duration(minutes: 1));
    expect(calls, 3);
    await sync.update(true);
    sync.close();
    await tester.pump(const Duration(minutes: 1));
    expect(calls, 4);
  });
  testWidgets('后台状态补偿不会覆盖恢复前台后的状态', (tester) async {
    final writes = <bool>[];
    final sync = PushStateSync((state, full) async {
      writes.add(state);
      return state;
    });
    await sync.update(false);
    await sync.update(true);
    await tester.pump(const Duration(seconds: 10));
    expect(writes, [false, true]);
    sync.close();
  });
  testWidgets('前台定时续期，后台和注销后停止，恢复时立即上报', (t) async {
    final calls = <(bool, bool)>[];
    final sync = PushStateSync((fg, full) async {
      calls.add((fg, full));
      return true;
    }, renewForeground: true);
    await sync.update(true);
    await t.pump(const Duration(seconds: 35));
    await sync.update(false);
    await t.pump(const Duration(minutes: 2));
    expect(calls, [(true, true), (true, true), (false, false)]);
    await sync.update(true);
    await t.pump(const Duration(seconds: 35));
    sync.close();
    await t.pump(const Duration(minutes: 2));
    expect(calls.skip(3), [(true, false), (true, true)]);
  });
  test('APNs 的 extras 可解析私聊和群聊入口', () {
    final dm = pushPayload({
      'aps': {'alert': 'notice'},
      'extras': {
        'eventType': 'privateMessage',
        'senderId': '17',
        'sessionId': '17_42',
      },
    });
    expect(pushChatDestination(dm, '42')?.key, '17');
    final group = pushPayload({
      'extras': {'eventType': 'groupMessage', 'groupId': 9},
    });
    expect(pushChatDestination(group, '42')?.key, 'group:9');
  });
}

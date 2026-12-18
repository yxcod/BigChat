import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_base/features/games/arena_pick.dart';
import 'package:flutter_base/features/games/game_room.dart';
import 'package:flutter_base/features/games/game_session.dart';
import 'package:flutter_test/flutter_test.dart';

GameRoom room({
  int? ms = 60000,
  int mine = 0,
  int? peer = 1,
  bool locked = false,
  bool peerLock = false,
}) => GameRoom({
  'roomId': 'test',
  'phase': 'waiting',
  'game': 'arena',
  if (ms != null && peer != null) 'pickRemainingMs': ms,
  'players': [
    if (peer != null) {'user': 'host', 'ready': peerLock, 'fighter': peer},
    {'user': 'guest', 'ready': locked, 'fighter': mine},
  ],
});

void main() {
  late List<(String, int)> sent;
  late Future<bool> Function(String, GameData) send;
  setUp(() {
    GameSession.current
      ..owner = 'guest'
      ..game = BuiltInGame.catalog['arena'];
    sent = [];
    send = (op, fields) async {
      sent.add((op, fields['fighter'] as int));
      return true;
    };
  });
  tearDown(GameSession.current.clear);
  Widget build(GameRoom snapshot) => MaterialApp(
    home: Scaffold(
      body: ArenaPick(
        room: snapshot,
        owner: 'guest',
        busy: false,
        command: send,
        onInvite: () {},
        onChat: () {},
        onHistory: () {},
        onLeave: () {},
      ),
    ),
  );
  Finder tile(int id, {bool peer = false}) =>
      find.byKey(ValueKey('pick-${peer ? "peer" : "me"}-$id'));

  testWidgets('Shen is selectable only when the room supports both peers', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(568, 320));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(build(room()));
    expect(tile(8), findsNothing);
    await tester.pumpWidget(
      build(GameRoom({...room(peer: 8).data, 'arenaMusic': 2, 'arenaShen': 2})),
    );
    expect(tile(8, peer: true), findsOneWidget);
    await tester.tap(tile(8));
    await tester.pump();
    expect(sent, [('fighter', 8)]);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Feiling needs both peers and fits the roster', (tester) async {
    await tester.binding.setSurfaceSize(const Size(568, 320));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(build(room()));
    expect(tile(9), findsNothing);
    await tester.pumpWidget(
      build(
        GameRoom({
          ...room(peer: 9).data,
          'arenaMusic': 2,
          'arenaShen': 2,
          'arenaLing': 1,
        }),
      ),
    );
    expect(tile(9, peer: true), findsOneWidget);
    await tester.tap(tile(9));
    await tester.pump();
    expect(sent, [('fighter', 9)]);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Qianji needs both peers and fits the ten-fighter deck', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(568, 320));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(build(room()));
    expect(tile(10), findsNothing);
    await tester.pumpWidget(
      build(
        GameRoom({
          ...room(peer: 10).data,
          'arenaMusic': 2,
          'arenaShen': 2,
          'arenaLing': 1,
          'arenaQian': 1,
        }),
      ),
    );
    expect(tile(10, peer: true), findsOneWidget);
    for (final side in [true, false]) {
      expect(tile(6, peer: side), findsNothing);
      for (final hero in ArenaFighter.playable) {
        expect(tile(hero.index, peer: side).hitTestable(), findsOneWidget);
      }
    }
    await tester.tap(tile(10));
    await tester.pump();
    expect(sent, [('fighter', 10)]);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Mengli is selectable only when the room supports both peers', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(568, 320));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(build(room()));
    expect(tile(7), findsNothing);
    await tester.pumpWidget(
      build(GameRoom({...room(peer: 7).data, 'arenaMusic': 2})),
    );
    expect(tile(7, peer: true), findsOneWidget);
    await tester.tap(tile(7));
    await tester.pump();
    expect(sent, [('fighter', 7)]);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('mirrored peer selection is read-only and changes on room push', (
    tester,
  ) async {
    await tester.pumpWidget(build(room()));
    expect(find.text('60'), findsOneWidget);
    expect(tile(6), findsNothing);
    expect(tile(6, peer: true), findsNothing);
    for (var i = 0; i < 6; i++) {
      expect(tester.getCenter(tile(i)).dx, lessThan(400));
      expect(tester.getCenter(tile(i, peer: true)).dx, greaterThan(400));
    }
    await tester.tap(tile(5, peer: true));
    expect(sent, isEmpty);
    await tester.pumpWidget(build(room(peer: 5, ms: 9000, peerLock: true)));
    expect(find.text('9'), findsOneWidget);
    expect(find.text('已锁定'), findsOneWidget);
    expect(tester.getCenter(find.text('化劲反击')).dx, greaterThan(400));
    await tester.pumpWidget(build(room(peer: 0, ms: 8000)));
    expect(find.text('近身突进'), findsNWidgets(2));
    await tester.pumpWidget(build(room(peer: null)));
    expect(find.text('邀请好友或群聊'), findsOneWidget);
    expect(find.text('等待对手'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.pumpWidget(build(room(peer: 3)));
    expect(find.text('60'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final legacy in [true, false]) {
    testWidgets('rapid previews lock only the last tap, legacy=$legacy', (
      tester,
    ) async {
      final first = Completer<bool>();
      final record = send;
      send = (op, fields) {
        final result = record(op, fields);
        return sent.length == 1 ? first.future : result;
      };
      await tester.pumpWidget(build(room(ms: legacy ? null : 50000)));
      for (final id in [2, 3, 5]) {
        await tester.tap(tile(id));
        await tester.pump();
      }
      expect(find.text('化劲反击'), findsOneWidget);
      expect(sent, [('fighter', 2)]);
      await tester.tap(find.text('锁定英雄'));
      await tester.pump();
      await tester.tap(tile(4));
      first.complete(true);
      await tester.pump();
      expect(sent, [('fighter', 2), if (legacy) ('fighter', 5), ('ready', 5)]);
      await tester.pumpWidget(build(room(mine: 5, locked: true)));
      expect(find.text('已锁定无忧，等待对方确认'), findsOneWidget);
      await tester.tap(tile(4));
      expect(sent.last, ('ready', 5));
      expect(find.text('锁定英雄'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('zero time ignores late taps and waits for server start', (
    tester,
  ) async {
    await tester.pumpWidget(build(room(ms: 0)));
    await tester.tap(tile(2));
    expect(sent, isEmpty);
    expect(find.text('0'), findsOneWidget);
  });

  testWidgets('controls fit small phones, tall screens and rotation', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final size in [
      const Size(568, 320),
      const Size(640, 300),
      const Size(844, 390),
      const Size(932, 430),
      const Size(320, 568),
    ]) {
      await tester.binding.setSurfaceSize(size);
      for (final peer in [null, 1]) {
        await tester.pumpWidget(build(room(peer: peer)));
        expect(find.text('锁定英雄').hitTestable(), findsOneWidget);
        expect(find.text('聊天').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';

import 'package:flutter/material.dart';
import 'package:flutter_base/features/games/game_room.dart';
import 'package:flutter_base/features/games/game_runtime.dart';
import 'package:flutter_base/features/games/game_title_page.dart';
import 'package:flutter_base/features/star_shop/skin.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'local snapshots are scoped to one owner, independent of ports and cloud state',
    () {
      expect(
        GameRuntime.guestSlot('alice', 0),
        isNot(GameRuntime.guestSlot('bob', 0)),
      );
      expect(
        GameRuntime.guestSlot('alice', 0),
        isNot(GameRuntime.guestSlot('alice', 1)),
      );
      expect(
        GameRuntime.guestSlot(null, 0),
        isNot(GameRuntime.guestSlot('guest', 0)),
      );
      const body = '{"version":2,"rev":17}';
      final text = '$body\n${sha256.convert(utf8.encode(body))}';
      expect(GameRuntime.guestRevision(text), 17);
      expect(GameRuntime.guestRevision(text.replaceFirst('17', '18')), -1);
      expect(GameRuntime.guestRevision('truncated'), -1);
      expect(GameRuntime.guestRevision(null), -1);
    },
  );
  test(
    'native hunter session is scoped to one owner, origin and game operation',
    () {
      bool accept({
        String path = '/api/points',
        String? origin = 'http://127.0.0.1:9955',
        String active = 'alice',
        String auth = 'Bearer qx.test',
        String op = 'hunter',
        String account = 'alice',
      }) => GameRuntime.acceptsHunterSession(
        path: path,
        origin: origin,
        port: 9955,
        owner: 'alice',
        active: active,
        key: 'test',
        authorization: auth,
        body: {'account': account, 'op': op},
      );
      expect(accept(), isTrue);
      expect(accept(origin: null), isFalse);
      expect(accept(origin: 'http://127.0.0.1:9999'), isFalse);
      expect(accept(path: '/api/user/login'), isFalse);
      expect(accept(active: 'bob'), isFalse);
      expect(accept(account: 'bob'), isFalse);
      expect(accept(op: 'send'), isFalse);
      expect(accept(auth: 'Bearer qx.wrong'), isFalse);
    },
  );
  test(
    'bug_hunter is registered in BuiltInGame catalog with expected metadata',
    () {
      final game = BuiltInGame.catalog['bug_hunter'];
      expect(game, isNotNull);
      expect(game!.name, '消灭 BUG');
      expect(game.venue, '战场');
      expect(game.landscape, isTrue);
      expect(game.standalone, isTrue);
      expect(game.supportsHistory, isFalse);
    },
  );

  test(
    'GameRuntime bug_hunter API proxy allowlist enforces exact endpoints',
    () {
      expect(GameRuntime.isBugHunterApiProxyPath('/api/games/content'), isTrue);
      expect(GameRuntime.isBugHunterApiProxyPath('/api/user/login'), isTrue);
      expect(GameRuntime.isBugHunterApiProxyPath('/api/points'), isTrue);
      expect(GameRuntime.isBugHunterApiProxyPath('/api/admin/v1'), isFalse);
      expect(GameRuntime.isBugHunterApiProxyPath('/api/chat'), isFalse);
      expect(
        GameRuntime.isBugHunterApiProxyPath('/api/points/../admin'),
        isFalse,
      );
      expect(GameRuntime.isBugHunterApiProxyPath(''), isFalse);
    },
  );

  test('bundled BugHunter web assets exist and pubspec declares directory', () {
    final html = File('assets/games/bug_hunter/game.html');
    final pck = File('assets/games/bug_hunter/game.pck');
    expect(
      File('assets/games/bug_hunter/cover.webp').lengthSync(),
      greaterThan(0),
    );
    expect(html.existsSync(), isTrue);
    expect(pck.existsSync(), isTrue);
    final shell = html.readAsStringSync();
    expect(shell, contains('window.bugHunterReady'));
    expect(shell, contains('window.hunterRotate'));
    expect(shell, contains("window.addEventListener('resize', resizeGame)"));
    expect(shell, contains('"game.pck":${pck.lengthSync()}'));
    expect(shell, isNot(contains('}).then(() =>')));
    expect(html.lengthSync(), greaterThan(500));
    expect(pck.lengthSync(), greaterThan(100000));
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec.contains('assets/games/bug_hunter/'), isTrue);
  });

  testWidgets('BugHunter title page renders cleanly and launches solo mode', (
    tester,
  ) async {
    String? launchedMode;
    final game = BuiltInGame.catalog['bug_hunter']!;
    await tester.pumpWidget(
      MaterialApp(
        home: GameTitlePage(
          game: game,
          onPlay: (_, mode) async {
            launchedMode = mode;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final size in const [Size(430, 932), Size(568, 320), Size(932, 430)]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpAndSettle();
      final enter = tester.getRect(find.text('进入星际远征'));
      expect((Offset.zero & size).contains(enter.center), isTrue);
      expect(enter.overlaps(tester.getRect(find.byTooltip('返回游戏列表'))), isFalse);
      expect(tester.takeException(), isNull);
    }
    expect(find.text('十章三难度'), findsNothing);
    expect(find.bySemanticsLabel('消灭 BUG · 星伴远征'), findsOneWidget);
    expect(find.text('进入星际远征'), findsOneWidget);
    expect(find.text('联网对战'), findsNothing);
    await tester.tap(find.text('进入星际远征'));
    await tester.pumpAndSettle();
    expect(launchedMode, 'solo');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'TapSparkles is suppressed across all built-in game title screens and restored on exit',
    (tester) async {
      expect(TapSparkles.isSuppressed, isFalse);
      for (final id in ['bug_hunter', 'xiangqi', 'gomoku', 'mahjong', 'arena']) {
        final game = BuiltInGame.catalog[id]!;
        await tester.pumpWidget(
          MaterialApp(
            home: GameTitlePage(game: game, onPlay: (_, _) async {}),
          ),
        );
        await tester.pump();
        expect(
          TapSparkles.isSuppressed,
          isTrue,
          reason: '$id title page should suppress suite tap sparkles',
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        expect(
          TapSparkles.isSuppressed,
          isFalse,
          reason: 'disposing $id title page should restore tap sparkles',
        );
      }
    },
  );
}

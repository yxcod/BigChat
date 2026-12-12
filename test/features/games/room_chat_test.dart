import 'package:flutter/material.dart';
import 'package:flutter_base/features/games/game_room.dart';
import 'package:flutter_base/features/games/game_session.dart';
import 'package:flutter_base/features/games/room_chat.dart';
import 'package:flutter_base/model/userInfoModel.dart';
import 'package:flutter_base/utils/gloabl.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  GameRoom snapshot(
    int revision, {
    String phase = 'playing',
    List chat = const [],
    GameData state = const {},
  }) => GameRoom({
    'roomId': 'room',
    'game': 'xiangqi',
    'revision': revision,
    'count': 2,
    'capacity': 2,
    'players': [
      {'user': 'me', 'ready': true},
      {'user': 'friend42', 'ready': true},
    ],
    'state': state,
    'phase': phase,
    'chat': chat,
  });

  test('closed games preserve the board and waiting rooms stay outside it', () {
    expect(
      snapshot(
        4,
        phase: 'closed',
        state: {
          'moves': [
            {'from': 64, 'to': 67},
          ],
        },
      ).hasBoard,
      isTrue,
    );
    expect(
      snapshot(5, phase: 'closed', state: {'started': true}).hasBoard,
      isTrue,
    );
    expect(
      snapshot(6, phase: 'closed', state: {'started': false}).hasBoard,
      isFalse,
    );
    expect(snapshot(7, phase: 'closed').readOnly, isTrue);
  });

  test('preview ignores repeated snapshots and keeps identical new lines', () {
    final old = snapshot(
      32,
      chat: List.generate(
        30,
        (i) => {'user': 'friend42', 'text': '你好', 'id': i + 3},
      ),
    );
    final message = {'user': 'friend42', 'text': '你好', 'id': 33};
    final next = snapshot(33, chat: [...old.chat.skip(1), message]);
    expect(next.incomingSince(old, 'me'), message);
    expect(snapshot(34, chat: next.chat).incomingSince(next, 'me'), isNull);
    expect(
      snapshot(
        34,
        chat: [
          {'user': 'me', 'text': '你好', 'id': 34},
        ],
      ).incomingSince(next, 'me'),
      isNull,
    );
  });

  testWidgets(
    'opponent and chat use cached display names, show previews and keep closed room history',
    (tester) async {
      final s = GameSession.current;
      final global = GlobalUtil();
      final before = global.userInfoModel;
      addTearDown(() {
        s.clear();
        global.userInfoModel = before;
      });
      global.userInfoModel = UserInfoModel.formJSON({
        'nickName': '小云',
        'friendListData': [
          {'userName': 'friend42', 'nickName': '清风'},
        ],
      });
      final lines = [
        {'user': 'friend42', 'text': '很长的对话' * 30},
        {'user': 'me', 'text': '收到'},
      ];
      s.owner = 'me';
      s.preview = lines.first;
      s.room = snapshot(4, chat: lines);
      await tester.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OpponentStrip(room: s.room!, onChat: () {}),
          ),
        ),
      );
      expect(find.text('清风'), findsOneWidget);
      expect(tester.widget<Text>(find.text(lines.first['text']!)).maxLines, 2);
      s.room = snapshot(5, phase: 'closed', chat: lines);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                OpponentStrip(room: s.room!, onChat: () {}),
                const RoomChat(roomId: 'room'),
              ],
            ),
          ),
        ),
      );
      expect(find.text('对方已离开棋局'), findsNWidgets(2));
      expect(find.text('清风'), findsNWidgets(2));
      expect(find.text('friend42'), findsNothing);
      expect(find.text('收到'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}

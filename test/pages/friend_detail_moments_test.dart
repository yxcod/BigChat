import 'package:flutter/material.dart';
import 'package:flutter_base/core/cache/app_image_cache.dart';
import 'package:flutter_base/features/moments/data/moments_repository.dart';
import 'package:flutter_base/features/moments/domain/moment.dart';
import 'package:flutter_base/pages/friendManage/friendDetailPage.dart';
import 'package:flutter_base/features/user_space/domain/user_space.dart';
import 'package:flutter_base/features/user_space/presentation/space_cover.dart';
import 'package:flutter_base/shared/widgets/user_avatar.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'profile resolves a custom space thumbnail and falls back on failure',
    (tester) async {
      const cover =
          'https://example.com/api/image/download?userName=friend&imageName=sea.jpg&privacy=1';
      await tester.pumpWidget(
        MaterialApp(
          home: FriendDetailPage(
            friendData: const {'userName': 'friend', 'isFriend': true},
            momentsRepository: LocalMomentsRepository(),
            spaceLoader: (_) async => const UserSpaceData(
              ownerUserName: 'friend',
              isOwner: false,
              coverImageUrl: cover,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<SpaceCover>(find.byType(SpaceCover)).imageUrl,
        cover,
      );
      expect(
        find.image(AppImageCache.thumbnailProvider(cover)),
        findsOneWidget,
      );
      expect(
        find.image(const AssetImage(SpaceCover.defaultAsset)),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('new users have a local cover and a default avatar', (
    tester,
  ) async {
    for (final marker in [
      '',
      'init',
      '👤',
      'https://example.com/image?imageName=init',
    ]) {
      expect(UserAvatar.isDefault(marker), isTrue);
    }
    expect(
      UserAvatar.isDefault('https://example.com/image?imageName=head.jpg'),
      isFalse,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: FriendDetailPage(
          friendData: const {
            'userName': 'new',
            'avatar': 'init',
            'isFriend': true,
          },
          momentsRepository: LocalMomentsRepository(),
          spaceLoader: (_) async =>
              const UserSpaceData(ownerUserName: 'new', isOwner: false),
        ),
      ),
    );
    await tester.pump();
    expect(
      find.image(const AssetImage(SpaceCover.defaultAsset)),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.person_rounded), findsOneWidget);
    expect(find.text('最近玩过'), findsNothing);
  });

  testWidgets(
    'small profile shows one ordered row of known games and keeps actions pinned',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: FriendDetailPage(
            friendData: const {
              'userName': 'friend',
              'nickname': '小李',
              'isFriend': true,
              'remark': '李先生',
              'signature': '你好',
            },
            momentsRepository: LocalMomentsRepository(),
            spaceLoader: (name) async => UserSpaceData(
              ownerUserName: name,
              isOwner: false,
              recentGames: const [
                'mahjong',
                'other',
                'arena',
                'arena',
                'gomoku',
                'xiangqi',
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('李先生'), findsOneWidget);
      expect(find.text('昵称：小李'), findsOneWidget);
      final names = ['全信麻将', '全信对决', '五子棋', '中国象棋'];
      final positions = [
        for (final name in names) tester.getTopLeft(find.text(name)),
      ];
      expect(positions.map((p) => p.dy).toSet(), hasLength(1));
      for (var i = 1; i < 4; i++) {
        expect(positions[i].dx, greaterThan(positions[i - 1].dx));
      }
      final button = tester.getCenter(find.text('发消息'));
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -260),
      );
      await tester.pumpAndSettle();
      expect(tester.getCenter(find.text('发消息')), button);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'profile leaves the moment preview empty when nothing is visible',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: FriendDetailPage(
            friendData: {
              'userName': 'friend',
              'nickname': '小李',
              'avatar': '',
              'isFriend': true,
            },
            momentsRepository: LocalMomentsRepository(),
          ),
        ),
      );
      await tester.pump();

      expect(find.byKey(const Key('friend_moments_section')), findsOneWidget);
      expect(find.text('暂无对你可见的动态'), findsNothing);
    },
  );

  testWidgets('personal profile displays gender and city region', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: FriendDetailPage(
          friendData: const {
            'userName': 'friend',
            'nickname': '小李',
            'avatar': '',
            'gender': 2,
            'region': '广东省 深圳市',
            'isFriend': true,
          },
          momentsRepository: LocalMomentsRepository(),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('女'), findsOneWidget);
    expect(find.text('广东省 深圳市'), findsOneWidget);
  });

  testWidgets('profile keeps location icon and shows unknown without region', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: FriendDetailPage(
          friendData: const {
            'userName': 'friend',
            'nickname': '小李',
            'avatar': '',
            'region': '',
            'isFriend': true,
          },
          momentsRepository: LocalMomentsRepository(),
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('profile_region_icon')), findsOneWidget);
    expect(find.byKey(const Key('profile_region_label')), findsOneWidget);
    expect(find.text('未知'), findsOneWidget);
  });

  testWidgets('profile previews at most six photos and opens friend space', (
    tester,
  ) async {
    final repository = LocalMomentsRepository();
    await repository.publish(
      const MomentDraft(
        authorId: 'friend',
        authorName: '小李',
        authorAvatarUrl: '',
        content: '最近一条动态',
        mediaPaths: [
          'https://example.com/1.jpg',
          'https://example.com/2.jpg',
          'https://example.com/3.jpg',
          'https://example.com/4.jpg',
          'https://example.com/5.jpg',
          'https://example.com/6.jpg',
          'https://example.com/7.jpg',
        ],
        visibility: MomentVisibility.public,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: FriendDetailPage(
          friendData: {
            'userName': 'friend',
            'nickname': '小李',
            'avatar': '',
            'isFriend': true,
          },
          momentsRepository: repository,
        ),
      ),
    );
    await tester.pump();

    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget.key is ValueKey<String> &&
            (widget.key! as ValueKey<String>).value.startsWith(
              'friend_moment_preview_image_',
            ),
      ),
      findsNWidgets(6),
    );

    await tester.tap(find.byKey(const Key('friend_moments_section')));
    await tester.pumpAndSettle();

    expect(find.text('小李的空间'), findsOneWidget);
    expect(find.text('最近一条动态'), findsOneWidget);
    expect(find.byKey(const Key('moment_publish_fab')), findsNothing);
  });

  testWidgets('more button opens the list-style friend settings page', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: FriendDetailPage(
          friendData: {
            'userName': 'friend',
            'nickname': '小李',
            'avatar': '',
            'isFriend': true,
          },
          momentsRepository: LocalMomentsRepository(),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.byIcon(Icons.more_horiz));
    await tester.pumpAndSettle();

    expect(find.text('设置'), findsOneWidget);
    expect(find.text('备注'), findsOneWidget);
    expect(find.byType(PopupMenuButton<String>), findsNothing);
    final deleteHistory = find.text('删除聊天记录');
    final deleteFriend = find.text('删除好友');
    expect(deleteHistory, findsOneWidget);
    expect(deleteFriend, findsOneWidget);
    expect(
      tester.getTopLeft(deleteHistory).dy,
      lessThan(tester.getTopLeft(deleteFriend).dy),
    );
  });

  testWidgets('stranger profile only shows public moments and one add button', (
    tester,
  ) async {
    final repository = LocalMomentsRepository();
    await repository.publish(
      const MomentDraft(
        authorId: 'stranger',
        authorName: '陌生用户',
        authorAvatarUrl: '',
        content: '公开动态',
        mediaPaths: [],
        visibility: MomentVisibility.public,
      ),
    );
    await repository.publish(
      const MomentDraft(
        authorId: 'stranger',
        authorName: '陌生用户',
        authorAvatarUrl: '',
        content: '仅自己可见动态',
        mediaPaths: [],
        visibility: MomentVisibility.private,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: FriendDetailPage(
          friendData: const {
            'userName': 'stranger',
            'nickname': '陌生用户',
            'avatar': '',
            'isFriend': false,
          },
          spaceLoader: (_) async => const UserSpaceData(
            ownerUserName: 'stranger',
            isOwner: false,
            recentGames: ['mahjong'],
          ),
          momentsRepository: repository,
        ),
      ),
    );
    await tester.pump();

    expect(find.text('个人资料'), findsOneWidget);
    expect(find.text('公开动态'), findsOneWidget);
    expect(find.text('仅自己可见动态'), findsNothing);
    expect(find.byKey(const Key('profile_add_friend_button')), findsOneWidget);
    expect(find.text('最近玩过'), findsNothing);
    expect(find.text('发消息'), findsNothing);
    expect(find.text('视频通话'), findsNothing);

    await tester.tap(find.byKey(const Key('friend_moments_section')));
    await tester.pumpAndSettle();
    expect(find.text('公开动态'), findsOneWidget);
    expect(find.text('仅自己可见动态'), findsNothing);
  });
}

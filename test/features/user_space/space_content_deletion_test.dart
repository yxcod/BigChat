import 'package:flutter/material.dart';
import 'package:flutter_base/features/moments/data/moments_repository.dart';
import 'package:flutter_base/features/moments/domain/moment.dart';
import 'package:flutter_base/features/moments/presentation/my_moments_page.dart';
import 'package:flutter_base/features/user_space/data/user_space_repository.dart';
import 'package:flutter_base/features/user_space/domain/user_space.dart';
import 'package:flutter_base/features/user_space/presentation/space_message_management_page.dart';
import 'package:flutter_test/flutter_test.dart';

SpaceGuestbookMessage message(int id, String author) => SpaceGuestbookMessage(
  id: '$id',
  ownerUserName: 'owner',
  authorUserName: author,
  authorNickName: author,
  authorAvatarUrl: '',
  content: '留言内容$id',
  createdAt: DateTime(2026, 12, 24),
);

Future<void> tap(WidgetTester t, Finder finder) async {
  await t.ensureVisible(finder);
  await t.pump();
  await t.tap(finder);
  await t.pump();
  await t.pump(const Duration(milliseconds: 450));
  await t.pump();
}

void main() {
  for (final viewer in ['guest', 'owner']) {
    testWidgets(
      '$viewer can remove authorized comments including ones past the preview',
      (t) async {
        final repo = LocalMomentsRepository();
        var post = await repo.publish(
          const MomentDraft(
            authorId: 'owner',
            authorName: '空间主人',
            authorAvatarUrl: '',
            content: '美好的一天',
            mediaPaths: [],
            visibility: MomentVisibility.public,
          ),
        );
        for (final name in ['owner', 'other', 'third', 'guest']) {
          post = await repo.addComment(
            momentId: post.id,
            userId: name,
            displayName: name,
            content: '评论内容$name',
          );
        }
        final space = InMemoryUserSpaceRepository(currentUserName: viewer);
        await t.pumpWidget(
          MaterialApp(
            home: MyMomentsPage(
              repository: repo,
              spaceRepository: space,
              userId: 'owner',
              displayName: '主人',
              avatarUrl: '',
              allowPublishing: viewer == 'owner',
            ),
          ),
        );
        await t.pumpAndSettle();
        final first = find.byKey(
          ValueKey('comment-actions-${post.comments.first.id}'),
        );
        expect(first, viewer == 'owner' ? findsOneWidget : findsNothing);
        await tap(t, find.text('查看全部 4 条评论'));
        final last = find.byKey(
          ValueKey('moment-comment-${post.comments.last.id}'),
        );
        await t.ensureVisible(last);
        await t.pumpAndSettle();
        await t.longPress(last);
        await t.pumpAndSettle();
        await tap(t, find.text('删除评论'));
        expect(find.text('删除这条评论？'), findsOneWidget);
        await tap(t, find.text('取消'));
        expect(last, findsOneWidget);
        await tap(
          t,
          find.byKey(ValueKey('comment-actions-${post.comments.last.id}')),
        );
        await tap(t, find.text('删除评论'));
        await tap(t, find.byKey(const Key('confirm_space_content_delete')));
        expect(last, findsNothing);
        expect((await repo.fetchOwnMoments('owner')).single.comments.length, 3);
        if (viewer == 'owner') {
          await tap(t, first);
          await tap(t, find.text('删除评论'));
          await tap(t, find.byKey(const Key('confirm_space_content_delete')));
          expect(first, findsNothing);
        } else {
          await expectLater(
            repo.deleteComment(
              momentId: post.id,
              commentId: post.comments.first.id,
              userId: 'guest',
            ),
            throwsStateError,
          );
        }
      },
    );
  }
  testWidgets(
    'visitor opens board, only own message can be removed, cover updates on back',
    (t) async {
      final space = InMemoryUserSpaceRepository(
        currentUserName: 'guest',
        initialData: UserSpaceData(
          ownerUserName: 'owner',
          isOwner: false,
          messages: [message(2, 'other'), message(1, 'guest')],
        ),
      );
      await t.pumpWidget(
        MaterialApp(
          home: MyMomentsPage(
            repository: LocalMomentsRepository(),
            spaceRepository: space,
            userId: 'owner',
            displayName: '主人',
            avatarUrl: '',
            allowPublishing: false,
          ),
        ),
      );
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      await tap(t, find.byKey(const Key('view_space_messages_button')));
      expect(find.byKey(const Key('message-actions-2')), findsNothing);
      await expectLater(space.deleteMessage('2'), throwsStateError);
      await tap(t, find.byKey(const Key('message-actions-1')));
      await tap(t, find.text('删除留言'));
      await tap(t, find.byKey(const Key('confirm_space_content_delete')));
      expect(find.text('留言内容1'), findsNothing);
      expect(find.text('留言内容2'), findsOneWidget);
      await t.pageBack();
      await t.pump();
      await t.pump(const Duration(milliseconds: 450));
      expect(find.byKey(const Key('space-danmaku-1')), findsNothing);
      expect(find.byKey(const Key('space-danmaku-2')), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'owner can swipe to delete with confirmation and cancel under dark theme',
    (t) async {
      t.view.physicalSize = const Size(320, 620);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final space = InMemoryUserSpaceRepository(
        currentUserName: 'owner',
        initialData: UserSpaceData(
          ownerUserName: 'owner',
          isOwner: true,
          messages: [message(1, 'other')],
        ),
      );
      await t.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.4)),
            child: SpaceMessageManagementPage(
              repository: space,
              ownerUserName: 'owner',
              initialMessages: (await space.fetchSpace('owner')).messages,
            ),
          ),
        ),
      );
      final target = find.byKey(const Key('space-message-1'));
      for (final confirm in [false, true]) {
        await t.drag(target, const Offset(-400, 0));
        await t.pumpAndSettle();
        expect(find.text('删除这条留言？'), findsOneWidget);
        await tap(
          t,
          confirm
              ? find.byKey(const Key('confirm_space_content_delete'))
              : find.text('取消'),
        );
        await t.pumpAndSettle();
        expect(target, confirm ? findsNothing : findsOneWidget);
      }
    },
  );
  testWidgets('guest can access own message older than the first 50', (
    t,
  ) async {
    final space = InMemoryUserSpaceRepository(
      currentUserName: 'guest',
      initialData: UserSpaceData(
        ownerUserName: 'owner',
        isOwner: false,
        messages: [
          for (int i = 51; i > 1; i--) message(i, 'other'),
          message(1, 'guest'),
        ],
      ),
    );
    await t.pumpWidget(
      MaterialApp(
        home: SpaceMessageManagementPage(
          repository: space,
          ownerUserName: 'owner',
          initialMessages: (await space.fetchSpace('owner')).messages,
        ),
      ),
    );
    await t.scrollUntilVisible(find.text('查看更早留言'), 450);
    await tap(t, find.text('查看更早留言'));
    await tap(t, find.byKey(const Key('message-actions-1')));
    await tap(t, find.text('删除留言'));
    await tap(t, find.byKey(const Key('confirm_space_content_delete')));
    expect(
      (await space.fetchSpace('owner', beforeMessageId: '2')).messages,
      isEmpty,
    );
  });
}

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_base/features/group_resources/data/group_resource_repository.dart';
import 'package:flutter_base/features/group_resources/domain/group_resource.dart';
import 'package:flutter_base/features/group_resources/presentation/group_resource_list_page.dart';
import 'package:flutter_base/model/groupMemberModel.dart';
import 'package:flutter_base/shared/widgets/user_avatar.dart';
import 'package:flutter_base/utils/gloabl.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('group album offers both photo and video uploads', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: GroupResourceListPage(
          groupId: 8,
          groupName: '测试群',
          type: GroupResourceType.album,
          repository: _EmptyGroupResourceRepository(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('暂无群照片或视频'), findsOneWidget);
    expect(find.text('上传照片或视频'), findsOneWidget);

    await tester.tap(find.text('上传照片或视频'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('group_album_upload_photo')), findsOneWidget);
    expect(find.byKey(const Key('group_album_upload_video')), findsOneWidget);
    expect(find.textContaining('MP4、MOV、M4V'), findsOneWidget);
  });

  testWidgets('cached files remain visible when background refresh fails', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: GroupResourceListPage(
          groupId: 8,
          groupName: '测试群',
          type: GroupResourceType.file,
          repository: _OfflineCachedGroupResourceRepository(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('离线文件.pdf'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('group_resource_actions_2')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('save_group_resource_2')), findsOneWidget);
    expect(find.text('保存文件'), findsOneWidget);
  });

  testWidgets('file upload stays in the list with item progress', (
    tester,
  ) async {
    final repository = _PendingUploadGroupResourceRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: GroupResourceListPage(
          groupId: 8,
          groupName: '测试群',
          type: GroupResourceType.file,
          repository: repository,
          picker: (kind) async => const GroupResourceUploadDraft(
            path: '/tmp/pending-image.jpg',
            name: '待上传照片.jpg',
            size: 1024,
            kind: GroupResourceUploadKind.file,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('上传文件'));
    await tester.pump();

    expect(find.text('待上传照片.jpg'), findsOneWidget);
    expect(find.textContaining('上传中 42%'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);

    repository.completeUpload();
    await tester.pumpAndSettle();

    expect(find.text('待上传照片.jpg'), findsOneWidget);
    expect(find.textContaining('上传中'), findsNothing);
  });

  testWidgets('群相册方案A：照片/视频分类、日期时间轴、上传人展示与筛选', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final now = DateTime.now();
    final yesterday = now.subtract(const Duration(days: 1));
    await tester.pumpWidget(
      MaterialApp(
        home: GroupResourceListPage(
          groupId: 8,
          groupName: '测试群',
          type: GroupResourceType.album,
          repository: _MixedGroupResourceRepository([
            GroupResource(
              id: 11,
              groupId: 8,
              type: GroupResourceType.album,
              originalName: '夜景.mp4',
              mimeType: 'video/mp4',
              fileSize: 8 * 1024 * 1024,
              uploaderId: 'alice',
              createdAt: now,
              canDelete: true,
            ),
            GroupResource(
              id: 12,
              groupId: 8,
              type: GroupResourceType.album,
              originalName: '聚餐合照.jpg',
              mimeType: 'image/jpeg',
              fileSize: 1024 * 1024,
              uploaderId: 'bob',
              createdAt: yesterday,
              canDelete: false,
            ),
          ]),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('全部 2'), findsOneWidget);
    expect(find.text('照片 1'), findsOneWidget);
    expect(find.text('视频 1'), findsOneWidget);
    expect(find.textContaining('今天'), findsOneWidget);
    expect(find.textContaining('昨天'), findsOneWidget);
    expect(find.text('alice'), findsOneWidget);
    expect(find.text('bob'), findsOneWidget);

    // 切换仅看照片
    await tester.tap(find.byKey(const ValueKey('album_filter_photo')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('group_album_card_12')), findsOneWidget);
    expect(find.byKey(const ValueKey('group_album_card_11')), findsNothing);

    // 切回全部并按上传人筛选 alice
    await tester.tap(find.byKey(const ValueKey('album_filter_all')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('group_resource_uploader_filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('uploader_filter_alice')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('group_album_card_11')), findsOneWidget);
    expect(find.byKey(const ValueKey('group_album_card_12')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('群文件方案A：自动文件分类、搜索、彩色后缀徽章、上传人与时间轴', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final now = DateTime.now();
    final yesterday = now.subtract(const Duration(days: 1));
    await tester.pumpWidget(
      MaterialApp(
        home: GroupResourceListPage(
          groupId: 8,
          groupName: '测试群',
          type: GroupResourceType.file,
          repository: _MixedGroupResourceRepository([
            GroupResource(
              id: 21,
              groupId: 8,
              type: GroupResourceType.file,
              originalName: '需求文档.pdf',
              mimeType: 'application/pdf',
              fileSize: 2 * 1024 * 1024,
              uploaderId: 'alice',
              createdAt: now,
              canDelete: true,
            ),
            GroupResource(
              id: 22,
              groupId: 8,
              type: GroupResourceType.file,
              originalName: '团建预算.xlsx',
              mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
              fileSize: 200 * 1024,
              uploaderId: 'bob',
              createdAt: yesterday,
              canDelete: false,
            ),
            GroupResource(
              id: 23,
              groupId: 8,
              type: GroupResourceType.file,
              originalName: '素材合集.zip',
              mimeType: 'application/zip',
              fileSize: 12 * 1024 * 1024,
              uploaderId: 'alice',
              createdAt: yesterday,
              canDelete: true,
            ),
          ]),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('全部 3'), findsOneWidget);
    expect(find.text('文档 1'), findsOneWidget);
    expect(find.text('表格 1'), findsOneWidget);
    expect(find.text('压缩/其他 1'), findsOneWidget);
    expect(find.text('PDF'), findsOneWidget);
    expect(find.text('XLS'), findsOneWidget);
    expect(find.text('ZIP'), findsOneWidget);

    // 仅看表格分类
    await tester.tap(find.byKey(const ValueKey('file_cat_spreadsheet')));
    await tester.pumpAndSettle();
    expect(find.text('团建预算.xlsx'), findsOneWidget);
    expect(find.text('需求文档.pdf'), findsNothing);

    // 切回全部并搜索上传人/文件名
    await tester.tap(find.byKey(const ValueKey('file_cat_all')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('group_file_search')), '素材');
    await tester.pumpAndSettle();
    expect(find.text('素材合集.zip'), findsOneWidget);
    expect(find.text('需求文档.pdf'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('群相册与群文件展示上传者真实用户头像且支持完整URL与成员缓存解析', (tester) async {
    final global = GlobalUtil();
    global.userName = 'u_me';
    global.token = 'tok-avatar-test';
    global.addGroupMembers(77, [
      GroupMemberModel(
        groupId: 77,
        userId: 'u_alice',
        groupNickName: '爱丽丝',
        avatar: 'head_alice_99.jpg',
      ),
      GroupMemberModel(
        groupId: 77,
        userId: 'u_bob',
        groupNickName: '鲍勃',
        avatar: 'https://cdn.example.com/bob.jpg',
      ),
    ]);

    final resolvedAlice = UserAvatar.resolveUserAvatarUrl(
      'u_alice',
      groupId: 77,
    );
    expect(resolvedAlice, contains('userName=u_alice'));
    expect(resolvedAlice, contains('imageName=head_alice_99.jpg'));
    expect(
      UserAvatar.resolveUserAvatarUrl('u_bob', groupId: 77),
      'https://cdn.example.com/bob.jpg',
    );

    final now = DateTime.now();
    await tester.pumpWidget(
      MaterialApp(
        home: GroupResourceListPage(
          groupId: 77,
          groupName: '设计群',
          type: GroupResourceType.album,
          repository: _MixedGroupResourceRepository([
            GroupResource(
              id: 31,
              groupId: 77,
              type: GroupResourceType.album,
              originalName: 'sunset.jpg',
              mimeType: 'image/jpeg',
              fileSize: 2048,
              uploaderId: 'u_alice',
              createdAt: now,
              canDelete: true,
            ),
          ]),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final avatars = tester.widgetList<UserAvatar>(find.byType(UserAvatar));
    expect(avatars, isNotEmpty);
    expect(avatars.first.imageUrl, contains('head_alice_99.jpg'));
    expect(find.text('爱丽丝'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
  });
}

class _MixedGroupResourceRepository extends GroupResourceRepository {
  _MixedGroupResourceRepository(this.items);
  final List<GroupResource> items;

  @override
  List<GroupResource> loadCached(int groupId, GroupResourceType type) => items;

  @override
  Future<List<GroupResource>> list(int groupId, GroupResourceType type) async =>
      items;
}

class _EmptyGroupResourceRepository extends GroupResourceRepository {
  @override
  Future<List<GroupResource>> list(int groupId, GroupResourceType type) async =>
      const [];
}

class _OfflineCachedGroupResourceRepository extends GroupResourceRepository {
  @override
  List<GroupResource> loadCached(int groupId, GroupResourceType type) => [
    GroupResource(
      id: 2,
      groupId: groupId,
      type: type,
      originalName: '离线文件.pdf',
      mimeType: 'application/pdf',
      fileSize: 2048,
      uploaderId: 'owner',
      createdAt: DateTime.fromMillisecondsSinceEpoch(1000),
      canDelete: false,
    ),
  ];

  @override
  Future<List<GroupResource>> list(int groupId, GroupResourceType type) async {
    throw Exception('offline');
  }
}

class _PendingUploadGroupResourceRepository extends GroupResourceRepository {
  final Completer<void> _uploadCompleter = Completer<void>();

  @override
  Future<List<GroupResource>> list(int groupId, GroupResourceType type) async =>
      const [];

  @override
  Future<GroupResource> upload({
    required int groupId,
    required GroupResourceType type,
    required String path,
    required String originalName,
    String? coverPath,
    ProgressCallback? onProgress,
  }) async {
    onProgress?.call(42, 100);
    await _uploadCompleter.future;
    return GroupResource(
      id: 99,
      groupId: groupId,
      type: type,
      originalName: originalName,
      mimeType: 'image/jpeg',
      fileSize: 1024,
      uploaderId: 'owner',
      createdAt: DateTime.fromMillisecondsSinceEpoch(1000),
      canDelete: true,
      localPath: path,
    );
  }

  void completeUpload() => _uploadCompleter.complete();
}

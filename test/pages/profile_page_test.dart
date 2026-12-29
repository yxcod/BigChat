import 'package:flutter/material.dart';
import 'package:flutter_base/app/theme/app_theme.dart';
import 'package:flutter_base/features/moments/domain/moment.dart';
import 'package:flutter_base/model/userInfoModel.dart';
import 'package:flutter_base/pages/mainPages/profilePage.dart';
import 'package:flutter_base/shared/widgets/photo_preview.dart';
import 'package:flutter_base/shared/widgets/user_avatar.dart';
import 'package:flutter_base/utils/gloabl.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('我的页展示紧凑资料、真实动态统计和模糊设置说明', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final profile = UserInfoModel(
      userName: '13800138000',
      nickName: '叶翔',
      avatar: '',
      gender: 1,
      region: '浙江省 杭州市',
      signature: '保持热爱，奔赴山海',
      friendListData: const [],
    );
    GlobalUtil().userName = '13800138000';
    GlobalUtil().userInfoModel = profile;

    final moments = [
      _moment(id: '1', likeCount: 8),
      _moment(id: '2', likeCount: 3),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: ProfilePage(
          initialProfile: profile,
          initialMoments: moments,
          autoLoad: false,
        ),
      ),
    );
    await tester.pump();

    expect(find.text('我的'), findsOneWidget);
    expect(find.byKey(const Key('profile_summary_card')), findsOneWidget);
    expect(find.text('编辑资料'), findsNothing);
    expect(find.text('账号：13800138000'), findsOneWidget);
    expect(find.text('男 · 浙江省 杭州市'), findsOneWidget);
    expect(find.text('保持热爱，奔赴山海'), findsOneWidget);
    expect(find.byKey(const Key('my_space_card')), findsOneWidget);
    expect(find.text('动态 2 · 获赞 11'), findsOneWidget);
    expect(find.text('进入空间'), findsNothing);
    expect(find.text('还没有带图片的动态'), findsNothing);
    expect(find.byIcon(Icons.photo_outlined), findsNothing);
    expect(find.text('偏好设置与更多'), findsOneWidget);
    expect(find.text('关于全信'), findsOneWidget);
    expect(find.text('资料编辑'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('游戏'));
    expect(
      tester.getTopLeft(find.text('游戏')).dy,
      lessThan(tester.getTopLeft(find.text('设置')).dy),
    );
    await tester.tap(find.text('游戏'));
    await tester.pumpAndSettle();
    expect(find.text('五子棋'), findsOneWidget);
  });

  testWidgets('小屏下点击头像、资料文字或卡片留白都能编辑并刷新资料', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    GlobalUtil().userName = '13800138000';
    UserInfoModel profile(String name) => UserInfoModel(
      userName: '13800138000',
      nickName: name,
      avatar: '',
      signature: '签名',
      gender: 1,
      region: '杭州',
      friendListData: const [],
    );
    const name = '一个很长很长很长很长的昵称';
    await tester.pumpWidget(
      MaterialApp(
        home: ProfilePage(
          initialProfile: profile(name),
          autoLoad: false,
          profileLoader: (_) async => profile('新昵称'),
        ),
        routes: {
          '/ProfileEditPage': (_) => const Scaffold(body: Text('资料编辑页')),
        },
      ),
    );
    final card = find.byKey(const Key('profile_summary_card'));
    var expectedName = name;
    for (final point in [
      tester.getCenter(find.byType(UserAvatar)),
      tester.getCenter(find.text('签名')),
      tester.getTopLeft(card) + const Offset(24, 8),
    ]) {
      await tester.tapAt(point);
      await tester.pumpAndSettle();
      final editor = find.text('资料编辑页');
      expect(editor, findsOneWidget);
      expect(ModalRoute.of(tester.element(editor))!.settings.arguments, {
        'nickName': expectedName,
        'signature': '签名',
        'gender': 1,
        'region': '杭州',
      });
      Navigator.of(tester.element(editor)).pop();
      await tester.pumpAndSettle();
      expect(find.text('新昵称'), findsOneWidget);
      expectedName = '新昵称';
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('空空间和纯视频收起预览区，有照片时只展示图片', (tester) async {
    Future<double> spaceHeight(List<String> media) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ProfilePage(
            key: UniqueKey(),
            initialMoments: [
              if (media.isNotEmpty)
                _moment(id: '1', likeCount: 0, media: media),
            ],
            autoLoad: false,
          ),
        ),
      );
      return tester.getSize(find.byKey(const Key('my_space_card'))).height;
    }

    final empty = await spaceHeight([]);
    expect(await spaceHeight(['a.mp4']), empty);
    expect(find.text('还没有带图片的动态'), findsNothing);
    expect(find.byType(PhotoPreview), findsNothing);
    expect(await spaceHeight(['a.mp4', 'photo.jpg']), greaterThan(empty));
    expect(find.byType(PhotoPreview), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Moment _moment({
  required String id,
  required int likeCount,
  List<String> media = const [],
}) {
  return Moment(
    id: id,
    authorId: '13800138000',
    authorName: '叶翔',
    authorAvatarUrl: '',
    content: '动态$id',
    mediaPaths: media,
    createdAt: DateTime(2026, 8, 25),
    visibility: MomentVisibility.public,
    location: null,
    likeCount: likeCount,
    isLiked: false,
    comments: const [],
  );
}

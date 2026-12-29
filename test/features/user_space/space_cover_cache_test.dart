import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_base/core/cache/app_image_cache.dart';
import 'package:flutter_base/features/moments/application/moment_notification_center.dart';
import 'package:flutter_base/features/moments/data/moments_repository.dart';
import 'package:flutter_base/features/moments/domain/moment.dart';
import 'package:flutter_base/features/moments/presentation/my_moments_page.dart';
import 'package:flutter_base/features/user_space/data/user_space_repository.dart';
import 'package:flutter_base/features/user_space/presentation/space_cover.dart';
import 'package:flutter_base/utils/gloabl.dart';
import 'package:flutter_base/utils/storageUtil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/photo_cache.dart';

class _Api implements UserSpaceApiClient {
  final detail = Completer<Map<String, dynamic>>();
  @override
  Future<Map<String, dynamic>> post(
    String path,
    Map<String, dynamic> data,
  ) async {
    if (path.endsWith('/detail')) return detail.future;
    return _response(data['coverImageUrl'] as String);
  }
}

Map<String, dynamic> _response(String cover) => {
  'code': 100,
  'data': {'ownerUserName': 'owner', 'isOwner': true, 'coverImageUrl': cover},
};

class _NoNotifications extends MomentNotificationCenter {
  @override
  Future<void> initialize({bool refreshFromServer = true}) async {}
}

class _SlowSnapshot extends LocalMomentsRepository
    implements CachedMomentsReader {
  final pending = Completer<List<Moment>>();
  bool started = false;
  @override
  Future<List<Moment>> loadCachedMoments(String userId, {int? maxItems}) =>
      pending.future;
  @override
  Future<List<Moment>> fetchOwnMoments(String userId) async {
    started = true;
    return const [];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final global = GlobalUtil();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await StorageUtil.init();
  });
  setUp(() async {
    await StorageUtil.clear();
    global.userName = 'owner';
    global.token = 'test';
  });
  tearDown(global.resetSessionState);

  for (final original in [false, true]) {
    testWidgets('封面首帧复用${original ? "原图" : "缩略图"}，刷新离线不回退默认图', (tester) async {
      final requests = installPhotoCache();
      final api = _Api();
      final repo = ServerUserSpaceRepository(apiClient: api);
      final name = 'cover_$original.jpg';
      final url = global.getImageURL('owner', name);
      if (original) {
        await AppImageCache.manager.putFile(
          url,
          PhotoResponse.bytes,
          key: AppImageCache.cacheKey(url),
        );
      }
      final notices = _NoNotifications();
      final moments = _SlowSnapshot();
      Widget page(ServerUserSpaceRepository data) => MaterialApp(
        home: MyMomentsPage(
          userId: 'owner',
          avatarUrl: '',
          displayName: '测试',
          repository: moments,
          spaceRepository: data,
          notificationCenter: notices,
        ),
      );
      final coast = find.image(const AssetImage(SpaceCover.defaultAsset));
      await tester.pumpWidget(page(repo));
      expect(coast, findsNothing);
      expect(moments.started, isTrue);
      moments.pending.complete([
        Moment.fromJson({'id': 'old', 'content': '旧动态', 'authorId': 'owner'}),
      ]);
      api.detail.complete(_response(name));
      await tester.pump();
      await waitForPhoto(tester, () {
        final pixels = find.descendant(
          of: find.byType(SpaceCover),
          matching: find.byType(RawImage),
        );
        return pixels.evaluate().isNotEmpty &&
            tester.widgetList<RawImage>(pixels).every((w) => w.image != null);
      });
      expect(find.text('旧动态'), findsNothing);
      expect(coast, findsNothing);
      expect(
        requests.urls,
        original ? isEmpty : [url],
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      global.token = 'renewed';
      final stalled = _Api();
      await tester.pumpWidget(
        page(ServerUserSpaceRepository(apiClient: stalled)),
      );
      expect(
        tester.widget<SpaceCover>(find.byType(SpaceCover)).imageUrl,
        global.getImageURL('owner', name),
      );
      expect(coast, findsNothing);
      final pixels = find.descendant(
        of: find.byType(SpaceCover),
        matching: find.byType(RawImage),
      );
      expect(
        tester.widgetList<RawImage>(pixels).every((w) => w.image != null),
        isTrue,
      );
      stalled.detail.completeError(Exception('offline'));
      await tester.pump();
      expect(coast, findsNothing);
      expect(
        tester.widgetList<RawImage>(pixels).every((w) => w.image != null),
        isTrue,
      );
      expect(requests.urls, original ? isEmpty : hasLength(1));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(Duration.zero);
    });
  }
  test('只保存自己的文件名，旧响应不能覆盖刚更换的封面，清空后不再恢复', () async {
    final api = _Api();
    final repo = ServerUserSpaceRepository(apiClient: api);
    final old = repo.fetchSpace('owner');
    final url = await repo.updateCover(global.getImageURL('owner', 'new.jpg'));
    api.detail.complete(_response('old.jpg'));
    expect((await old).coverImageUrl, url);
    expect(StorageUtil.getString('space_cover_v1_owner'), 'new.jpg');
    expect(repo.cachedOwnCover('owner'), url);
    global.userName = 'other';
    expect(repo.cachedOwnCover('owner'), isEmpty);
    global.userName = 'owner';
    await repo.updateCover('');
    expect(repo.cachedOwnCover('owner'), isEmpty);
  });
}

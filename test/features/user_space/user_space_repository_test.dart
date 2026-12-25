import 'package:flutter_base/features/user_space/data/user_space_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'older messages use a cursor and deletion trusts only token identity',
    () async {
      final api = _FakeUserSpaceApiClient({
        '/api/space/detail': {
          'code': 100,
          'data': {'ownerUserName': 'owner', 'messages': []},
        },
        '/api/space/message/delete': {'code': 100, 'data': <String, dynamic>{}},
      });
      final repo = ServerUserSpaceRepository(
        apiClient: api,
        currentUserName: 'guest',
      );
      await repo.fetchSpace('owner', beforeMessageId: '43');
      await repo.deleteMessage('42');
      expect(api.requests.first.data['beforeMessageId'], '43');
      expect(api.requests.last.data, {'messageId': '42'});
    },
  );
  test(
    'profile uses a stable cover without loading messages or match data',
    () async {
      final api = _FakeUserSpaceApiClient({
        '/api/space/detail': {
          'code': 100,
          'data': {
            'ownerUserName': 'friend',
            'coverImageUrl': 'coast.jpg',
            'recentGames': ['mahjong', 'arena', 'mahjong', null],
            'messages': [
              {'content': 'private'},
            ],
          },
        },
        '/api/space/played': {'code': 100, 'data': <String, dynamic>{}},
      });
      final repo = ServerUserSpaceRepository(
        apiClient: api,
        coverUrlBuilder: (user, name) => '/$user/$name',
      );
      final profile = await repo.fetchProfile('friend');
      expect(api.requests.single.data['profileOnly'], isTrue);
      expect(profile.messages, isEmpty);
      expect(profile.coverImageUrl, '/friend/coast.jpg');
      expect(profile.recentGames, ['mahjong', 'arena']);
      await repo.recordGame('me', 'mahjong');
      expect(api.requests.last.data, {
        'ownerUserName': 'me',
        'gameId': 'mahjong',
      });
    },
  );

  test(
    'legacy server still supplies the cover without a recent list',
    () async {
      final api = _FakeUserSpaceApiClient({
        '/api/space/detail': {
          'code': 100,
          'data': {'coverImageUrl': 'https://example.com/old.jpg'},
        },
      });
      final profile = await ServerUserSpaceRepository(
        apiClient: api,
      ).fetchProfile('owner');
      expect(profile.coverImageUrl, 'https://example.com/old.jpg');
      expect(profile.recentGames, isEmpty);
    },
  );

  test('server repository maps space details and guestbook messages', () async {
    final api = _FakeUserSpaceApiClient({
      '/api/space/detail': {
        'code': 100,
        'data': {
          'ownerUserName': 'owner',
          'isOwner': false,
          'coverImageUrl': 'https://example.com/cover.jpg',
          'messages': [
            {
              'messageId': 'm1',
              'ownerUserName': 'owner',
              'authorUserName': 'visitor',
              'authorNickName': '叶翔',
              'authorAvatar': 'https://example.com/avatar.jpg',
              'content': '最近怎么样',
              'createdAt': 1777248000000,
            },
          ],
        },
      },
    });

    final space = await ServerUserSpaceRepository(
      apiClient: api,
    ).fetchSpace('owner');

    expect(space.ownerUserName, 'owner');
    expect(space.isOwner, isFalse);
    expect(space.coverImageUrl, 'https://example.com/cover.jpg');
    expect(space.messages.single.authorNickName, '叶翔');
    expect(space.messages.single.content, '最近怎么样');
    expect(api.requests.single.data['messageLimit'], 50);
  });

  test('server repository sends add, cover and delete requests', () async {
    final api = _FakeUserSpaceApiClient({
      '/api/space/updateCover': {
        'code': 100,
        'data': {'coverImageUrl': 'https://example.com/new.jpg'},
      },
      '/api/space/message/add': {
        'code': 100,
        'data': {
          'messageId': 'm2',
          'ownerUserName': 'owner',
          'authorUserName': 'visitor',
          'authorNickName': '访客',
          'authorAvatar': '',
          'content': '你好',
          'createdAt': 1777248000000,
        },
      },
      '/api/space/message/delete': {'code': 100, 'data': <String, dynamic>{}},
    });
    final repository = ServerUserSpaceRepository(apiClient: api);

    expect(
      await repository.updateCover('https://example.com/new.jpg'),
      'https://example.com/new.jpg',
    );
    expect(
      (await repository.addMessage(
        targetUserName: 'owner',
        content: '  你好  ',
      )).content,
      '你好',
    );
    await repository.deleteMessage('m2');

    expect(api.requests[1].data['content'], '你好');
    expect(api.requests[2].data['messageId'], 'm2');
  });

  test('cover references survive renewed download tokens', () async {
    final api = _FakeUserSpaceApiClient({
      '/api/space/detail': {
        'code': 100,
        'data': {
          'ownerUserName': 'owner',
          'isOwner': true,
          'coverImageUrl':
              'https://old.example/api/image/download?key=expired'
              '&userName=owner&imageName=owner_space_cover_1.jpg',
          'messages': <dynamic>[],
        },
      },
      '/api/space/updateCover': {
        'code': 100,
        'data': {'coverImageUrl': 'owner_space_cover_2.jpg'},
      },
    });
    final repository = ServerUserSpaceRepository(
      apiClient: api,
      coverUrlBuilder: (owner, image) => 'current://$owner/$image',
      currentUserName: 'owner',
    );

    final loaded = await repository.fetchSpace('owner');
    final updated = await repository.updateCover(
      'https://old.example/api/image/download?key=expired'
      '&userName=owner&imageName=owner_space_cover_2.jpg',
    );

    expect(loaded.coverImageUrl, 'current://owner/owner_space_cover_1.jpg');
    expect(updated, 'current://owner/owner_space_cover_2.jpg');
    expect(api.requests[1].data['coverImageUrl'], 'owner_space_cover_2.jpg');
  });
}

class _Request {
  const _Request(this.path, this.data);

  final String path;
  final Map<String, dynamic> data;
}

class _FakeUserSpaceApiClient implements UserSpaceApiClient {
  _FakeUserSpaceApiClient(this.responses);

  final Map<String, Map<String, dynamic>> responses;
  final List<_Request> requests = [];

  @override
  Future<Map<String, dynamic>> post(
    String path,
    Map<String, dynamic> data,
  ) async {
    requests.add(_Request(path, data));
    return responses[path]!;
  }
}

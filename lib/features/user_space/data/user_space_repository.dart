import 'dart:async';

import '../../../utils/storageUtil.dart';
import '../../../utils/gloabl.dart';
import '../../../utils/http.dart';
import '../domain/user_space.dart';

typedef SpaceCoverUrlBuilder =
    String Function(String ownerUserName, String imageName);

abstract class UserSpaceRepository {
  String get currentUserName;
  Future<UserSpaceData> fetchSpace(
    String targetUserName, {
    String? beforeMessageId,
  });

  Future<String> updateCover(String coverImageUrl);

  Future<SpaceGuestbookMessage> addMessage({
    required String targetUserName,
    required String content,
  });

  Future<void> deleteMessage(String messageId);
}

abstract class UserSpaceApiClient {
  Future<Map<String, dynamic>> post(String path, Map<String, dynamic> data);
}

class HttpUserSpaceApiClient implements UserSpaceApiClient {
  HttpUserSpaceApiClient({HttpUtil? httpUtil})
    : _httpUtil = httpUtil ?? HttpUtil();

  final HttpUtil _httpUtil;

  @override
  Future<Map<String, dynamic>> post(
    String path,
    Map<String, dynamic> data,
  ) async {
    final response = await _httpUtil.post(path, data: data);
    if (response.data is! Map) {
      throw const UserSpaceApiException('服务器返回格式错误');
    }
    return Map<String, dynamic>.from(response.data as Map);
  }
}

class UserSpaceApiException implements Exception {
  const UserSpaceApiException(this.message, {this.code});

  final String message;
  final int? code;

  @override
  String toString() => message;
}

class ServerUserSpaceRepository implements UserSpaceRepository {
  ServerUserSpaceRepository({
    UserSpaceApiClient? apiClient,
    GlobalUtil? globalUtil,
    SpaceCoverUrlBuilder? coverUrlBuilder,
    String? currentUserName,
  }) : _apiClient = apiClient ?? HttpUserSpaceApiClient(),
       _globalUtil = globalUtil ?? GlobalUtil(),
       _coverUrlBuilder = coverUrlBuilder,
       _currentUserName = currentUserName;

  final UserSpaceApiClient _apiClient;
  final GlobalUtil _globalUtil;
  final SpaceCoverUrlBuilder? _coverUrlBuilder;
  final String? _currentUserName;

  // Only remember our own filename. A visitor must pass the server's
  // visibility check on every visit. Never persist a signed download URL.
  static int _coverRevision = 0;
  String _coverKey(String user) =>
      'space_cover_v1_${Uri.encodeComponent(user)}';

  String cachedOwnCover(String owner) {
    if (owner.isEmpty || owner != _globalUtil.userName) return '';
    final name = StorageUtil.getString(_coverKey(owner)) ?? '';
    return _buildCoverUrl(owner, name);
  }

  Future<void> _rememberCover(String owner, String raw) async {
    if (owner.isEmpty || owner != _globalUtil.userName) return;
    final uri = Uri.tryParse(raw.trim());
    final name = _stableCoverReference(raw);
    final key = _coverKey(owner);
    final previous = StorageUtil.getString(key);
    // Only server image names are portable across logins.
    final sourceOwner = uri?.queryParameters['userName'] ?? owner;
    final valid =
        sourceOwner == owner &&
        uri?.queryParameters['privacy'] != '1' &&
        name.isNotEmpty &&
        !RegExp(r'[/\\:?#&=]').hasMatch(name);
    try {
      if (valid && previous != name) {
        await StorageUtil.setString(key, name);
      } else if (!valid && previous != null) {
        await StorageUtil.remove(key);
      }
    } catch (_) {
      // A failed preference write must not turn a successful upload into an error.
    }
  }

  @override
  String get currentUserName => _currentUserName ?? _globalUtil.userName ?? '';

  @override
  Future<UserSpaceData> fetchSpace(
    String targetUserName, {
    String? beforeMessageId,
  }) => _detail(targetUserName, beforeMessageId: beforeMessageId);

  Future<UserSpaceData> fetchProfile(String targetUserName) =>
      _detail(targetUserName, profileOnly: true);

  Future<void> recordGame(String owner, String gameId) async {
    _requireData(
      await _apiClient.post('/api/space/played', {
        'ownerUserName': owner,
        'gameId': gameId,
      }),
    );
  }

  Future<UserSpaceData> _detail(
    String targetUserName, {
    bool profileOnly = false,
    String? beforeMessageId,
  }) async {
    final revision = _coverRevision;
    final data = _requireData(
      await _apiClient.post('/api/space/detail', {
        'targetUserName': targetUserName,
        'messageLimit': profileOnly ? 1 : 50,
        if (beforeMessageId != null) 'beforeMessageId': beforeMessageId,
        if (profileOnly) 'profileOnly': true,
      }),
    );
    final rawMessages = profileOnly ? null : data['messages'];
    final games = data['recentGames'];
    final ownerUserName = data['ownerUserName']?.toString() ?? targetUserName;
    final rawCover = data['coverImageUrl']?.toString() ?? '';
    final mine =
        ownerUserName == targetUserName &&
        ownerUserName == _globalUtil.userName &&
        data['isOwner'] == true;
    if (mine &&
        revision == _coverRevision &&
        data.containsKey('coverImageUrl')) {
      unawaited(_rememberCover(ownerUserName, rawCover));
    }
    return UserSpaceData(
      ownerUserName: ownerUserName,
      isOwner: data['isOwner'] == true,
      coverImageUrl: mine && revision != _coverRevision
          ? cachedOwnCover(ownerUserName)
          : _resolveCoverUrl(ownerUserName, rawCover),
      recentGames: games is List
          ? games.whereType<String>().toSet().toList(growable: false)
          : const [],
      messages: rawMessages is List
          ? rawMessages
                .whereType<Map>()
                .map((item) => _parseMessage(Map<String, dynamic>.from(item)))
                .toList(growable: false)
          : const [],
    );
  }

  @override
  Future<String> updateCover(String coverImageUrl) async {
    final ownerUserName = _currentUserName ?? _globalUtil.userName ?? '';
    final stableReference = _stableCoverReference(coverImageUrl);
    final data = _requireData(
      await _apiClient.post('/api/space/updateCover', {
        'coverImageUrl': stableReference,
      }),
    );
    final raw = data['coverImageUrl']?.toString() ?? stableReference;
    _coverRevision++;
    await _rememberCover(ownerUserName, raw);
    return _resolveCoverUrl(ownerUserName, raw);
  }

  @override
  Future<SpaceGuestbookMessage> addMessage({
    required String targetUserName,
    required String content,
  }) async {
    final data = _requireData(
      await _apiClient.post('/api/space/message/add', {
        'targetUserName': targetUserName,
        'content': content.trim(),
      }),
    );
    return _parseMessage(data);
  }

  @override
  Future<void> deleteMessage(String messageId) async {
    _requireData(
      await _apiClient.post('/api/space/message/delete', {
        'messageId': messageId,
      }),
    );
  }

  Map<String, dynamic> _requireData(Map<String, dynamic> envelope) {
    final code = _asInt(envelope['code']);
    if (code != 100) {
      throw UserSpaceApiException(
        envelope['message']?.toString() ?? '空间请求失败',
        code: code,
      );
    }
    final data = envelope['data'];
    if (data is! Map) throw const UserSpaceApiException('空间数据格式错误');
    return Map<String, dynamic>.from(data);
  }

  SpaceGuestbookMessage _parseMessage(Map<String, dynamic> json) {
    final author = json['authorUserName']?.toString() ?? '';
    var avatar = json['authorAvatar']?.toString() ?? '';
    if (avatar.isNotEmpty &&
        !avatar.startsWith('http://') &&
        !avatar.startsWith('https://')) {
      try {
        avatar = _globalUtil.getImageURL(author, avatar);
      } catch (_) {
        avatar = '';
      }
    }
    return SpaceGuestbookMessage(
      id: json['messageId']?.toString() ?? '',
      ownerUserName: json['ownerUserName']?.toString() ?? '',
      authorUserName: author,
      authorNickName:
          json['authorNickName']?.toString().trim().isNotEmpty == true
          ? json['authorNickName'].toString().trim()
          : author,
      authorAvatarUrl: avatar,
      content: json['content']?.toString() ?? '',
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        _asInt(json['createdAt']) ?? 0,
      ),
    );
  }

  int? _asInt(Object? value) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '');
  }

  String _stableCoverReference(String rawValue) {
    final value = rawValue.trim();
    if (value.isEmpty) return '';
    final uri = Uri.tryParse(value);
    final imageName = uri?.queryParameters['imageName']?.trim() ?? '';
    return imageName.isEmpty ? value : imageName;
  }

  String _resolveCoverUrl(String ownerUserName, String rawValue) {
    final value = rawValue.trim();
    if (value.isEmpty) return '';
    final uri = Uri.tryParse(value);
    final imageName = uri?.queryParameters['imageName']?.trim() ?? '';
    final storedOwner = uri?.queryParameters['userName']?.trim() ?? '';
    if (imageName.isNotEmpty) {
      return _buildCoverUrl(
        storedOwner.isEmpty ? ownerUserName : storedOwner,
        imageName,
      );
    }
    if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) {
      return value;
    }
    return _buildCoverUrl(ownerUserName, value);
  }

  String _buildCoverUrl(String ownerUserName, String imageName) {
    if (ownerUserName.isEmpty || imageName.isEmpty) return '';
    final builder = _coverUrlBuilder;
    if (builder != null) return builder(ownerUserName, imageName);
    try {
      return _globalUtil.getImageURL(ownerUserName, imageName);
    } catch (_) {
      return '';
    }
  }
}

class InMemoryUserSpaceRepository implements UserSpaceRepository {
  InMemoryUserSpaceRepository({
    this.currentUserName = 'me',
    UserSpaceData? initialData,
  }) : _data = initialData;

  @override
  final String currentUserName;
  UserSpaceData? _data;

  @override
  Future<UserSpaceData> fetchSpace(
    String targetUserName, {
    String? beforeMessageId,
  }) async {
    final data = _data ??= UserSpaceData(
      ownerUserName: targetUserName,
      isOwner: targetUserName == currentUserName,
    );
    final start = beforeMessageId == null
        ? 0
        : data.messages.indexWhere((m) => m.id == beforeMessageId) + 1;
    return data.copyWith(messages: data.messages.skip(start).take(50).toList());
  }

  @override
  Future<String> updateCover(String coverImageUrl) async {
    final data = _data;
    if (data == null || !data.isOwner) throw StateError('无权修改封面');
    _data = data.copyWith(coverImageUrl: coverImageUrl);
    return coverImageUrl;
  }

  @override
  Future<SpaceGuestbookMessage> addMessage({
    required String targetUserName,
    required String content,
  }) async {
    final data = _data ?? await fetchSpace(targetUserName);
    final message = SpaceGuestbookMessage(
      id: '${DateTime.now().microsecondsSinceEpoch}',
      ownerUserName: targetUserName,
      authorUserName: currentUserName,
      authorNickName: currentUserName,
      authorAvatarUrl: '',
      content: content.trim(),
      createdAt: DateTime.now(),
    );
    _data = data.copyWith(messages: [message, ...data.messages]);
    return message;
  }

  @override
  Future<void> deleteMessage(String messageId) async {
    final data = _data;
    if (data == null ||
        !data.messages.any(
          (m) => m.id == messageId && m.canDelete(currentUserName),
        )) {
      throw StateError('留言不存在或无权删除');
    }
    _data = data.copyWith(
      messages: data.messages
          .where((message) => message.id != messageId)
          .toList(growable: false),
    );
  }
}

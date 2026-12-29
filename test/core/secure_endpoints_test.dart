import 'package:dio/dio.dart';
import 'package:flutter_base/core/network/media_capacity.dart';
import 'package:flutter_base/core/cache/app_image_cache.dart';
import 'package:flutter_base/core/config/app_config.dart';
import 'package:flutter_base/core/media/app_media_url.dart';
import 'package:flutter_base/features/group_resources/data/group_resource_repository.dart';
import 'package:flutter_base/utils/gloabl.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('仅全信资源携带会话头，账号切换隔离图片缓存', () {
    AppConfig.sessionToken = () => 'fixture';
    AppConfig.sessionAccount = () => 'A';
    addTearDown(() {
      AppConfig.sessionToken = null;
      AppConfig.sessionAccount = null;
    });
    const url =
        'https://img.quanxinapp.com/api/image/download?imageName=a&userName=B&key=old&key=x';
    expect(AppConfig.mediaHeaders(url)['Authorization'], 'Bearer fixture');
    expect(AppConfig.resourceUrl(url), isNot(contains('key=')));
    expect(
      AppConfig.mediaHeaders(url.replaceFirst('.com', '.com.example.org')),
      isEmpty,
    );
    final first = AppImageCache.cacheKey(url);
    AppConfig.sessionAccount = () => 'B';
    expect(AppImageCache.cacheKey(url), isNot(first));
  });
  test('切换端口后历史媒体只请求所选网关，保留查询串和磁盘标识', () {
    const path = '/api/image/download?imageName=a%2Fb&v=1&v=2';
    for (final oldPort in ['', ':443', ':38471']) {
      final source = 'https://img.quanxinapp.com$oldPort$path';
      final migrated = AppConfig.resourceUrl(source);
      expect(migrated, 'https://app.quanxinapp.com$path');
      expect(
        AppConfig.diskIdentity(migrated),
        'http://45.197.144.95:5555$path',
      );
    }
    expect(AppConfig.website, 'https://www.quanxinapp.com');
    expect(AppConfig.isServer(Uri.parse(AppConfig.website)), isFalse);
    expect(
      AppConfig.isServer(Uri.parse('https://api.quanxinapps.cc:38471')),
      isFalse,
    );
  });
  TestWidgetsFlutterBinding.ensureInitialized();
  test('默认生产入口与目标 Caddy 下载路由一致', () {
    SharedPreferences.setMockInitialValues({});
    final global = GlobalUtil()
      ..token = 'test'
      ..userName = 'tester';
    addTearDown(global.resetSessionState);
    AppConfig.validate();
    expect(global.baseURL, 'https://app.quanxinapp.com');
    final chat = Uri.parse(global.getChatWebSocketURL('甲&乙'));
    expect(chat.scheme, 'wss');
    expect(chat.authority, 'app.quanxinapp.com');
    expect(chat.host, 'app.quanxinapp.com');
    expect(chat.path, '/api/chat');
    expect(chat.queryParameters['userName'], '甲&乙');
    final groups = GroupResourceRepository();
    final urls = {
      global.getImageURL('甲', 'a & b.png', version: 4): 'img',
      global.getVideoURL('甲', 'a.mp4'): 'media',
      global.getAudioURL('甲', 'a.m4a'): 'media',
      global.getFileURL('甲', 'a.pdf'): 'media',
      groups.downloadUrl(4): 'api',
      groups.coverUrl(4): 'api',
    };
    for (final entry in urls.entries) {
      final uri = Uri.parse(entry.key);
      expect(uri.origin, 'https://app.quanxinapp.com');
      expect(AppConfig.isServer(uri), isTrue);
      expect(AppConfig.resourceUrl(entry.key), entry.key);
    }
  });
  test('历史图片升级保留查询串、缩略图参数和原图缓存', () {
    const suffix =
        '/api/image/download?key=a%2Bb&userName=A&imageName=a%20b.jpg&version=7';
    const old = 'http://45.197.144.95:5555$suffix';
    final current = 'https://app.quanxinapp.com$suffix'.replaceFirst(
      'key=a%2Bb&',
      '',
    );
    expect(AppConfig.resourceUrl(old), current);
    expect(AppImageCache.cacheKey(old), AppImageCache.cacheKey(current));
    final thumb = Uri.parse(AppImageCache.thumbnailUrl(old, side: 128));
    expect(thumb.origin, AppConfig.imageBaseUrl);
    expect(thumb.queryParameters['side'], '128');
    expect(thumb.queryParameters.containsKey('key'), isFalse);
    expect(
      AppConfig.resourceUrl(
        'http://api.quanxinapp.com/api/file/download?a=1&a=2',
      ),
      'https://app.quanxinapp.com/api/file/download?a=1&a=2',
    );
    expect(
      privacyAwareMediaUrl(
        'http://45.197.144.95:5555/api/video/download?videoName=a',
        privacy: true,
      ),
      'https://app.quanxinapp.com/api/video/download?videoName=a&privacy=1',
    );
    expect(
      AppConfig.resourceUrl(
        'http://45.197.144.95:5555/api/group/resource/download?resourceId=3',
      ),
      'https://app.quanxinapp.com/api/group/resource/download?resourceId=3',
    );
  });
  test('群资源和文档沿用旧磁盘标识，网络地址仍为 HTTPS', () {
    for (final path in [
      'group/resource/download?resourceId=7',
      'file/download?fileName=a.pdf',
    ]) {
      final old = 'http://45.197.144.95:5555/api/$path';
      final current = AppConfig.resourceUrl(old);
      expect(current, startsWith('https://'));
      expect(AppConfig.diskIdentity(current), old);
      expect(AppImageCache.cacheKey(current), AppImageCache.cacheKey(old));
    }
  });
  test('第三方地址和本地回环不改写、不附加全信认证', () {
    for (final url in [
      'https://img.quanxinapp.com.example.org/api/image/download',
      'http://127.0.0.1:1234/game.html',
      'https://api.quanxinapp.com@other.test/api/audio/download',
      'file:///tmp/a',
      'https://api.quanxinapp.com:444/api/image/download',
    ]) {
      expect(AppConfig.resourceUrl(url), url);
      expect(AppConfig.isServer(Uri.parse(url)), isFalse);
    }
  });

  test('双栈网关保留签名、原始编码、重复参数及历史分片标识', () {
    const path =
        '/api/video/download?videoName=a%2fb&key=1&x=2&x=1&sig=a%2Bb%3d#t=4';
    const old = 'https://media.quanxinapp.com:38471$path';
    const current = 'https://app.quanxinapp.com$path';
    expect(AppConfig.resourceUrl(old), current);
    expect(AppConfig.transferIdentity(current), old);
    expect(AppConfig.driveStorageOrigin, 'https://api.quanxinapp.com:38471');
    for (final path in [
      '/download',
      '/version',
      '/android/2010.apk',
      '/android/patches/2009-2010.patch',
    ]) {
      expect(
        AppConfig.resourceUrl('https://quanxinapp.com:38471$path'),
        'https://www.quanxinapp.com$path',
      );
    }
    for (final path in ['/api/chat', '/api/game']) {
      final newUrl = AppConfig.resourceUrl(
        'wss://api.quanxinapp.com:38471$path?userName=a%2fb',
      );
      expect(newUrl, 'wss://app.quanxinapp.com$path?userName=a%2fb');
      expect(AppConfig.isChatSocket(newUrl), path == '/api/chat');
    }
  });

  test('管理、非业务和伪造域名不改写、不附加凭据', () {
    AppConfig.sessionToken = () => 'fixture';
    addTearDown(() => AppConfig.sessionToken = null);
    for (final url in [
      'https://api.quanxinapp.com:38471/api/admin/login',
      'https://app.quanxinapp.com/api/admin/users',
      'https://app.quanxinapp.com/hello',
      'https://www.quanxinapp.com/api/user/login',
      'https://foo@app.quanxinapp.com/api/image/download',
      'https://media.quanxinapp.com:38471.example.com/api/file/download',
      'http://api.quanxinapp.com:38471/api/file/download',
      'https://quanxinapp.com:38471/api/user/login',
      'https://img.quanxinapp.com:38471/download',
    ]) {
      expect(AppConfig.resourceUrl(url), url);
      expect(AppConfig.mediaHeaders(url), isEmpty);
    }
    expect(AppConfig.isChatSocket('wss://other.test/api/chat'), isFalse);
  });

  test('上传遇到网关 413 时提示文件过大', () {
    final request = RequestOptions(path: '/api/video/upload');
    final error = DioException(
      requestOptions: request,
      response: Response(requestOptions: request, statusCode: 413),
    );
    expect(uploadFailure(error, '发送失败'), contains('单次上传限制'));
  });
}

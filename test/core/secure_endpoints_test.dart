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
  TestWidgetsFlutterBinding.ensureInitialized();
  test('默认生产入口与已部署的 Caddy 下载路由一致', () {
    SharedPreferences.setMockInitialValues({});
    final global = GlobalUtil()
      ..token = 'test'
      ..userName = 'tester';
    addTearDown(global.resetSessionState);
    AppConfig.validate();
    expect(global.baseURL, 'https://api.quanxinapp.com');
    final chat = Uri.parse(global.getChatWebSocketURL('甲&乙'));
    expect(chat.scheme, 'wss');
    expect(chat.host, 'api.quanxinapp.com');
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
      expect(uri.origin, 'https://${entry.value}.quanxinapp.com');
      expect(AppConfig.isServer(uri), isTrue);
      expect(AppConfig.resourceUrl(entry.key), entry.key);
    }
  });
  test('历史图片升级保留查询串、缩略图参数和原图缓存', () {
    const suffix =
        '/api/image/download?key=a%2Bb&userName=A&imageName=a%20b.jpg&version=7';
    const old = 'http://45.197.144.95:5555$suffix';
    final current = 'https://img.quanxinapp.com$suffix'.replaceFirst(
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
      'https://media.quanxinapp.com/api/file/download?a=1&a=2',
    );
    expect(
      privacyAwareMediaUrl(
        'http://45.197.144.95:5555/api/video/download?videoName=a',
        privacy: true,
      ),
      'https://media.quanxinapp.com/api/video/download?videoName=a&privacy=1',
    );
    expect(
      AppConfig.resourceUrl(
        'http://45.197.144.95:5555/api/group/resource/download?resourceId=3',
      ),
      'https://api.quanxinapp.com/api/group/resource/download?resourceId=3',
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
}

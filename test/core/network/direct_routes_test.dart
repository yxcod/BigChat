import 'dart:async';

import 'package:flutter_base/core/config/app_config.dart';
import 'package:flutter_base/core/network/direct_routes.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('网关连续异常时只重新探测一次，启用已验证的业务直连', () async {
    var probes = 0;
    final routes = DirectRoutes(
      probe: (r) async {
        probes++;
        return r == DirectRoute.business;
      },
    );
    final api = Uri.parse('https://app.quanxinapp.com/api/flash');
    await routes.gatewayFailed(api);
    await routes.gatewayFailed(api);
    expect(probes, DirectRoute.values.length);
    expect(routes.uses(DirectRoute.business), isTrue);
    await routes.gatewayFailed(Uri.parse(DirectRoute.business.origin));
    expect(routes.uses(DirectRoute.business), isFalse);
    routes.dispose();
  });
  const cloud = 'https://app.quanxinapp.com';
  const path = '/api/file/download?name=a%2fb&v=1&v=2&sig=a%2Bb%3d';
  const file = '$cloud$path';
  const api = '$cloud/api/user/login';
  const chat = 'wss://app.quanxinapp.com/api/chat?userName=A';
  late DirectRoutes routes;
  String wire(String url) => AppConfig.requestUrl(url, selection: routes);
  setUp(() {
    routes = DirectRoutes(probe: (_) async => true);
  });
  tearDown(() => routes.dispose());

  test('冷启动未验证前走通用线路，成功后按用途选线并保持原查询和缓存键', () async {
    expect(wire(api), api);
    expect(wire(chat), chat);
    await routes.refresh();
    expect(wire(api), 'https://api.quanxinapp.com:38471/api/user/login');
    expect(wire(chat), 'wss://api.quanxinapp.com:38471/api/chat?userName=A');
    expect(AppConfig.isChatSocket(wire(chat)), isTrue);
    expect(
      wire('wss://app.quanxinapp.com/api/game'),
      'wss://api.quanxinapp.com:38471/api/game',
    );
    expect(wire(file), 'https://media.quanxinapp.com:38471$path');
    expect(wire(wire(file)), wire(file));
    expect(AppConfig.diskIdentity(wire(file)), AppConfig.diskIdentity(file));
    for (final type in ['image', 'audio', 'video', 'file']) {
      final url = wire('$cloud/api/$type/download?x=1');
      expect(
        Uri.parse(url).host,
        type == 'image' ? 'img.quanxinapp.com' : 'media.quanxinapp.com',
      );
      expect(AppConfig.isServer(Uri.parse(url)), isTrue);
    }
    for (final url in [
      '$cloud/api/admin/list',
      'https://external.test/api/game',
      'https://www.quanxinapp.com/version',
      'https://app.quanxinapp.com.bad.test/api/user/login',
      'http://127.0.0.1:8080/api/video/download',
    ]) {
      expect(wire(url), url);
      expect(AppConfig.isServer(Uri.parse(url)), isFalse);
    }
  });
  test('直连超时或不可达使用通用线路，媒体与业务独立', () async {
    routes = DirectRoutes(
      probe: (r) async {
        if (r == DirectRoute.business) throw TimeoutException('test');
        return r == DirectRoute.images;
      },
    );
    await routes.refresh();
    expect(wire(api), api);
    expect(wire(chat), chat);
    expect(wire(file), file);
    expect(wire('$cloud/api/image/download'), startsWith('https://img.'));
  });
  test('连接失败只降级对应线路，冷却期间不被定时探测覆盖，手动可重选', () async {
    await routes.refresh();
    routes.failed(Uri.parse(wire(file)));
    await routes.refresh();
    expect(wire(file), file);
    expect(wire(api), isNot(api));
    routes.failed(Uri.parse(wire(chat)));
    expect(wire(api), api);
    await routes.refresh(manual: true);
    expect(wire(file), isNot(file));
    expect(wire(chat), isNot(chat));
  });
  test('切网废弃前一次探测，迟到的成功结果无效', () async {
    final late = Completer<bool>();
    var previous = true;
    routes = DirectRoutes(
      probe: (_) => previous ? late.future : Future.value(false),
    );
    final initial = routes.refresh();
    previous = false;
    await routes.refresh(changed: true);
    late.complete(true);
    await initial;
    expect(routes.networkRevision, 1);
    expect(wire(file), file);
    expect(wire(chat), chat);
  });
}

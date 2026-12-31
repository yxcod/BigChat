import '../network/direct_routes.dart';

class AppConfig {
  const AppConfig._();

  static const environment = String.fromEnvironment(
    'APP_ENV',
    defaultValue: 'production',
  );
  static const website = 'https://www.quanxinapp.com';
  static const _productionApi = 'https://app.quanxinapp.com';
  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: _productionApi,
  );
  // An explicit test server must not send downloads or sockets to production.
  static const _defaultServer = apiBaseUrl == _productionApi;
  static const imageBaseUrl = apiBaseUrl;
  static const mediaBaseUrl = apiBaseUrl;
  static const _socketOverride = String.fromEnvironment('WS_BASE_URL');
  static final webSocketBaseUrl = _socketOverride.isNotEmpty
      ? _socketOverride
      : Uri.parse(apiBaseUrl)
            .replace(scheme: apiBaseUrl.startsWith('https:') ? 'wss' : 'ws')
            .toString();

  static final routes = DirectRoutes();
  static const autoRoute = _defaultServer && _socketOverride == '';

  // Stable URLs remain in chat records and cache keys. Choose the wire
  // destination only when a request is about to start.
  static String requestUrl(String value, {DirectRoutes? selection}) {
    final active = selection ?? routes;
    final canonical = resourceUrl(value);
    if (!autoRoute) return canonical;
    if (canonical.startsWith('$apiBaseUrl/api/')) {
      final uri = Uri.tryParse(canonical);
      if (uri == null || !_businessPath(uri)) return canonical;
      final route = DirectRoute.forPath(uri.path);
      if (active.uses(route)) {
        return route.origin + canonical.substring(apiBaseUrl.length);
      }
    } else if (canonical.startsWith('$webSocketBaseUrl/api/') &&
        active.uses(DirectRoute.business) &&
        const {
          '/api/chat',
          '/api/game',
        }.contains(Uri.tryParse(canonical)?.path)) {
      return 'wss://${DirectRoute.business.authority}${canonical.substring(webSocketBaseUrl.length)}';
    }
    return canonical;
  }

  static String get probeUrl => autoRoute && routes.uses(DirectRoute.business)
      ? '${DirectRoute.business.origin}/hello'
      : '$apiBaseUrl/hello';

  static final _origin = Uri.parse(apiBaseUrl).origin;

  static bool _businessPath(Uri uri) {
    if (!uri.path.startsWith('/api/') || uri.pathSegments.length < 2) {
      return false;
    }
    final service = uri.pathSegments[1].toLowerCase();
    return service.isNotEmpty &&
        service != 'admin' &&
        !service.contains('/') &&
        !service.contains('\\');
  }

  static bool isServer(Uri uri) =>
      (uri.scheme == 'https' || uri.scheme == 'http') &&
      uri.userInfo.isEmpty &&
      uri.host.isNotEmpty &&
      (uri.origin == _origin ||
          (autoRoute && uri.origin == DirectRoute.forPath(uri.path).origin)) &&
      _businessPath(uri);

  static bool isChatSocket(String value) {
    final uri = Uri.tryParse(value);
    final base = Uri.parse(webSocketBaseUrl);
    return uri != null &&
        uri.userInfo.isEmpty &&
        uri.scheme == base.scheme &&
        (uri.authority == base.authority ||
            (autoRoute && uri.authority == DirectRoute.business.authority)) &&
        uri.path == '${base.path}/api/chat';
  }

  static String? Function()? sessionToken;
  static String? Function()? sessionAccount;

  // Memory only. Do not put credentials in media URLs, queue data or cache keys.
  static String? _driveToken, _driveTicket;
  static DateTime? _driveExpiry;
  static void setDriveTicket(String? token, String? ticket) {
    _driveToken = ticket == null ? null : token;
    _driveTicket = ticket;
    _driveExpiry = DateTime.now().add(const Duration(minutes: 30));
  }

  static Map<String, String> driveHeaders(Uri uri, String token) {
    if (!isServer(uri) || _driveTicket == null || _driveToken != token ||
        !DateTime.now().isBefore(_driveExpiry!)) {
      return const {};
    }
    if (uri.path == '/api/drive' || uri.path == '/api/drive/download' ||
        (uri.path == '/api/transfer' && uri.queryParameters['kind'] == 'drive')) {
      return {'X-Drive-Grant': _driveTicket!};
    }
    return const {};
  }

  static Map<String, String> mediaHeaders(String url) {
    final uri = Uri.tryParse(resourceUrl(url));
    if (uri == null || !isServer(uri)) return const {};
    final token = sessionToken?.call();
    return token == null || token.isEmpty
        ? const {}
        : {'Authorization': 'Bearer $token', ...driveHeaders(uri, token)};
  }

  static String downloadBase(String path) => switch (path) {
    '/api/image/download' => imageBaseUrl,
    '/api/video/download' ||
    '/api/audio/download' ||
    '/api/file/download' => mediaBaseUrl,
    _ => apiBaseUrl,
  };

  // Historical origin is only used for recognition and local cache keys.
  static const _legacyAuthority = '45.197.144.95:5555';
  static const _publicHosts = {
    'api.quanxinapp.com',
    'img.quanxinapp.com',
    'media.quanxinapp.com',
  };

  // Replace only the authority. Re-encoding a signed URL can change its query.
  static String resourceUrl(String value) {
    final separator = value.indexOf('://');
    if (separator < 0) return value;
    final start = value.indexOf('/', separator + 3);
    if (start < 0) return value;
    final uri = Uri.tryParse(value);
    if (uri == null || uri.userInfo.isNotEmpty) return value;
    final authority = value.substring(separator + 3, start).toLowerCase();
    if (authority != uri.authority && authority != '${uri.host}:443') {
      return value;
    }
    final tail = value.substring(start);
    if (uri.scheme == 'https' &&
        uri.authority == 'quanxinapp.com:38471' &&
        (uri.path == '/version' ||
            uri.path == '/download' ||
            uri.path.startsWith('/android/'))) {
      return website + tail;
    }
    final oldHost = _publicHosts.contains(uri.host);
    if (uri.scheme == 'wss' &&
        oldHost &&
        uri.port == 38471 &&
        (uri.path == '/api/chat' || uri.path == '/api/game')) {
      return webSocketBaseUrl + tail;
    }
    if (!_businessPath(uri) || !tail.startsWith('/api/')) return value;
    if (uri.scheme == 'https' && oldHost && uri.port == 38471) {
      return apiBaseUrl + tail;
    }

    // Pre-38471 downloads used a retired login key in the query.
    if (!(uri.scheme == 'http' && uri.authority == _legacyAuthority) &&
        !(oldHost &&
            ((uri.scheme == 'https' && uri.port == 443) ||
                (uri.scheme == 'http' && uri.port == 80)))) {
      return value;
    }
    if (!uri.path.endsWith('/download') || !uri.hasQuery) {
      return apiBaseUrl + tail;
    }
    final pairs = uri.query.split('&');
    final kept = pairs.where(
      (pair) => Uri.decodeQueryComponent(pair.split('=').first) != 'key',
    );
    if (kept.length == pairs.length) return apiBaseUrl + tail;
    return apiBaseUrl +
        tail.split('?').first +
        (kept.isEmpty ? '' : '?${kept.join('&')}') +
        (uri.hasFragment ? '#${uri.fragment}' : '');
  }

  // Preserve disk namespaces from 2010. Never use these values for requests.
  static const driveStorageOrigin = _defaultServer
      ? 'https://api.quanxinapp.com:38471'
      : apiBaseUrl;

  static String transferIdentity(String url) {
    if (!_defaultServer || !url.startsWith('$apiBaseUrl/api/')) return url;
    final origin = switch (Uri.parse(url).path) {
      '/api/video/download' ||
      '/api/audio/download' ||
      '/api/file/download' => 'https://media.quanxinapp.com:38471',
      '/api/image/download' => 'https://img.quanxinapp.com:38471',
      _ => driveStorageOrigin,
    };
    return origin + url.substring(apiBaseUrl.length);
  }

  // Only for storage. Preserve pre-migration disk hits without making an HTTP
  // request or changing the identity of a custom test server.
  static String diskIdentity(String value) {
    if (!_defaultServer) return value;
    value = resourceUrl(value);
    final uri = Uri.tryParse(value);
    if (uri == null || !isServer(uri)) {
      return value;
    }
    return value.replaceFirst(uri.origin, 'http://$_legacyAuthority');
  }

  static const agoraAppId = String.fromEnvironment(
    'AGORA_APP_ID',
    defaultValue: '324827b480b6470b8949bf1f317e9096',
  );

  static void validate() {
    validateValues(
      environment: const bool.fromEnvironment('dart.vm.product')
          ? 'production'
          : environment,
      apiBaseUrl: apiBaseUrl,
      webSocketBaseUrl: webSocketBaseUrl,
    );
  }

  static void validateValues({
    required String environment,
    required String apiBaseUrl,
    required String webSocketBaseUrl,
  }) {
    final apiUri = Uri.tryParse(apiBaseUrl);
    final socketUri = Uri.tryParse(webSocketBaseUrl);
    if (apiUri == null ||
        !{'http', 'https'}.contains(apiUri.scheme) ||
        apiUri.host.isEmpty ||
        apiUri.userInfo.isNotEmpty ||
        apiUri.hasQuery ||
        apiUri.hasFragment) {
      throw StateError('API_BASE_URL 配置无效');
    }
    if (socketUri == null ||
        !{'ws', 'wss'}.contains(socketUri.scheme) ||
        socketUri.host.isEmpty ||
        socketUri.userInfo.isNotEmpty ||
        socketUri.hasQuery ||
        socketUri.hasFragment) {
      throw StateError('WS_BASE_URL 配置无效');
    }
    if (environment.toLowerCase() == 'production' &&
        (apiUri.scheme != 'https' || socketUri.scheme != 'wss')) {
      throw StateError('生产环境必须使用 HTTPS 和 WSS');
    }
  }
}

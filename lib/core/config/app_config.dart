class AppConfig {
  const AppConfig._();

  static const environment = String.fromEnvironment(
    'APP_ENV',
    defaultValue: 'production',
  );
  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://api.quanxinapp.com',
  );
  // An explicit test server must not send downloads or sockets to production.
  static const _defaultServer = apiBaseUrl == 'https://api.quanxinapp.com';
  static const imageBaseUrl = _defaultServer
      ? 'https://img.quanxinapp.com'
      : apiBaseUrl;
  static const mediaBaseUrl = _defaultServer
      ? 'https://media.quanxinapp.com'
      : apiBaseUrl;
  static const _socketOverride = String.fromEnvironment('WS_BASE_URL');
  static final webSocketBaseUrl = _socketOverride.isNotEmpty
      ? _socketOverride
      : Uri.parse(apiBaseUrl)
            .replace(scheme: apiBaseUrl.startsWith('https:') ? 'wss' : 'ws')
            .toString();

  static final _origins = {
    apiBaseUrl,
    imageBaseUrl,
    mediaBaseUrl,
  }.map((base) => Uri.parse(base).origin).toSet();

  static bool isServer(Uri uri) =>
      (uri.scheme == 'https' || uri.scheme == 'http') &&
      uri.userInfo.isEmpty &&
      uri.host.isNotEmpty &&
      _origins.contains(uri.origin);

  static String? Function()? sessionToken;
  static String? Function()? sessionAccount;

  static Map<String, String> mediaHeaders(String url) {
    final uri = Uri.tryParse(resourceUrl(url));
    if (uri == null || !isServer(uri) || !uri.path.startsWith('/api/'))
      return const {};
    final token = sessionToken?.call();
    return token == null || token.isEmpty
        ? const {}
        : {'Authorization': 'Bearer $token'};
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

  // Preserve the original query string, including encoded and repeated values.
  static String resourceUrl(String value) {
    if (!value.contains('://')) return value;
    final uri = Uri.tryParse(value);
    if (uri == null ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.userInfo.isNotEmpty ||
        !uri.path.startsWith('/api/')) {
      return value;
    }
    if (uri.authority != _legacyAuthority &&
        !(_publicHosts.contains(uri.host) &&
            const {80, 443, 5555}.contains(uri.port))) {
      return value;
    }
    if (uri.path.endsWith('/download') &&
        uri.queryParameters.containsKey('key')) {
      final clean = uri.query
          .split('&')
          .where(
            (pair) => Uri.decodeQueryComponent(pair.split('=').first) != 'key',
          )
          .join('&');
      value = uri.replace(query: clean).toString();
    }
    final base = downloadBase(uri.path);
    if (uri.origin == base) return value;
    final pathStart = value.indexOf('/', value.indexOf('://') + 3);
    return pathStart < 0 ? value : base + value.substring(pathStart);
  }

  // Only for storage. Preserve pre-migration disk hits without making an HTTP
  // request or changing the identity of a custom test server.
  static String diskIdentity(String value) {
    if (!_defaultServer) return value;
    final uri = Uri.tryParse(value);
    if (uri == null || !isServer(uri) || !uri.path.startsWith('/api/')) {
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

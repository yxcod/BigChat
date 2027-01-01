import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

enum DirectRoute {
  business('api', '业务'),
  images('img', '图片'),
  media('media', '影音文件');

  const DirectRoute(this.host, this.label);
  final String host;
  final String label;
  String get authority => '$host.quanxinapp.com:38471';
  String get origin => 'https://$authority';

  static DirectRoute forPath(String path) => switch (path) {
    '/api/image/download' => images,
    '/api/video/download' ||
    '/api/audio/download' ||
    '/api/file/download' => media,
    _ => business,
  };
}

/// Only probe public endpoints. Actual business requests are never replayed.
class DirectRoutes extends ChangeNotifier {
  DirectRoutes({Future<bool> Function(DirectRoute)? probe})
    : _probe = probe ?? _hello;
  final Future<bool> Function(DirectRoute) _probe;
  final _available = <DirectRoute>{};
  final _blockedUntil = <DirectRoute, DateTime>{};
  int _generation = 0;
  int networkRevision = 0;
  bool checking = false;
  bool _started = false;
  Timer? _ticker;
  String? _network;
  bool _reading = false;
  DateTime? _lastProbe;

  bool uses(DirectRoute route) => _available.contains(route);

  static Future<bool> _hello(DirectRoute route) async {
    const timeout = Duration(milliseconds: 1500);
    final client = HttpClient()..connectionTimeout = timeout;
    Future<bool> run() async {
      final req = await client.getUrl(Uri.parse('${route.origin}/hello'));
      req.followRedirects = false;
      final res = await req.close();
      if (res.statusCode != 200 || res.contentLength > 128) return false;
      final bytes = <int>[];
      await for (final data in res) {
        if (bytes.length + data.length > 128) return false;
        bytes.addAll(data);
      }
      return utf8.decode(bytes).trim() == 'Hello Drogon';
    }

    try {
      return await run().timeout(timeout);
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  Future<void> refresh({bool changed = false, bool manual = false}) async {
    if (checking && !changed) return;
    final id = ++_generation;
    if (changed || manual) _blockedUntil.clear();
    if (changed) _available.clear();
    _lastProbe = DateTime.now();
    checking = true;
    notifyListeners();
    await Future.wait(
      DirectRoute.values.map((route) async {
        if (_blockedUntil[route]?.isAfter(DateTime.now()) == true) return;
        bool ok;
        try {
          ok = await _probe(route);
        } catch (_) {
          ok = false;
        }
        if (id != _generation ||
            _blockedUntil[route]?.isAfter(DateTime.now()) == true) {
          return;
        }
        if (ok) {
          _available.add(route);
        } else {
          _available.remove(route);
        }
      }),
    );
    if (id != _generation) return;
    if (changed) networkRevision++;
    checking = false;
    notifyListeners();
  }

  DateTime? _lastGatewayProbe;

  // A gateway error (including Cloudflare 530) doesn't prove the API is up.
  // Revalidate alternate routes once per burst, never replay the failed write.
  Future<void> gatewayFailed(Uri uri) async {
    if (uri.scheme != 'https') return;
    if (uri.authority != 'app.quanxinapp.com') {
      failed(uri);
      return;
    }
    final now = DateTime.now();
    if (checking ||
        (_lastGatewayProbe != null &&
            now.difference(_lastGatewayProbe!) < const Duration(seconds: 8))) {
      return;
    }
    _lastGatewayProbe = now;
    await refresh(manual: true);
  }

  void failed(Uri uri) {
    if (!{'https', 'wss'}.contains(uri.scheme)) return;
    for (final route in DirectRoute.values) {
      if (uri.authority != route.authority || !_available.remove(route)) {
        continue;
      }
      _blockedUntil[route] = DateTime.now().add(const Duration(seconds: 45));
      notifyListeners();
    }
  }

  Future<void> start() async {
    _started = true;
    _watch();
    await refresh().timeout(
      const Duration(milliseconds: 850),
      onTimeout: () {},
    );
  }

  void foreground(bool active) {
    if (!_started) return;
    _ticker?.cancel();
    _ticker = null;
    if (active) {
      _watch(resumed: true);
    }
  }

  void _watch({bool resumed = false}) {
    _ticker ??= Timer.periodic(
      const Duration(seconds: 5),
      (_) => unawaited(_inspect()),
    );
    unawaited(_inspect(resumed: resumed));
  }

  Future<void> _inspect({bool resumed = false}) async {
    if (_reading) return;
    _reading = true;
    var changed = false;
    try {
      final interfaces = await NetworkInterface.list().timeout(
        const Duration(seconds: 2),
      );
      final ids = [
        for (final i in interfaces)
          for (final a in i.addresses) '${i.name}/${a.address}',
      ]..sort();
      final next = ids.join(',');
      changed = _network != null && _network != next;
      _network = next;
    } catch (_) {
      // Permission to enumerate interfaces is not required for HTTPS probes.
    } finally {
      _reading = false;
    }
    if (_ticker == null) return;
    final age = DateTime.now().difference(_lastProbe ?? DateTime.now());
    if (changed ||
        (resumed && age.inSeconds > 10) ||
        age.inSeconds >= (_available.length == 3 ? 180 : 60)) {
      await refresh(changed: changed);
    }
  }

  @override
  void dispose() {
    _generation++;
    _ticker?.cancel();
    _ticker = null;
    super.dispose();
  }
}

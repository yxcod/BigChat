import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' show Random;
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../core/config/app_config.dart';
import '../../utils/gloabl.dart';
import 'arena_frame_bridge.dart';
import 'game_room.dart';
import 'game_stream_bridge.dart';
import 'game_players.dart';
import '../../utils/storageUtil.dart';

// The session owns the controller so minimizing a game preserves its running engine.
class GameRuntime {
  GameRuntime(
    this.game,
    this.mode,
    this.onAction,
    this.onUndo, {
    required this.onLocalResult,
    this.streamInfo,
    this.onStreamFrame,
    this.onReady,
    this.arenaRoomId,
  });
  final void Function(String, GameData) onLocalResult;
  final Future<GameData?> Function()? streamInfo;
  final void Function()? onStreamFrame;
  final void Function()? onReady;
  final _stream = GameStreamBridge();
  static const _stun = String.fromEnvironment(
    'GAME_STUN_URL',
    defaultValue: 'stun:stun.cloudflare.com:3478,stun:stun.l.google.com:19302',
  );
  int? _bridgeMs;
  Future<void> _openStream() async {
    final discovery = GameStreamBridge.ipv6Stun(_stun);
    final info = await streamInfo?.call();
    if (_closed || _server == null) return;
    if (info == null) {
      await controller
          ?.runJavaScript('window.streamUnavailable?.()')
          .catchError((_) {});
      return;
    }
    final addresses = await GameStreamBridge.wifiAddresses();
    final ipv6 = await discovery;
    if (_closed || _server == null) return;
    final endpoint = {
      'lanAddresses': addresses,
      'ipv6Stun': ipv6,
      'url': _stream.prepare(_server!.port, info),
      'seat': info['seat'],
      'roomId': info['roomId'],
    };
    await controller
        ?.runJavaScript('window.bindStream?.(${jsonEncode(endpoint)})')
        .catchError((_) {});
  }

  final _sessionId = DateTime.now().microsecondsSinceEpoch;
  final void Function(String, GameData) onUndo;
  bool _visible = true;
  final BuiltInGame game;
  final String mode;
  final String? arenaRoomId;

  // Both seats and reconnects share the same UUID. Keep art off the frame stream.
  static int arenaStage(String roomId) =>
      roomId.codeUnits.fold<int>(
        0,
        (hash, unit) => (hash * 31 + unit) & 0x7fffffff,
      ) %
      5;
  final void Function(GameData) onAction;
  final orientation = ValueNotifier<bool?>(null);
  final hunterTurning = ValueNotifier<bool>(false);
  final hunterInBattle = ValueNotifier<bool>(false);
  Timer? _rotationTimeout;
  HttpServer? _server;

  // Per-WebView capability. Only the native loopback handler can substitute
  // the app session, and only for this game's authenticated API.
  String? _hunterAccount;
  String? _hunterKey;
  String get _introKey => 'bug_hunter_intro_v1_${_hunterAccount ?? "guest"}';

  // A fresh loopback port has a separate IndexedDB. Keep two alternating,
  // account-scoped snapshots outside the WebView. Never send these to the API.
  static String guestSlot(String? owner, int slot) =>
      'hunter_guest_v1_${sha256.convert(utf8.encode(owner ?? ""))}_$slot';

  static int guestRevision(Object? text) {
    if (text is! String || text.length > 65536) return -1;
    final parts = text.split('\n');
    if (parts.length != 2 ||
        sha256.convert(utf8.encode(parts.first)).toString() != parts.last) {
      return -1;
    }
    try {
      final data = jsonDecode(parts.first);
      if (data is Map &&
          data['version'] == 2 &&
          data['rev'] is int &&
          data['rev'] >= 0 &&
          data['rev'] <= 1000000000000) {
        return data['rev'] as int;
      }
    } on FormatException {
      return -1;
    }
    return -1;
  }

  static Future<void> _guestWrites = Future.value();
  // Once a revision loses a race, all later writes from that view are stale.
  bool _guestWriteFailed = false;

  static bool acceptsHunterSession({
    required String path,
    required String? origin,
    required int port,
    required String? owner,
    required String? active,
    required String? key,
    required String authorization,
    required Object? body,
  }) =>
      path == '/api/points' &&
      origin == 'http://127.0.0.1:$port' &&
      owner != null &&
      owner.isNotEmpty &&
      active == owner &&
      key != null &&
      key.isNotEmpty &&
      authorization == 'Bearer qx.$key' &&
      body is Map<String, dynamic> &&
      body['op'] == 'hunter' &&
      body['account'] == owner;

  static Future<ByteData>? _wasm;
  static Timer? _expiry;
  static Future<ByteData> _packedEngine(String path) async {
    _expiry?.cancel();
    _expiry = Timer(const Duration(seconds: 40), () => _wasm = null);
    try {
      return await (_wasm ??= rootBundle.load(path));
    } catch (_) {
      _wasm = null;
      rethrow;
    }
  }

  HttpClient? _proxyClient;
  WebViewController? controller;
  bool _closed = false, _ready = false;
  GameData? _state;

  static const _bugHunterApiPaths = {
    '/api/games/content',
    '/api/user/login',
    '/api/points',
  };

  static bool isBugHunterApiProxyPath(String path) =>
      _bugHunterApiPaths.contains(path);
  late final ArenaFrameBridge? _frames = game.id == 'arena' && mode == 'online'
      ? ArenaFrameBridge((state) async {
          final elapsed = Stopwatch()..start();
          await controller!.runJavaScript(
            'window.arenaBridgeTime?.($_bridgeMs);window.setGameState(${jsonEncode(state)})',
          );
          _bridgeMs = elapsed.elapsedMilliseconds;
        })
      : null;
  late final MahjongPlayers? players = game.id == 'mahjong'
      ? MahjongPlayers((seat, data) {
          if (!_ready || _closed) return;
          controller
              ?.runJavaScript(
                'window.setMahjongPlayer($seat,${jsonEncode(data)})',
              )
              .catchError((Object _) {});
        })
      : null;
  static const _arenaFiles = {
    'game.html': 'text/html; charset=utf-8',
    'rules.js': 'application/javascript',
    'mengli.js': 'application/javascript',
    'jade.js': 'application/javascript',
    'crag.js': 'application/javascript',
    'qian.js': 'application/javascript',
    'qian-forms.webp': 'image/webp',
    'qian-fx.webp': 'image/webp',
    'qian-steps.webp': 'image/webp',
    'ling.js': 'application/javascript',
    'ling-forms.webp': 'image/webp',
    'ling-steps.webp': 'image/webp',
    'ling-fx.webp': 'image/webp',
    'shen.js': 'application/javascript',
    'shen.webp': 'image/webp',
    'shen-forms.webp': 'image/webp',
    'shen-walk.webp': 'image/webp',
    'shen-arts.webp': 'image/webp',
    'shen-fx.webp': 'image/webp',
    'shen-edge.webp': 'image/webp',
    'monk.js': 'application/javascript',
    'monk.webp': 'image/webp',
    'dharma.webp': 'image/webp',
    'volt.js': 'application/javascript',
    'thunder.webp': 'image/webp',
    'volt-poses.webp': 'image/webp',
    'volt-steps.webp': 'image/webp',
    'numbers.js': 'application/javascript',
    'sfx_index.js': 'application/javascript',
    'sfx.js': 'application/javascript',
    'sfx.wav': 'audio/wav',
    'paint.js': 'application/javascript',
    'palette.js': 'application/javascript',
    'effects.js': 'application/javascript',
    'fight.js': 'application/javascript',
    'netcode.js': 'application/javascript',
    'controls.js': 'application/javascript',
    'arena.css': 'text/css',
    'cover.webp': 'image/webp',
    'blaze.webp': 'image/webp',
    'frost.webp': 'image/webp',
    'crag.webp': 'image/webp',
    'jade.webp': 'image/webp',
    'volt.webp': 'image/webp',
    'tide.webp': 'image/webp',
    'mengli.webp': 'image/webp',
    'phoenix.webp': 'image/webp',
    'petal.webp': 'image/webp',
    'stage.webp': 'image/webp',
    'stage-1.webp': 'image/webp',
    'stage-2.webp': 'image/webp',
    'stage-3.webp': 'image/webp',
    'stage-4.webp': 'image/webp',
    'pk.webp': 'image/webp',
    'face_petal.webp': 'image/webp',
    'face_blaze.webp': 'image/webp',
    'pick_blaze.webp': 'image/webp',
    'face_frost.webp': 'image/webp',
    'pick_frost.webp': 'image/webp',
    'face_crag.webp': 'image/webp',
    'pick_crag.webp': 'image/webp',
    'face_jade.webp': 'image/webp',
    'pick_jade.webp': 'image/webp',
    'face_volt.webp': 'image/webp',
    'pick_volt.webp': 'image/webp',
    'face_monk.webp': 'image/webp',
    'pick_monk.webp': 'image/webp',
    'face_mengli.webp': 'image/webp',
    'pick_mengli.webp': 'image/webp',
    'face_shen.webp': 'image/webp',
    'pick_shen.webp': 'image/webp',
    'face_ling.webp': 'image/webp',
    'pick_ling.webp': 'image/webp',
    'face_qian.webp': 'image/webp',
    'pick_qian.webp': 'image/webp',
    'elements.webp': 'image/webp',
    'duel.webp': 'image/webp',
    'crowns.webp': 'image/webp',
    'solar.webp': 'image/webp',
    'strikes.webp': 'image/webp',
    'pearl-ice.webp': 'image/webp',
    'rime.webp': 'image/webp',
    'pearl-poses.webp': 'image/webp',
  };
  static const _mahjongFiles = {
    'game.html': 'text/html; charset=utf-8',
    'rules.js': 'application/javascript',
    'tiles.js': 'application/javascript',
    'table.js': 'application/javascript',
    'table.css': 'text/css',
    'app-modal.css': 'text/css',
    'moon.webp': 'image/webp',
    'players.webp': 'image/webp',
  };
  static const _chessScripts = {
    'rules.js',
    'table.js',
    'opponent.js',
    'capture.js',
  };
  static const _engineFiles = {
    'game.js',
    'game.wasm',
    'game.audio.worklet.js',
    'game.audio.position.worklet.js',
  };
  static const _shared = {
    'result.js': 'application/javascript',
    'playout.js': 'application/javascript',
    'peer_link.js': 'application/javascript',
    'live_stream.js': 'application/javascript',
    'result.css': 'text/css',
    'app-modal.css': 'text/css',
  };
  static const _files = {
    'game.html': 'text/html; charset=utf-8',
    'game.js': 'application/javascript',
    'game.audio.worklet.js': 'application/javascript',
    'game.audio.position.worklet.js': 'application/javascript',
    'game.wasm': 'application/wasm',
    'game.pck': 'application/octet-stream',
  };

  Future<void> _proxyBugHunterApi(HttpRequest req) async {
    final res = req.response;
    try {
      var body = await req.fold<List<int>>(<int>[], (acc, chunk) {
        if (acc.length + chunk.length > 1048576) {
          throw const HttpException('payload_too_large');
        }
        acc.addAll(chunk);
        return acc;
      });
      var auth = req.headers.value(HttpHeaders.authorizationHeader);
      if (auth != null && auth.startsWith('Bearer qx.')) {
        final Object? parsed = jsonDecode(utf8.decode(body));
        final session = GlobalUtil().token;
        if (_closed ||
            session == null ||
            session.isEmpty ||
            !acceptsHunterSession(
              path: req.uri.path,
              origin: req.headers.value('origin'),
              port: _server!.port,
              owner: _hunterAccount,
              active: GlobalUtil().userName,
              key: _hunterKey,
              authorization: auth,
              body: parsed,
            )) {
          res.statusCode = HttpStatus.unauthorized;
          await res.close();
          return;
        }
        auth = 'Bearer $session';
        body = utf8.encode(jsonEncode(parsed));
      }
      final target = Uri.parse(
        AppConfig.requestUrl('${AppConfig.apiBaseUrl}${req.uri.path}'),
      );
      final client = _proxyClient ??= (HttpClient()
        ..connectionTimeout = const Duration(seconds: 12));
      final upstream = await client.postUrl(target);
      upstream.followRedirects = false;
      upstream.headers.set(
        HttpHeaders.contentTypeHeader,
        'application/json; charset=utf-8',
      );

      if (auth != null && auth.isNotEmpty) {
        upstream.headers.set(HttpHeaders.authorizationHeader, auth);
      }
      upstream.add(body);
      final upRes = await upstream.close().timeout(const Duration(seconds: 15));
      res.statusCode = upRes.statusCode;
      res.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
      final ct = upRes.headers.contentType;
      if (ct != null) {
        res.headers.contentType = ct;
      } else {
        res.headers.set(
          HttpHeaders.contentTypeHeader,
          'application/json; charset=utf-8',
        );
      }
      await upRes.pipe(res);
    } on HttpException {
      res.statusCode = HttpStatus.requestEntityTooLarge;
      await res.close();
    } catch (_) {
      res.statusCode = HttpStatus.badGateway;
      await res.close();
    }
  }

  Future<void> _serve(HttpRequest req) async {
    if (req.uri.path.startsWith('/stream/')) {
      await _stream.serve(req);
      return;
    }
    if (game.id == 'bug_hunter' &&
        req.method == 'POST' &&
        isBugHunterApiProxyPath(req.uri.path)) {
      await _proxyBugHunterApi(req);
      return;
    }
    final res = req.response;
    try {
      final name = req.uri.pathSegments.join('/');
      final type = game.id == 'arena'
          ? _arenaFiles[name] ?? _shared[name]
          : game.id == 'mahjong'
          ? _mahjongFiles[name]
          : game.id == 'xiangqi' && _chessScripts.contains(name)
          ? 'application/javascript'
          : _shared[name] ?? _files[name];
      if (req.method != 'GET' || type == null) {
        res.statusCode = HttpStatus.notFound;
        return;
      }
      final packed = name == 'game.wasm';
      final directory = _shared.containsKey(name)
          ? 'shared'
          : _engineFiles.contains(name)
          ? 'gomoku'
          : game.id;
      final asset = 'assets/games/$directory/$name${packed ? '.gz' : ''}';
      final data = await (packed && game.id == 'bug_hunter'
          ? _packedEngine(asset)
          : rootBundle.load(asset));
      // A later session can reuse this port for a different game or app version.
      res.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
      res.headers.set('Content-Type', type);
      if (packed) res.headers.set('Content-Encoding', 'gzip');
      res.add(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    } catch (_) {
      res.statusCode = HttpStatus.internalServerError;
    } finally {
      try {
        await res.close();
      } catch (_) {
        /* Page closed mid-load. */
      }
    }
  }

  Future<void> open() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    if (_closed) {
      await server.close(force: true);
      return;
    }
    _server = server;
    server.listen(_serve);
    if (game.id == 'bug_hunter') {
      _hunterAccount = GlobalUtil().userName;
      if (_hunterAccount?.isNotEmpty == true &&
          GlobalUtil().token?.isNotEmpty == true) {
        final rng = Random.secure();
        _hunterKey = base64UrlEncode(
          List.generate(32, (_) => rng.nextInt(256)),
        );
      }
    }
    final url = Uri.http('127.0.0.1:${server.port}', '/game.html', {
      'game': game.id,
      'mode': mode,
      if (game.id == 'bug_hunter') 'guestSlots': '1',
      if (game.id == 'bug_hunter' && StorageUtil.getString(_introKey) == '1')
        'introDone': '1',
      if (game.id == 'bug_hunter')
        if (StorageUtil.getString('bug_hunter_display')
            case final String display)
          'hunterDisplay': display,
      if (game.id == 'bug_hunter')
        if (GlobalUtil().userName case final String acct when acct.isNotEmpty)
          'account': acct,
      if (game.id == 'arena' && mode == 'online' && arenaRoomId != null)
        'stage': arenaStage(arenaRoomId!).toString(),
      if (game.id == 'arena' && mode == 'online') 'stun': _stun,
      for (final key in [
        'size',
        'level',
        'sound',
        'hints',
        if (game.id == 'arena') ...['layout', 'route'],
      ])
        if (StorageUtil.getString('${game.id}_$key') case final String value)
          key: key == 'route' && value == 'turn' ? 'server' : value,
    });
    final web = WebViewController();
    controller = web;
    await web.setJavaScriptMode(JavaScriptMode.unrestricted);
    await web.setNavigationDelegate(
      NavigationDelegate(
        onNavigationRequest: (req) => req.url == url.toString()
            ? NavigationDecision.navigate
            : NavigationDecision.prevent,
      ),
    );
    await web.addJavaScriptChannel(
      'GameHost',
      onMessageReceived: (msg) async {
        if (_closed) return;
        final event = jsonDecode(msg.message);
        if (game.id == 'bug_hunter' && event['type'] == 'hunterGuestLoad') {
          await _guestWrites;
          if (_closed || _hunterAccount != GlobalUtil().userName) return;
          final slots = [
            for (var i = 0; i < 2; i++)
              StorageUtil.getString(guestSlot(_hunterAccount, i)) ?? '',
          ];
          unawaited(
            web
                .runJavaScript(
                  'if(location.origin===${jsonEncode(url.origin)}) window.receiveGuest?.(${jsonEncode(slots)})',
                )
                .catchError((Object _) {}),
          );
        } else if (game.id == 'bug_hunter' &&
            event['type'] == 'hunterGuestSave') {
          final owner = _hunterAccount;
          final text = event['text'];
          _guestWrites = _guestWrites
              .then((_) async {
                if (_guestWriteFailed ||
                    owner != GlobalUtil().userName ||
                    text is! String) {
                  throw StateError('account');
                }
                final revision = guestRevision(text);
                final key = guestSlot(owner, revision % 2);
                if (revision < 1 ||
                    guestRevision(StorageUtil.getString(key)) >= revision ||
                    guestRevision(
                          StorageUtil.getString(
                            guestSlot(owner, 1 - revision % 2),
                          ),
                        ) >=
                        revision ||
                    !await StorageUtil.setString(key, text)) {
                  throw StateError('guest');
                }
                if (!_closed) {
                  unawaited(
                    web
                        .runJavaScript('window.guestSaved=$revision')
                        .catchError((Object _) {}),
                  );
                }
              })
              .catchError((Object _) {
                _guestWriteFailed = true;
                if (!_closed) {
                  unawaited(
                    web
                        .runJavaScript('window.guestWriteFailed=true')
                        .catchError((Object _) {}),
                  );
                }
              });
        } else if (event['type'] == 'introDone' && game.id == 'bug_hunter') {
          StorageUtil.setString(_introKey, '1');
        } else if (event['type'] == 'hunterDisplay' &&
            game.id == 'bug_hunter') {
          final fps = event['fps'];
          final fx = event['fx'];
          if (fps is int &&
              fps >= 0 &&
              fps <= 2 &&
              fx is int &&
              fx >= 0 &&
              fx <= 2) {
            StorageUtil.setString('bug_hunter_display', '$fps$fx');
          }
        } else if (event['type'] == 'orientation' &&
            game.id == 'bug_hunter' &&
            event['portrait'] is bool) {
          hunterTurning.value = true;
          _rotationTimeout?.cancel();
          _rotationTimeout = Timer(const Duration(seconds: 5), () {
            hunterTurning.value = false;
          });
          orientation.value = event['portrait'] as bool;
        } else if (event['type'] == 'hunterState' &&
            game.id == 'bug_hunter' &&
            event['inBattle'] is bool) {
          hunterInBattle.value = event['inBattle'] as bool;
        } else if (event['type'] == 'hunterViewportReady' &&
            game.id == 'bug_hunter' &&
            event['portrait'] == orientation.value) {
          _rotationTimeout?.cancel();
          hunterTurning.value = false;
        } else if (event['type'] == 'ready') {
          _ready = true;
          if (_hunterKey != null) {
            unawaited(
              web
                  .runJavaScript(
                    'if(location.origin===${jsonEncode(url.origin)}) window.hunterSession=${jsonEncode(_hunterKey)}',
                  )
                  .catchError((Object _) {}),
            );
          }
          onReady?.call();
          players?.replay();
          _sendProfiles();
          if (_frames == null) update(_state);
          setVisible(_visible);
        } else if (mode != 'online' &&
            game.supportsHistory &&
            (event['type'] == 'matchEnded' ||
                event['type'] == 'matchReopened') &&
            event['matchNumber'] is int) {
          onLocalResult("local-$_sessionId-${event['matchNumber']}", event);
        } else if (_frames != null && event['type'] == 'openStream') {
          unawaited(_openStream());
        } else if (_frames != null && event['type'] == 'streamFrame') {
          onStreamFrame?.call();
        } else if (event['type'] == 'arenaInput' &&
            game.id == 'arena' &&
            event['keys'] is int) {
          onAction({
            'keys': event['keys'],
            if (event['seq'] case final int seq
                when seq > 0 && seq <= 0x7fffffff)
              'seq': seq,
            if (event['at'] case final int at when at >= 0) 'at': at,
          });
        } else if (game.id == 'arena' &&
            event['type'] == 'gameRoute' &&
            const {'auto', 'lan', 'p2p', 'server'}.contains(event['route'])) {
          StorageUtil.setString('arena_route', event['route'] as String);
        } else if (event['type'] == 'arenaLayout' &&
            game.id == 'arena' &&
            event['layout'] is GameData) {
          // The loopback WebView port changes on each launch. Save outside its origin.
          final layout = event['layout'] as GameData;
          const buttons = {'stick', 'punch', 'jump', 'power', 'alt'};
          if (layout.entries.every((entry) {
            final v = entry.value;
            return buttons.contains(entry.key) &&
                v is List &&
                v.length == 3 &&
                v.every((n) => n is num && n.isFinite) &&
                v[0] >= 0 &&
                v[0] <= 1 &&
                v[1] >= 0 &&
                v[1] <= 1 &&
                v[2] >= 70 &&
                v[2] <= 145;
          })) {
            StorageUtil.setString('arena_layout', jsonEncode(layout));
          }
        } else if (event['type'] == 'preferences') {
          if ([0, 1, 2].contains(event['level']) && event['sound'] is bool) {
            final prefix = game.id;
            StorageUtil.setString('${prefix}_level', "${event['level']}");
            StorageUtil.setString(
              '${prefix}_sound',
              event['sound'] ? 'on' : 'off',
            );
            if (prefix == 'gomoku' && [13, 15, 19].contains(event['size'])) {
              StorageUtil.setString('${prefix}_size', "${event['size']}");
            }
            if ((prefix == 'xiangqi' || prefix == 'mahjong') &&
                event['hints'] is bool) {
              StorageUtil.setString(
                '${prefix}_hints',
                event['hints'] ? 'on' : 'off',
              );
            }
          }
        } else if (event['type'] == 'undoRequest') {
          onUndo('undoRequest', {});
        } else if (event['type'] == 'undoAnswer' &&
            event['accept'] is bool &&
            event['undoId'] is int) {
          onUndo('undoAnswer', {
            'accept': event['accept'],
            'undoId': event['undoId'],
          });
        } else if (event['type'] == 'action' && event['action'] is GameData) {
          onAction(event['action']);
        }
      },
    );
    if (!_closed) await web.loadRequest(url);
  }

  String? _profiles;
  void arenaProfiles(List<String> names, String preview) {
    final script =
        'window.arenaProfiles(${jsonEncode(names)},${jsonEncode(preview)})';
    if (_profiles == script) return;
    _profiles = script;
    _sendProfiles();
  }

  void _sendProfiles() {
    if (_ready && !_closed && _profiles != null) {
      controller?.runJavaScript(_profiles!).catchError((Object _) {});
    }
  }

  void update(GameData? state) {
    if (_closed) return;
    if (_frames case final frames?) {
      if (state != null) frames.update(state);
      return;
    }
    _state = state;
    if (_ready && state != null) {
      controller
          ?.runJavaScript('window.setGameState(${jsonEncode(state)})')
          .catchError((Object _) {});
    }
  }

  void setVisible(bool visible) {
    _visible = visible;
    if (_ready && !_closed) {
      _frames?.setEnabled(visible);
      controller
          ?.runJavaScript('window.gameVisible?.($visible)')
          .catchError((Object _) {});
    }
  }

  void control(String action) {
    if (_ready && !_closed) {
      controller
          ?.runJavaScript('window.gameControl?.(${jsonEncode(action)})')
          .catchError((Object _) {});
    }
  }

  void dispose() {
    if (_frames != null) {
      unawaited(
        controller?.runJavaScript('window.closeStream?.()').catchError((_) {}),
      );
    }
    _closed = true;
    _frames?.dispose();
    _stream.clear();
    players?.clear();
    _proxyClient?.close(force: true);
    _proxyClient = null;
    _server?.close(force: true);
    _rotationTimeout?.cancel();
    hunterInBattle.dispose();
    hunterTurning.dispose();
    orientation.dispose();
    controller = null;
  }
}

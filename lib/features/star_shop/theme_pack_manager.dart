import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../../utils/http.dart';
import 'shop.dart';

bool get _isFlutterTestEnv {
  if (kIsWeb) return false;
  try {
    return Platform.environment['FLUTTER_TEST'] == 'true';
  } catch (_) {
    return false;
  }
}

Color? _parseHexColor(Object? raw) {
  if (raw is! String) return null;
  final s = raw.trim().replaceFirst('#', '');
  if (s.length == 6) {
    final v = int.tryParse(s, radix: 16);
    if (v != null) return Color(0xFF000000 | v);
  } else if (s.length == 8) {
    final v = int.tryParse(s, radix: 16);
    if (v != null) return Color(v);
  }
  return null;
}

double _asDouble(Object? raw, double fallback, {double? min, double? max}) {
  double v = raw is num ? raw.toDouble() : fallback;
  if (min != null && v < min) v = min;
  if (max != null && v > max) v = max;
  return v;
}

int _asInt(Object? raw, int fallback, {int? min, int? max}) {
  int v = raw is num ? raw.toInt() : fallback;
  if (min != null && v < min) v = min;
  if (max != null && v > max) v = max;
  return v;
}

List<Color> _parseColorList(Object? raw, List<Color> fallback) {
  if (raw is! List) return fallback;
  final out = <Color>[];
  for (final item in raw) {
    final c = _parseHexColor(item);
    if (c != null) out.add(c);
  }
  return out.isEmpty ? fallback : out;
}

class ThemePackFile {
  const ThemePackFile({
    required this.path,
    required this.size,
    required this.sha256Hex,
  });

  final String path;
  final int size;
  final String sha256Hex;

  static ThemePackFile? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final path = raw['path']?.toString().trim() ?? '';
    final sha = raw['sha256']?.toString().trim().toLowerCase() ?? '';
    final size = raw['size'] is num ? (raw['size'] as num).toInt() : 0;
    if (!ThemePackManifest.isSafeRelPath(path) || sha.length != 64) return null;
    return ThemePackFile(path: path, size: size, sha256Hex: sha);
  }
}

class ThemePackManifest {
  const ThemePackManifest({
    required this.id,
    required this.version,
    required this.hash,
    required this.wallpaper,
    required this.icons,
    required this.particles,
    required this.ornaments,
    required this.files,
  });

  final String id;
  final int version;
  final String hash;
  final String wallpaper;
  final Map<String, String> icons;
  final List<String> particles;
  final Map<String, String> ornaments;
  final List<ThemePackFile> files;

  static final _packIdRe = RegExp(r'^[a-z0-9][a-z0-9_-]{0,47}$');
  static final _relPathRe = RegExp(
    r'^(?:(?:icons|particles|ornaments)/)?[a-zA-Z0-9][a-zA-Z0-9._-]{0,80}\.(?:webp|png|jpg|jpeg)$',
  );

  static bool isValidPackId(String id) => _packIdRe.hasMatch(id);

  static bool isSafeRelPath(String rel) =>
      rel.isNotEmpty &&
      !rel.contains('..') &&
      !rel.contains('\\') &&
      _relPathRe.hasMatch(rel);

  static ThemePackManifest? fromThemeMap(Map<String, dynamic>? theme) {
    final raw = theme?['pack'];
    if (raw is! Map) return null;
    final id = raw['id']?.toString().trim() ?? '';
    final hash = raw['hash']?.toString().trim() ?? '';
    if (!isValidPackId(id) || hash.isEmpty) return null;
    final version = _asInt(raw['version'], 1, min: 1);
    final wall = raw['wallpaper']?.toString().trim() ?? '';

    final icons = <String, String>{};
    if (raw['icons'] is Map) {
      (raw['icons'] as Map).forEach((k, v) {
        final ks = k.toString().trim();
        final vs = v.toString().trim();
        if (ks.isNotEmpty && isSafeRelPath(vs)) icons[ks] = vs;
      });
    }

    final particles = <String>[];
    if (raw['particles'] is List) {
      for (final item in raw['particles'] as List) {
        final s = item.toString().trim();
        if (isSafeRelPath(s)) particles.add(s);
      }
    }

    final ornaments = <String, String>{};
    if (raw['ornaments'] is Map) {
      (raw['ornaments'] as Map).forEach((k, v) {
        final ks = k.toString().trim();
        final vs = v.toString().trim();
        if (ks.isNotEmpty && isSafeRelPath(vs)) ornaments[ks] = vs;
      });
    }

    final files = <ThemePackFile>[];
    if (raw['files'] is List) {
      for (final item in raw['files'] as List) {
        final pf = ThemePackFile.fromJson(item);
        if (pf != null) files.add(pf);
      }
    }

    return ThemePackManifest(
      id: id,
      version: version,
      hash: hash,
      wallpaper: isSafeRelPath(wall) ? wall : '',
      icons: Map.unmodifiable(icons),
      particles: List.unmodifiable(particles),
      ornaments: Map.unmodifiable(ornaments),
      files: List.unmodifiable(files),
    );
  }
}

/// Declarative sunbeam / aurora ray layer parsed from `theme.fx.rays`.
class ThemePackRays {
  const ThemePackRays({
    required this.color1,
    required this.color2,
    required this.opacity,
    required this.count,
    required this.angle,
  });

  final Color color1;
  final Color color2;
  final double opacity;
  final int count;
  final String angle; // 'topRight' | 'topLeft' | 'center'

  static ThemePackRays? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final c1 = _parseHexColor(raw['color1']);
    final c2 = _parseHexColor(raw['color2']) ?? c1;
    if (c1 == null) return null;
    return ThemePackRays(
      color1: c1,
      color2: c2 ?? c1,
      opacity: _asDouble(raw['opacity'], 0.22, min: 0.02, max: 0.6),
      count: _asInt(raw['count'], 3, min: 1, max: 5),
      angle: raw['angle']?.toString() ?? 'topRight',
    );
  }
}

/// Declarative ambient particle emitter parsed from `theme.fx.emitters[]`.
class ThemePackEmitter {
  const ThemePackEmitter({
    required this.kind,
    required this.shape,
    required this.sprite,
    required this.count,
    required this.colors,
    required this.sizeMin,
    required this.sizeMax,
    required this.sway,
    required this.opacity,
  });

  /// Motion trajectory: 'fall' | 'rise' | 'float' | 'flutter' | 'orbit'
  final String kind;

  /// Vector shape or 'sprite': 'leaf' | 'petal' | 'butterfly' | 'star' |
  /// 'bubble' | 'glow' | 'diamond' | 'snow' | 'heart' | 'sprite'
  final String shape;

  /// Optional relative sprite image inside the pack (e.g. 'particles/leaf.webp').
  final String sprite;
  final int count;
  final List<Color> colors;
  final double sizeMin;
  final double sizeMax;
  final double sway;
  final double opacity;

  static ThemePackEmitter? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final kind = raw['kind']?.toString().trim() ?? 'float';
    final shape = raw['shape']?.toString().trim() ?? 'glow';
    final sprite = raw['sprite']?.toString().trim() ?? '';
    return ThemePackEmitter(
      kind: kind,
      shape: shape,
      sprite: ThemePackManifest.isSafeRelPath(sprite) ? sprite : '',
      count: _asInt(raw['count'], 12, min: 1, max: 32),
      colors: _parseColorList(raw['colors'], const [Colors.white]),
      sizeMin: _asDouble(raw['sizeMin'], 3.0, min: 1.0, max: 24.0),
      sizeMax: _asDouble(raw['sizeMax'], 8.0, min: 1.5, max: 32.0),
      sway: _asDouble(raw['sway'], 16.0, min: 0.0, max: 48.0),
      opacity: _asDouble(raw['opacity'], 0.65, min: 0.05, max: 1.0),
    );
  }
}

class ThemePackTapBurst {
  const ThemePackTapBurst({
    required this.shape,
    required this.sprite,
    required this.colors,
    required this.count,
  });

  final String shape;
  final String sprite;
  final List<Color> colors;
  final int count;

  static ThemePackTapBurst? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final sprite = raw['sprite']?.toString().trim() ?? '';
    return ThemePackTapBurst(
      shape: raw['shape']?.toString().trim() ?? 'star',
      sprite: ThemePackManifest.isSafeRelPath(sprite) ? sprite : '',
      colors: _parseColorList(raw['colors'], const [Colors.white]),
      count: _asInt(raw['count'], 9, min: 3, max: 18),
    );
  }
}

/// Complete declarative FX & visual styling recipe from `theme.fx`.
class ThemePackFx {
  const ThemePackFx({
    this.rays,
    this.emitters = const [],
    this.tapBurst,
    this.bubbleGradient,
    this.bubbleGradientDark,
    this.charmShape,
    this.frameAccent,
    this.modalStyle,
  });

  final ThemePackRays? rays;
  final List<ThemePackEmitter> emitters;
  final ThemePackTapBurst? tapBurst;
  final List<Color>? bubbleGradient;
  final List<Color>? bubbleGradientDark;
  final String? charmShape;
  final Color? frameAccent;
  final String? modalStyle;

  bool get hasAmbient => rays != null || emitters.isNotEmpty;

  static ThemePackFx? fromThemeMap(Map<String, dynamic>? theme) {
    final raw = theme?['fx'];
    if (raw is! Map) return null;
    final rays = ThemePackRays.fromJson(raw['rays']);
    final emitters = <ThemePackEmitter>[];
    if (raw['emitters'] is List) {
      for (final item in raw['emitters'] as List) {
        final e = ThemePackEmitter.fromJson(item);
        if (e != null) emitters.add(e);
      }
    }
    final tapBurst = ThemePackTapBurst.fromJson(raw['tapBurst']);
    final bgLight = raw['bubbleGradient'] is List
        ? _parseColorList(raw['bubbleGradient'], const [])
        : const <Color>[];
    final bgDark = raw['bubbleGradientDark'] is List
        ? _parseColorList(raw['bubbleGradientDark'], const [])
        : const <Color>[];
    final charm = raw['charmShape']?.toString().trim();
    final frameAccent = _parseHexColor(raw['frameAccent']);
    final modalStyle = raw['modalStyle']?.toString().trim();

    if (rays == null &&
        emitters.isEmpty &&
        tapBurst == null &&
        bgLight.length < 2 &&
        bgDark.length < 2 &&
        (charm == null || charm.isEmpty) &&
        frameAccent == null &&
        (modalStyle == null || modalStyle.isEmpty)) {
      return null;
    }
    return ThemePackFx(
      rays: rays,
      emitters: List.unmodifiable(emitters),
      tapBurst: tapBurst,
      bubbleGradient: bgLight.length >= 2 ? List.unmodifiable(bgLight) : null,
      bubbleGradientDark: bgDark.length >= 2 ? List.unmodifiable(bgDark) : null,
      charmShape: (charm != null && charm.isNotEmpty) ? charm : null,
      frameAccent: frameAccent,
      modalStyle: (modalStyle != null && modalStyle.isNotEmpty)
          ? modalStyle
          : null,
    );
  }
}

typedef ThemePackBytesDownloader = Future<Uint8List> Function(
  String packId,
  String relPath,
  String hash,
);

/// Silent background installer & local cache for hot-loaded Theme Resource Packs.
/// Automatically downloads new or updated packs announced in the catalog without
/// user prompts, verifies SHA-256 integrity, caches files on disk, and decodes
/// custom particle sprites for 60/120fps Canvas rendering.
class ThemePackManager {
  ThemePackManager._();

  static final ThemePackManager instance = ThemePackManager._();

  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  Directory? _rootDir;
  Future<Directory> Function()? _dirProvider;
  ThemePackBytesDownloader? _downloader;
  final Map<String, String> _installedHashByPack = {};
  final Map<String, Map<String, File>> _filesByPack = {};
  final Map<String, ui.Image> _sprites = {};
  final Map<String, Future<bool>> _inFlight = {};

  @visibleForTesting
  void configureForTest({
    Future<Directory> Function()? dirProvider,
    ThemePackBytesDownloader? downloader,
  }) {
    _dirProvider = dirProvider;
    _downloader = downloader;
    _rootDir = null;
    _installedHashByPack.clear();
    _filesByPack.clear();
    _sprites.clear();
    _inFlight.clear();
  }

  @visibleForTesting
  void resetForTest() => configureForTest();

  Future<Directory?> _resolveRoot() async {
    if (_rootDir != null) return _rootDir;
    try {
      final base = _dirProvider != null
          ? await _dirProvider!()
          : await getApplicationSupportDirectory();
      final dir = Directory('${base.path}/star_shop_packs');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      _rootDir = dir;
      return dir;
    } catch (_) {
      return null;
    }
  }

  ThemePackManifest? manifestOf(int suiteId) =>
      ThemePackManifest.fromThemeMap(ShopCatalog.themeOf(suiteId));

  ThemePackFx? fxOf(int suiteId) =>
      ThemePackFx.fromThemeMap(ShopCatalog.themeOf(suiteId));

  bool isPackInstalled(String packId, String hash) =>
      _installedHashByPack[packId] == hash;

  File? localFile(String packId, String relPath) {
    final f = _filesByPack[packId]?[relPath];
    if (f != null) return f;
    return null;
  }

  File? wallpaperFile(int suiteId) {
    final m = manifestOf(suiteId);
    if (m != null && m.wallpaper.isNotEmpty) {
      return localFile(m.id, m.wallpaper);
    }
    final url = ShopCatalog.wallpaperUrlOf(suiteId);
    if (url.startsWith('pack://')) {
      final rest = url.substring('pack://'.length);
      final slash = rest.indexOf('/');
      if (slash > 0) {
        return localFile(rest.substring(0, slash), rest.substring(slash + 1));
      }
    }
    return null;
  }

  File? iconFile(int suiteId, String iconName) {
    final m = manifestOf(suiteId);
    if (m == null) return null;
    final rel = m.icons[iconName];
    if (rel == null || rel.isEmpty) return null;
    return localFile(m.id, rel);
  }

  File? ornamentFile(int suiteId, String key) {
    final m = manifestOf(suiteId);
    if (m == null) return null;
    final rel = m.ornaments[key];
    if (rel == null || rel.isEmpty) return null;
    return localFile(m.id, rel);
  }

  ui.Image? spriteImage(int suiteId, String relPath) {
    final m = manifestOf(suiteId);
    if (m == null || relPath.isEmpty) return null;
    return _sprites['${m.id}/${m.hash}/$relPath'];
  }

  String buildServerFileUrl(String packId, String relPath, {String hash = ''}) {
    final encodedPack = Uri.encodeQueryComponent(packId);
    final encodedFile = Uri.encodeQueryComponent(relPath);
    final v = hash.isNotEmpty ? '&v=${Uri.encodeQueryComponent(hash)}' : '';
    return '/api/star-shop/pack/file?pack=$encodedPack&file=$encodedFile$v';
  }

  /// Disk-only startup hydration: indexes already-installed packs on local disk
  /// without issuing any network requests, so Frame 1 of the app renders the
  /// user's hot-installed theme wallpaper, icons, ornaments and FX immediately.
  Future<void> hydrateLocalPacks(Iterable<StarSuiteProduct> products) async {
    if (kIsWeb) return;
    if (_isFlutterTestEnv && _downloader == null && _dirProvider == null) {
      return;
    }
    final root = await _resolveRoot();
    if (root == null) return;
    for (final p in products) {
      final manifest = ThemePackManifest.fromThemeMap(p.theme);
      if (manifest == null || manifest.files.isEmpty) continue;
      if (_installedHashByPack[manifest.id] == manifest.hash) continue;
      try {
        final versionDir = Directory('${root.path}/${manifest.id}/${manifest.hash}');
        final flagFile = File('${versionDir.path}/_complete.flag');
        if (!await flagFile.exists()) continue;
        final verified = await _indexVerifiedFiles(versionDir, manifest);
        if (verified != null) {
          _activatePack(manifest, verified);
        }
      } catch (_) {
        // Ignore broken local cache; background syncSuites will repair it.
      }
    }
  }

  /// Triggered automatically when [ShopCatalog.register] receives server suites.
  /// Silently downloads and installs any new or updated packs in the background.
  Future<void> syncSuites(Iterable<StarSuiteProduct> products) async {
    if (kIsWeb) return;
    if (_isFlutterTestEnv && _downloader == null && _dirProvider == null) {
      return;
    }
    final tasks = <Future<void>>[];
    for (final p in products) {
      final manifest = ThemePackManifest.fromThemeMap(p.theme);
      if (manifest == null || manifest.files.isEmpty) continue;
      tasks.add(ensureInstalled(manifest));
    }
    if (tasks.isNotEmpty) {
      await Future.wait(tasks);
    }
  }

  Future<bool> ensureInstalled(ThemePackManifest manifest) {
    if (_installedHashByPack[manifest.id] == manifest.hash) {
      return Future<bool>.value(true);
    }
    final flightKey = '${manifest.id}:${manifest.hash}';
    final existing = _inFlight[flightKey];
    if (existing != null) return existing;
    final future = _installInternal(manifest).whenComplete(() {
      _inFlight.remove(flightKey);
    });
    _inFlight[flightKey] = future;
    return future;
  }

  Future<bool> _installInternal(ThemePackManifest manifest) async {
    try {
      final root = await _resolveRoot();
      if (root == null) return false;

      final packBase = Directory('${root.path}/${manifest.id}');
      final versionDir = Directory('${packBase.path}/${manifest.hash}');
      final flagFile = File('${versionDir.path}/_complete.flag');

      if (await flagFile.exists()) {
        final verified = await _indexVerifiedFiles(versionDir, manifest);
        if (verified != null) {
          _activatePack(manifest, verified);
          return true;
        }
      }

      if (!await versionDir.exists()) {
        await versionDir.create(recursive: true);
      }

      final downloaded = <String, File>{};
      for (final pf in manifest.files) {
        final target = File('${versionDir.path}/${pf.path}');
        if (!await target.parent.exists()) {
          await target.parent.create(recursive: true);
        }
        if (await target.exists()) {
          final existingBytes = await target.readAsBytes();
          if (sha256.convert(existingBytes).toString() == pf.sha256Hex) {
            downloaded[pf.path] = target;
            continue;
          }
        }
        final bytes = await _downloadFile(manifest.id, pf.path, manifest.hash);
        if (bytes == null) return false;
        final actual = sha256.convert(bytes).toString();
        if (actual != pf.sha256Hex) return false;
        final tmp = File('${target.path}.tmp');
        await tmp.writeAsBytes(bytes, flush: true);
        if (await target.exists()) await target.delete();
        await tmp.rename(target.path);
        downloaded[pf.path] = target;
      }

      await flagFile.writeAsString('${manifest.version}:${manifest.hash}');
      _activatePack(manifest, downloaded);
      unawaited(_cleanupOldVersions(packBase, keepHash: manifest.hash));
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, File>?> _indexVerifiedFiles(
    Directory versionDir,
    ThemePackManifest manifest,
  ) async {
    final map = <String, File>{};
    for (final pf in manifest.files) {
      final f = File('${versionDir.path}/${pf.path}');
      if (!await f.exists()) return null;
      map[pf.path] = f;
    }
    return map;
  }

  void _activatePack(ThemePackManifest manifest, Map<String, File> files) {
    _installedHashByPack[manifest.id] = manifest.hash;
    _filesByPack[manifest.id] = Map.unmodifiable(files);
    if (manifest.wallpaper.isNotEmpty) {
      final wf = files[manifest.wallpaper];
      final activeLook = Wardrobe.applied.value;
      final activeSuite = activeLook.length > 1 && activeLook[1] > 0
          ? activeLook[1]
          : (activeLook.isNotEmpty ? activeLook[0] : 0);
      if (wf != null && activeSuite > 0 && manifestOf(activeSuite)?.id == manifest.id) {
        Wardrobe.rememberPackWallpaper(activeSuite, wf);
      }
    }
    for (final rel in manifest.particles) {
      final f = files[rel];
      if (f != null) {
        unawaited(_decodeSprite('${manifest.id}/${manifest.hash}/$rel', f));
      }
    }
    revision.value++;
    ShopCatalog.notifyPackInstalled();
  }

  Future<void> _decodeSprite(String key, File file) async {
    if (_sprites.containsKey(key)) return;
    try {
      final bytes = await file.readAsBytes();
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: 96,
        targetHeight: 96,
      );
      final frame = await codec.getNextFrame();
      _sprites[key] = frame.image;
      revision.value++;
    } catch (_) {
      // Fall back to vector shape cleanly if sprite decode fails.
    }
  }

  Future<Uint8List?> _downloadFile(
    String packId,
    String relPath,
    String hash,
  ) async {
    try {
      if (_downloader != null) {
        return await _downloader!(packId, relPath, hash);
      }
      final resp = await HttpUtil().get(
        '/api/star-shop/pack/file',
        queryParameters: {'pack': packId, 'file': relPath, 'v': hash},
        options: Options(responseType: ResponseType.bytes),
      );
      final data = resp.data;
      if (data is Uint8List) return data;
      if (data is List<int>) return Uint8List.fromList(data);
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _cleanupOldVersions(
    Directory packBase, {
    required String keepHash,
  }) async {
    try {
      if (!await packBase.exists()) return;
      await for (final entity in packBase.list()) {
        if (entity is Directory) {
          final name = entity.path.split(Platform.pathSeparator).last;
          if (name != keepHash) {
            await entity.delete(recursive: true);
          }
        }
      }
    } catch (_) {
      // Best-effort cache cleanup.
    }
  }
}

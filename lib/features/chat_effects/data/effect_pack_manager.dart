import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../../../utils/http.dart';
import '../../../utils/storageUtil.dart';
import '../../points/points_api.dart';
import '../domain/chat_effect_sticker.dart';

bool get _isFlutterTestEnv {
  if (kIsWeb) return false;
  try {
    return Platform.environment['FLUTTER_TEST'] == 'true';
  } catch (_) {
    return false;
  }
}

Color _parseColor(Object? raw, Color fallback) {
  if (raw is! String) return fallback;
  final s = raw.trim().replaceFirst('#', '');
  if (s.length == 6) {
    final v = int.tryParse(s, radix: 16);
    if (v != null) return Color(0xFF000000 | v);
  } else if (s.length == 8) {
    final v = int.tryParse(s, radix: 16);
    if (v != null) return Color(v);
  }
  return fallback;
}

class EffectPackFile {
  const EffectPackFile({
    required this.path,
    required this.size,
    required this.sha256Hex,
  });

  final String path;
  final int size;
  final String sha256Hex;

  static EffectPackFile? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final path = raw['path']?.toString().trim() ?? '';
    final sha = raw['sha256']?.toString().trim().toLowerCase() ?? '';
    final size = raw['size'] is num ? (raw['size'] as num).toInt() : 0;
    if (!EffectPackManifest.isSafeRelPath(path) || sha.length != 64) {
      return null;
    }
    return EffectPackFile(path: path, size: size, sha256Hex: sha);
  }
}

class EffectPackFx {
  const EffectPackFx({
    this.mode = 'heroWave',
    this.colors = const [
      Color(0xFFFEF08A),
      Color(0xFFF59E0B),
      Color(0xFF34D399),
    ],
    this.particleCount = 28,
    this.clouds = true,
    this.shockwave = true,
    this.shatter = false,
    this.words = const <String>[],
  });

  /// Supported universal modes:
  /// 'animatedWebp' | 'heroWave' | 'rainBounce' | 'splatStamp' | 'impactStrike' | 'auroraDrift'
  final String mode;
  final List<Color> colors;
  final int particleCount;
  final bool clouds;
  final bool shockwave;
  final bool shatter;
  final List<String> words;

  static EffectPackFx fromJson(Object? raw, {bool hasAnim = false, bool hasHero = false}) {
    if (raw is! Map) {
      return EffectPackFx(
        mode: hasAnim ? 'animatedWebp' : (hasHero ? 'heroWave' : 'rainBounce'),
      );
    }
    final mode = (raw['mode']?.toString().trim() ?? '').isNotEmpty
        ? raw['mode'].toString().trim()
        : (hasAnim ? 'animatedWebp' : (hasHero ? 'heroWave' : 'rainBounce'));
    final colors = <Color>[];
    if (raw['colors'] is List) {
      for (final c in raw['colors'] as List) {
        colors.add(_parseColor(c, const Color(0xFFFEF08A)));
      }
    }
    final words = <String>[];
    if (raw['words'] is List) {
      for (final w in raw['words'] as List) {
        final s = w.toString().trim();
        if (s.isNotEmpty) words.add(s);
      }
    }
    final count = raw['particleCount'] is num
        ? (raw['particleCount'] as num).toInt().clamp(6, 60)
        : 28;
    return EffectPackFx(
      mode: mode,
      colors: colors.isEmpty
          ? const [Color(0xFFFEF08A), Color(0xFFF59E0B), Color(0xFF34D399)]
          : List<Color>.unmodifiable(colors),
      particleCount: count,
      clouds: raw['clouds'] is bool ? raw['clouds'] as bool : true,
      shockwave: raw['shockwave'] is bool ? raw['shockwave'] as bool : true,
      shatter: raw['shatter'] is bool ? raw['shatter'] as bool : false,
      words: List<String>.unmodifiable(words),
    );
  }
}

class EffectPackManifest {
  const EffectPackManifest({
    required this.id,
    required this.version,
    required this.hash,
    required this.thumb,
    required this.hero,
    required this.animation,
    required this.particles,
    required this.files,
  });

  final String id;
  final int version;
  final String hash;
  final String thumb;
  final String hero;
  final String animation;
  final List<String> particles;
  final List<EffectPackFile> files;

  static final _packIdRe = RegExp(r'^[a-z0-9][a-z0-9_-]{0,31}$');
  static final _relPathRe = RegExp(
    r'^(?:(?:sprites|particles)/)?[a-zA-Z0-9][a-zA-Z0-9._-]{0,80}\.(?:webp|png|jpg|jpeg|gif)$',
  );

  static bool isValidPackId(String id) => _packIdRe.hasMatch(id);
  static bool isSafeRelPath(String rel) =>
      rel.isNotEmpty &&
      !rel.contains('..') &&
      !rel.contains('\\') &&
      _relPathRe.hasMatch(rel);

  static EffectPackManifest? fromConfig(Map<String, dynamic>? cfg) {
    final raw = cfg?['pack'];
    if (raw is! Map) return null;
    final id = raw['id']?.toString().trim() ?? '';
    final hash = raw['hash']?.toString().trim() ?? '';
    if (!isValidPackId(id) || hash.isEmpty) return null;
    final version = raw['version'] is num ? (raw['version'] as num).toInt().clamp(1, 999999) : 1;
    final thumb = raw['thumb']?.toString().trim() ?? '';
    final hero = raw['hero']?.toString().trim() ?? '';
    final anim = raw['animation']?.toString().trim() ?? '';
    final particles = <String>[];
    if (raw['particles'] is List) {
      for (final item in raw['particles'] as List) {
        final s = item.toString().trim();
        if (isSafeRelPath(s)) particles.add(s);
      }
    }
    final files = <EffectPackFile>[];
    if (raw['files'] is List) {
      for (final item in raw['files'] as List) {
        final pf = EffectPackFile.fromJson(item);
        if (pf != null) files.add(pf);
      }
    }
    return EffectPackManifest(
      id: id,
      version: version,
      hash: hash,
      thumb: isSafeRelPath(thumb) ? thumb : '',
      hero: isSafeRelPath(hero) ? hero : '',
      animation: isSafeRelPath(anim) ? anim : '',
      particles: List<String>.unmodifiable(particles),
      files: List<EffectPackFile>.unmodifiable(files),
    );
  }
}

typedef EffectPackDownloader =
    Future<Uint8List?> Function(String packId, String relPath, String hash);

/// Silent hot-installer & local cache manager for server-hosted `effect_packs/`.
///
/// Mirrors [ThemePackManager]: any newly published effect pack from Admin Center
/// is downloaded, SHA-256 verified, decoded, and registered into [ChatEffectSticker]
/// with zero App update and zero database migrations.
class EffectPackManager {
  EffectPackManager._();
  static final EffectPackManager instance = EffectPackManager._();

  static const _catalogCacheKey = 'star_effect_pack_catalog_v1';

  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  final Map<String, EffectPackManifest> _manifestByEffectId = {};
  final Map<String, EffectPackFx> _fxByEffectId = {};
  final Map<String, String> _installedHashByPack = {};
  final Map<String, Map<String, File>> _filesByPack = {};
  final Map<String, ui.Image> _decodedImages = {};
  final Map<String, Future<bool>> _inFlight = {};

  Directory? _overrideRootDir;
  EffectPackDownloader? _downloader;
  DateTime? _lastLookupAt;
  bool _lookupInFlight = false;
  bool _restoredCache = false;

  @visibleForTesting
  void configureForTest({
    Directory? rootDir,
    EffectPackDownloader? downloader,
  }) {
    _overrideRootDir = rootDir;
    _downloader = downloader;
    _manifestByEffectId.clear();
    _fxByEffectId.clear();
    _installedHashByPack.clear();
    _filesByPack.clear();
    _decodedImages.clear();
    _inFlight.clear();
    _restoredCache = false;
    ChatEffectSticker.clearDynamic();
  }

  EffectPackManifest? manifestOf(String effectId) =>
      _manifestByEffectId[effectId];

  EffectPackFx fxOf(String effectId) =>
      _fxByEffectId[effectId] ?? const EffectPackFx();

  File? _fileOf(String effectId, String rel) {
    if (rel.isEmpty) return null;
    final m = _manifestByEffectId[effectId];
    if (m == null) return null;
    return _filesByPack[m.id]?[rel];
  }

  File? thumbFile(String effectId) {
    final m = _manifestByEffectId[effectId];
    if (m == null || m.thumb.isEmpty) return null;
    return _fileOf(effectId, m.thumb);
  }

  File? animFile(String effectId) {
    final m = _manifestByEffectId[effectId];
    if (m == null || m.animation.isEmpty) return null;
    return _fileOf(effectId, m.animation);
  }

  ui.Image? heroImage(String effectId) {
    final m = _manifestByEffectId[effectId];
    if (m == null || m.hero.isEmpty) return null;
    return _decodedImages['${m.id}/${m.hash}/${m.hero}'];
  }

  List<ui.Image> particleImages(String effectId) {
    final m = _manifestByEffectId[effectId];
    if (m == null || m.particles.isEmpty) return const [];
    final out = <ui.Image>[];
    for (final rel in m.particles) {
      final img = _decodedImages['${m.id}/${m.hash}/$rel'];
      if (img != null) out.add(img);
    }
    return out;
  }

  /// Restores cached dynamic effect descriptors from local storage at startup.
  void restoreCachedCatalog() {
    if (_restoredCache) return;
    _restoredCache = true;
    try {
      final raw = StorageUtil.getString(_catalogCacheKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        final items = decoded
            .whereType<Map>()
            .map((m) => Map<String, dynamic>.from(m))
            .toList(growable: false);
        if (items.isNotEmpty) {
          unawaited(syncRawEffects(items, persist: false));
        }
      }
    } catch (_) {}
  }

  /// Registers and silently downloads all hot-packed effects returned by `shop` or `effectLookup`.
  Future<void> syncRawEffects(
    Iterable<Map<String, dynamic>> rawEffects, {
    bool persist = true,
  }) async {
    final persistList = <Map<String, dynamic>>[];
    final tasks = <Future<bool>>[];
    bool registryChanged = false;

    for (final raw in rawEffects) {
      final id = (raw['id'] ?? '').toString().trim();
      if (id.isEmpty) continue;
      final cfg = raw['config'] is Map
          ? Map<String, dynamic>.from(raw['config'] as Map)
          : const <String, dynamic>{};
      final manifest = EffectPackManifest.fromConfig(cfg);
      if (manifest == null) continue;

      persistList.add(raw);
      _manifestByEffectId[id] = manifest;
      _fxByEffectId[id] = EffectPackFx.fromJson(
        cfg['fx'],
        hasAnim: manifest.animation.isNotEmpty,
        hasHero: manifest.hero.isNotEmpty,
      );

      final builtIn = ChatEffectSticker.builtInById(id);
      final title = (raw['title'] as String?)?.trim().isNotEmpty == true
          ? (raw['title'] as String).trim()
          : (builtIn?.title ?? id);
      final tokenName =
          (cfg['tokenName'] as String?)?.trim().isNotEmpty == true
          ? (cfg['tokenName'] as String).trim()
          : (builtIn?.tokenName ?? title);
      final subtitle =
          (raw['subtitle'] as String?) ?? (builtIn?.subtitle ?? '');
      final badge = (raw['badge'] as String?) ?? (builtIn?.badge ?? '热更上新');
      final category =
          (raw['category'] as String?) ?? (builtIn?.category ?? 'epic');
      final price =
          (raw['price'] as num?)?.toInt() ?? (builtIn?.defaultPrice ?? 128);
      final emoji = (cfg['emoji'] as String?)?.trim().isNotEmpty == true
          ? (cfg['emoji'] as String).trim()
          : (builtIn?.emoji ?? '✨');
      final scene = (cfg['scene'] as String?) ?? (builtIn?.scene ?? '');
      final primary = _parseColor(
        cfg['primaryColor'],
        builtIn?.primaryColor ?? const Color(0xFFF59E0B),
      );
      final secondary = _parseColor(
        cfg['secondaryColor'],
        builtIn?.secondaryColor ?? const Color(0xFF10B981),
      );
      final durMs = cfg['durationMs'] is num
          ? (cfg['durationMs'] as num).toInt().clamp(1200, 6000)
          : (builtIn?.duration.inMilliseconds ?? 3100);
      final shakeMarks = <double>[];
      if (cfg['shakeMarks'] is List) {
        for (final m in cfg['shakeMarks'] as List) {
          if (m is num) {
            final d = m.toDouble();
            if (d >= 0 && d <= 1) shakeMarks.add(d);
          }
        }
      }

      final sticker = ChatEffectSticker(
        kind: ChatEffectKind.dynamicPack,
        id: id,
        tokenName: tokenName,
        title: title,
        subtitle: subtitle,
        emoji: emoji,
        primaryColor: primary,
        secondaryColor: secondary,
        duration: Duration(milliseconds: durMs),
        isFree: false,
        category: category,
        badge: badge,
        scene: scene,
        defaultPrice: price,
        dynamicPackId: manifest.id,
        shakeMarks: shakeMarks.isNotEmpty
            ? List<double>.unmodifiable(shakeMarks)
            : (builtIn?.shakeMarks ?? const <double>[]),
      );
      if (ChatEffectSticker.registerDynamic(sticker)) {
        registryChanged = true;
      }

      if (_installedHashByPack[manifest.id] != manifest.hash) {
        tasks.add(ensureInstalled(manifest));
      }
    }

    if (persist && persistList.isNotEmpty) {
      try {
        unawaited(
          StorageUtil.setString(_catalogCacheKey, jsonEncode(persistList)),
        );
      } catch (_) {}
    }

    if (registryChanged) revision.value++;
    if (tasks.isNotEmpty) {
      await Future.wait(tasks);
    }
  }

  /// Called when a chat receives an unrecognized `[特效表情:<token>]` wire token:
  /// fetches the latest server effect catalog and downloads the hot pack automatically.
  Future<void> ensureLookupIfUnknown(String content) async {
    final trimmed = content.trim();
    if (!trimmed.startsWith('[特效表情:') || !trimmed.endsWith(']')) return;
    restoreCachedCatalog();
    if (ChatEffectSticker.parse(trimmed) != null) return;
    if (_lookupInFlight || _isFlutterTestEnv) return;
    final now = DateTime.now();
    if (_lastLookupAt != null &&
        now.difference(_lastLookupAt!) < const Duration(seconds: 20)) {
      return;
    }
    _lookupInFlight = true;
    _lastLookupAt = now;
    try {
      final res = await requestPoints({'op': 'effectLookup'});
      if (res['effects'] is List) {
        final list = (res['effects'] as List)
            .whereType<Map>()
            .map((m) => Map<String, dynamic>.from(m))
            .toList(growable: false);
        await syncRawEffects(list);
      }
    } catch (_) {
      // Best-effort lookup; keep plain text fallback if offline.
    } finally {
      _lookupInFlight = false;
    }
  }

  Future<bool> ensureInstalled(EffectPackManifest manifest) {
    if (kIsWeb) return Future.value(false);
    if (_isFlutterTestEnv && _overrideRootDir == null) {
      return Future.value(false);
    }
    if (_installedHashByPack[manifest.id] == manifest.hash) {
      return Future.value(true);
    }
    final key = '${manifest.id}@${manifest.hash}';
    final existing = _inFlight[key];
    if (existing != null) return existing;
    final fut = _installImpl(manifest).whenComplete(() {
      _inFlight.remove(key);
    });
    _inFlight[key] = fut;
    return fut;
  }

  Future<Directory> _rootDir() async {
    if (_overrideRootDir != null) return _overrideRootDir!;
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/effect_packs');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<bool> _installImpl(EffectPackManifest manifest) async {
    try {
      final root = await _rootDir();
      final packBase = Directory('${root.path}/${manifest.id}');
      final versionDir = Directory('${packBase.path}/${manifest.hash}');
      final flagFile = File('${versionDir.path}/.installed');

      if (await flagFile.exists()) {
        final verified = await _indexVerifiedFiles(versionDir, manifest);
        if (verified != null) {
          await _activatePack(manifest, verified);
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
          final bytes = await target.readAsBytes();
          if (sha256.convert(bytes).toString() == pf.sha256Hex) {
            downloaded[pf.path] = target;
            continue;
          }
        }
        final bytes = await _downloadFile(manifest.id, pf.path, manifest.hash);
        if (bytes == null) return false;
        if (sha256.convert(bytes).toString() != pf.sha256Hex) return false;
        final tmp = File('${target.path}.tmp');
        await tmp.writeAsBytes(bytes, flush: true);
        if (await target.exists()) await target.delete();
        await tmp.rename(target.path);
        downloaded[pf.path] = target;
      }

      await flagFile.writeAsString('${manifest.version}:${manifest.hash}');
      await _activatePack(manifest, downloaded);
      await _cleanupOldVersions(packBase, keepHash: manifest.hash);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, File>?> _indexVerifiedFiles(
    Directory versionDir,
    EffectPackManifest manifest,
  ) async {
    final map = <String, File>{};
    for (final pf in manifest.files) {
      final f = File('${versionDir.path}/${pf.path}');
      if (!await f.exists()) return null;
      map[pf.path] = f;
    }
    return map;
  }

  Future<void> _activatePack(
    EffectPackManifest manifest,
    Map<String, File> files,
  ) async {
    _installedHashByPack[manifest.id] = manifest.hash;
    _filesByPack[manifest.id] = Map.unmodifiable(files);
    if (manifest.hero.isNotEmpty) {
      final hf = files[manifest.hero];
      if (hf != null) {
        await _decodeImage('${manifest.id}/${manifest.hash}/${manifest.hero}', hf);
      }
    }
    for (final rel in manifest.particles) {
      final pf = files[rel];
      if (pf != null) {
        await _decodeImage(
          '${manifest.id}/${manifest.hash}/$rel',
          pf,
          maxSide: 128,
        );
      }
    }
    revision.value++;
  }

  Future<void> _decodeImage(String key, File file, {int? maxSide}) async {
    if (_decodedImages.containsKey(key) || _isFlutterTestEnv) return;
    try {
      final bytes = await file.readAsBytes();
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: maxSide,
        targetHeight: maxSide,
      );
      final frame = await codec.getNextFrame();
      _decodedImages[key] = frame.image;
      revision.value++;
    } catch (_) {}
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
        '/api/star-shop/effect-pack/file',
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
    } catch (_) {}
  }
}

import '../../core/config/app_config.dart';

class AndroidRelease {
  final List patches;
  Map<String, Object>? patchFor(int current) {
    for (final p in patches.take(3)) {
      if (p is! Map ||
          p['format'] != 'QX01' ||
          p['from'] != current ||
          current >= code ||
          p['to'] != code) {
        continue;
      }
      final bytes = p['fileSize'], base = p['baseSha256'], hash = p['sha256'];
      final valid = RegExp(r'^[a-f0-9]{64}$');
      if (bytes is int &&
          bytes > 0 &&
          bytes * 5 <= size * 4 &&
          base is String &&
          valid.hasMatch(base) &&
          hash is String &&
          valid.hasMatch(hash)) {
        return {
          'from': current,
          'bytes': bytes,
          'base': base,
          'patchSha': hash,
        };
      }
    }
    return null;
  }

  final int code, size, minimum;
  final String version, sha256, date;
  final List<String> changes;

  AndroidRelease._(
    this.code,
    this.version,
    this.size,
    this.sha256,
    this.date,
    this.changes,
    this.minimum,
    this.patches,
  );
  String get url => '${AppConfig.website}/android/$code.apk';
  bool newerThan(int current) => code > current;
  bool requiredFor(int current) => minimum > current;

  factory AndroidRelease.parse(Map<String, dynamic> json) {
    final code = json['versionCode'];
    final version = json['versionName'];
    final size = json['fileSize'];
    final sha = json['sha256'];
    final date = json['publishDate'];
    final changes = json['changes'];
    final minimum = json['minSupportedVersionCode'] ?? 0;
    if (json['packageName'] != 'com.yxcod.bigchat' ||
        json['abi'] != 'arm64-v8a' ||
        code is! int ||
        code < 1 ||
        code > 2100000000 ||
        version is! String ||
        !RegExp(r'^\d+\.\d+\.\d+$').hasMatch(version) ||
        size is! int ||
        size < 1 ||
        size > 2147483647 ||
        sha is! String ||
        !RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(sha) ||
        minimum is! int ||
        minimum < 0 ||
        minimum > code ||
        date is! String ||
        !RegExp(r'^\d{4}-\d\d-\d\d$').hasMatch(date) ||
        changes is! List ||
        changes.length > 32 ||
        changes.any((e) => e is! String || e.length > 240)) {
      throw const FormatException('无效的全信版本信息');
    }
    return AndroidRelease._(
      code,
      version,
      size,
      sha.toLowerCase(),
      date,
      List<String>.from(changes),
      minimum,
      json['patches'] is List ? json['patches'] : const [],
    );
  }
}

List<AndroidRelease> parseHistory(Object? value) {
  if (value is! List || value.isEmpty || value.length > 100) {
    throw const FormatException();
  }
  final releases = <AndroidRelease>[];
  for (final entry in value) {
    if (entry is! Map<String, dynamic>) throw const FormatException();
    final release = AndroidRelease.parse(entry);
    if (releases.isNotEmpty && releases.last.code <= release.code) {
      throw const FormatException();
    }
    releases.add(release);
  }
  return releases;
}

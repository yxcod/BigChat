import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import '../../core/config/app_config.dart';
import '../../core/media/app_media_url.dart';
import '../../core/media/chat_file.dart';
import '../../core/network/large_transfer.dart';
import '../../utils/http.dart';
import 'reader.dart';

Future<void> purgePrivatePreviews() async {
  try {
    final dir = Directory(
      '${(await getTemporaryDirectory()).path}/private_previews',
    );
    if (await dir.exists()) await dir.delete(recursive: true);
  } on Exception {
    // A temporarily unavailable cache directory must not block launch.
  }
}

class DocumentSource {
  DocumentSource({
    required String name,
    required this.account,
    this.url,
    this.localPath,
    this.privateMessageId,
    this.expires = 0,
    this.viewOnly = false,
    this.size = 0,
  }) : name = chatFileExportName(name),
       assert(url != null || localPath != null);
  final String name, account;
  final String? url, localPath;
  final int? privateMessageId;
  final int expires, size;
  final bool viewOnly;
  bool get sensitive => viewOnly || privateMessageId != null || expires > 0;
  String get type => extension(name);
  String get cacheKey => sha256
      .convert(
        utf8.encode(
          jsonEncode([
            account,
            url == null ? null : AppConfig.diskIdentity(url!),
            name,
            size,
          ]),
        ),
      )
      .toString();
  Directory? _scratch;
  final token = CancelToken();
  bool _complete = false;
  Future<File> load(void Function(double) progress) async {
    if (size > legacyTransferLimit ||
        (localPath != null && await File(localPath!).length() > legacyTransferLimit)) {
      throw const FormatException('too large');
    }
    if (localPath != null) return File(localPath!);
    final temp = await getTemporaryDirectory();
    final root = Directory(
      '${temp.path}/${sensitive ? 'private_previews' : 'document_previews'}',
    );
    await root.create(recursive: true);
    final cacheable = !sensitive && RegExp(r'^[a-z0-9]{1,12}$').hasMatch(type);
    final safeType = cacheable ? type : 'bin';
    final cached = File('${root.path}/$cacheKey.$safeType');
    if (cacheable && await cached.exists() && await _valid(cached)) {
      return cached;
    }
    final dir = _scratch = await root.createTemp();
    final part = File('${dir.path}/$name');
    try {
      if (token.isCancelled) throw const FormatException();
      await HttpUtil().downloadFile(
        privacyAwareMediaUrl(url!, privacy: sensitive),
        part.path,
        cancelToken: token,
        onReceiveProgress: (n, total) {
          if (total > legacyTransferLimit || n > legacyTransferLimit) token.cancel();
          if (total > 0) progress((n / total).clamp(0, 1));
        },
      );
      if (token.isCancelled || !await _valid(part)) {
        throw const FormatException();
      }
      if (cacheable) {
        final file = await part.rename(cached.path);
        await _clean();
        return file;
      }
      return part;
    } catch (_) {
      await _clean();
      rethrow;
    } finally {
      _complete = true;
      if (token.isCancelled) await _clean();
    }
  }

  Future<bool> _valid(File f) async {
    final length = await f.length();
    return length > 0 && (size <= 0 || size == length);
  }

  Future<void> _clean() async {
    try {
      await _scratch?.delete(recursive: true);
    } on FileSystemException {
      /* Already removed or still in use. */
    }
  }

  Future<void> close() async {
    token.cancel();
    if (_complete) await _clean();
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';

import '../config/app_config.dart';

const transferThreshold = 8 * 1024 * 1024;
const driveQuota = 5 * 1024 * 1024 * 1024;
const transferLimit = 4 * 1024 * 1024 * 1024;
const legacyTransferLimit = 300 * 1024 * 1024;
const transferChunk = 960 * 1024;
const transferAccountKey = 'transferAccount';

// A cache-first player can switch to native range playback before reading
// the body. Explicit download/save has no such threshold.
class PreferStreaming implements Exception {
  const PreferStreaming();
}

class TransferFailure implements Exception {
  const TransferFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

void _check(CancelToken? token) {
  if (token?.isCancelled == true) throw token!.cancelError!;
}

Future<void> _hashWorker((String, SendPort) args) async {
  try {
    final digest = await sha256.bind(File(args.$1).openRead()).single;
    args.$2.send(digest.toString());
  } catch (_) {
    args.$2.send(null);
  }
}

Future<String> _hashFile(File file, CancelToken? cancel) async {
  _check(cancel);
  final port = ReceivePort();
  Isolate? isolate;
  try {
    isolate = await Isolate.spawn(
      _hashWorker,
      (file.path, port.sendPort),
      onError: port.sendPort,
      onExit: port.sendPort,
      debugName: 'transfer-sha256',
    );
    final result = await Future.any<dynamic>([
      port.first,
      if (cancel != null) cancel.whenCancel,
    ]);
    _check(cancel);
    if (result is! String) throw const TransferFailure('无法校验本地文件，请重新选择');
    return result;
  } finally {
    port.close();
    isolate?.kill(priority: Isolate.immediate);
  }
}

bool _transient(Object e) {
  if (e is SocketException || e is TimeoutException || e is HttpException) {
    return true;
  }
  if (e is! DioException || CancelToken.isCancel(e)) return false;
  if (e.response != null) {
    return const {
      408,
      429,
      500,
      502,
      503,
      504,
    }.contains(e.response?.statusCode);
  }
  return const {
        DioExceptionType.connectionError,
        DioExceptionType.connectionTimeout,
        DioExceptionType.receiveTimeout,
        DioExceptionType.sendTimeout,
      }.contains(e.type) ||
      e.error is SocketException ||
      e.error is HttpException;
}

// Dio registers callbacks on a token for every request. Sharing one
// long-lived token with thousands of chunks can retain their request bodies.
// Keep a single listener on the caller's token and a short-lived child per POST.
class _CurrentRequest {
  CancelToken? active;
  _CurrentRequest(CancelToken? parent) {
    parent?.whenCancel.then((e) => active?.cancel(e.error));
  }
}

class _Gate {
  final int slots;
  _Gate(this.slots);
  final _waiting = <Completer<void>>[];
  int _used = 0;
  Future<T> run<T>(CancelToken? token, Future<T> Function() work) async {
    _check(token);
    if (_used >= slots) {
      final ready = Completer<void>();
      _waiting.add(ready);
      await Future.any([
        ready.future,
        if (token != null) token.whenCancel.then<void>((_) {}),
      ]);
      if (_waiting.remove(ready)) _check(token);
    } else {
      _used++;
    }
    try {
      _check(token);
      return await work();
    } finally {
      if (_waiting.isEmpty) {
        _used--;
      } else {
        _waiting.removeAt(0).complete();
      }
    }
  }
}

class LargeTransfer {
  LargeTransfer(
    this.dio,
    this.account, {
    this.cacheRoot,
    this.backoff = const Duration(milliseconds: 450),
  });
  final Dio dio;
  final String Function() account;
  final Directory? cacheRoot;
  final Duration backoff;
  static final _uploads = _Gate(2), _downloads = _Gate(3);
  static final _destinations = <String>{}, _sources = <String>{};
  static DateTime? _lastPrune;
  static const paths = {
    '/api/video/download',
    '/api/file/download',
    '/api/drive/download',
    '/api/group/resource/download',
  };

  void _session(String owner, CancelToken? token) {
    _check(token);
    if (owner.isEmpty || account() != owner) {
      throw const TransferFailure('登录账号已变化，传输已停止');
    }
  }

  Future<T> _retry<T>(CancelToken? token, Future<T> Function() attempt) async {
    for (var i = 0; ; i++) {
      _check(token);
      try {
        return await attempt();
      } catch (e) {
        _check(token);
        if (i >= 4 || !_transient(e)) rethrow;
        final delay =
            backoff * (1 << i) + Duration(milliseconds: Random().nextInt(120));
        await Future.any([
          Future<void>.delayed(delay),
          if (token != null) token.whenCancel.then<void>((_) {}),
        ]);
      }
    }
  }

  Future<Response<dynamic>> upload({
    required File file,
    required String owner,
    required String name,
    required String kind,
    int? groupId,
    String? driveRequest,
    String? vaultProof,
    String parent = '',
    bool preserveOnCancel = false,
    void Function(String id)? reserved,
    CancelToken? cancelToken,
    ProgressCallback? onProgress,
  }) => _uploads.run(cancelToken, () async {
    _session(owner, cancelToken);
    final stat = await file.stat();
    final size = stat.size;
    if (stat.type != FileSystemEntityType.file ||
        size <= 0 ||
        size > (kind == 'drive' ? driveQuota + (vaultProof==null?0:3*1024*1024) : transferLimit)) {
      throw TransferFailure(
        kind == 'drive' ? '文件无效或超过 5 GB 上限' : '文件无效或超过 4 GB 上限',
      );
    }
    final digest = await _hashFile(file, cancelToken);
    _session(owner, cancelToken);
    final source = '$owner:$digest';
    if (!_sources.add(source)) throw const TransferFailure('该文件正在上传中');
    final random = Random.secure();
    final request = groupId == null
        ? null
        : sha256
              .convert(List.generate(32, (_) => random.nextInt(256)))
              .toString();
    final clock = Stopwatch()..start();
    int sent = 0;
    void report(int bytes) {
      if (bytes <= sent ||
          (sent > 0 && bytes < size - 1 && clock.elapsedMilliseconds < 80)) {
        return;
      }
      clock.reset();
      sent = bytes;
      onProgress?.call(bytes, size);
    }

    final currentRequest = _CurrentRequest(cancelToken);
    Future<Response<dynamic>> send(
      String op,
      int offset, [
      Uint8List? bytes,
    ]) async {
      final cancelling = op == 'cancel';
      _session(owner, cancelling ? null : cancelToken);
      final child = currentRequest.active = cancelling ? null : CancelToken();
      late final Response<dynamic> response;
      try {
        response = await dio.post<dynamic>(
          '/api/transfer',
          queryParameters: {
            'op': op,
            'userName': owner,
            'name': name,
            'kind': kind,
            'size': size,
            'offset': offset,
            if (kind == 'drive') ...{'request': driveRequest, 'parent': parent},
            if (groupId != null) ...{'groupId': groupId, 'request': request},
          },
          data: bytes,
          cancelToken: child,
          options: Options(
            contentType: 'application/octet-stream',
            headers: {'X-File-SHA256': digest,if(vaultProof!=null)'X-Vault-Proof':vaultProof},
            extra: {transferAccountKey: owner},
            followRedirects: false,
            sendTimeout: const Duration(minutes: 2),
            receiveTimeout: op == 'finish'
                ? const Duration(minutes: 4)
                : const Duration(seconds: 30),
          ),
          onSendProgress: bytes == null
              ? null
              : (n, _) => report(min(size - 1, offset + n)),
        );
      } finally {
        currentRequest.active = null;
      }
      final map = response.data;
      if (map is! Map ||
          map['code'] != 100 ||
          map['offset'] is! int ||
          map['offset'] < 0 ||
          map['offset'] > size) {
        throw const TransferFailure('服务器返回了无效的传输进度');
      }
      return response;
    }

    try {
      final start = await _retry(cancelToken, () => send('status', 0));
      if (kind == 'drive') {
        if (start.data['complete'] == true) {
          if (start.data['sha256'] != digest || start.data['offset'] != size) {
            throw const TransferFailure('云盘文件校验失败');
          }
          report(size);
          return start;
        }
        reserved?.call(start.data['item']['id'] as String);
      }
      int offset = start.data['offset'];
      report(min(size - 1, offset));
      final handle = await file.open();
      try {
        await handle.setPosition(offset);
        while (offset < size) {
          _session(owner, cancelToken);
          final length = min(transferChunk, size - offset);
          final bytes = await handle.read(length);
          if (bytes.length != length) {
            throw const TransferFailure('源文件已发生变化，请重新选择');
          }
          final ack = await _retry(
            cancelToken,
            () => send('append', offset, bytes),
          );
          if (ack.data['offset'] != offset + length) {
            throw const TransferFailure('服务器进度不同步，请重新选择同一文件继续');
          }
          offset += length;
          report(min(size - 1, offset));
        }
      } finally {
        await handle.close();
      }
      final current = await file.stat();
      if (current.size != size || current.modified != stat.modified) {
        throw const TransferFailure('源文件已发生变化，请重新选择');
      }
      final result = await _retry(cancelToken, () => send('finish', size));
      _session(owner, cancelToken);
      if (result.data['complete'] != true ||
          result.data['sha256'] != digest ||
          result.data['offset'] != size) {
        throw const TransferFailure('服务器未确认文件完整，请重试');
      }
      report(size);
      return result;
    } catch (e) {
      if (!preserveOnCancel &&
          cancelToken?.isCancelled == true &&
          owner == account()) {
        unawaited(send('cancel', 0).then<void>((_) {}, onError: (Object _) {}));
      }
      if (e is DioException) {
        switch (e.response?.statusCode) {
          case 404:
          case 405:
            throw const TransferFailure('服务器尚未启用大文件传输');
          case 452:
            throw const TransferFailure('云盘空间不足，请清理回收站或取消待上传文件');
          case 453:
            throw const TransferFailure('已达到云盘文件数量上限');
          case 413:
            throw const TransferFailure('文件超过服务器大小限制');
          case 415:
            throw const TransferFailure('不支持该视频格式');
          case 409:
            throw const TransferFailure('上传进度冲突，请重新选择文件');
          case 422:
            throw const TransferFailure('文件校验失败，请重新选择文件');
          case 429:
            throw const TransferFailure('传输任务较多，请稍后重试或继续之前的文件');
        }
      }
      rethrow;
    } finally {
      _sources.remove(source);
    }
  });
  Future<void> _prune(Directory root) async {
    final now = DateTime.now();
    if (_lastPrune != null &&
        now.difference(_lastPrune!) < const Duration(minutes: 30)) {
      return;
    }
    _lastPrune = now;
    try {
      await for (final entry in root.list(followLinks: false)) {
        if (entry is! File ||
            _destinations.contains(entry.path.split('.partial').first)) {
          continue;
        }
        if (now.difference(await entry.lastModified()) >
            const Duration(hours: 24)) {
          await entry.delete();
        }
      }
    } on FileSystemException {
      // A temporary cache cleanup failure must not block the next transfer.
    }
  }

  Future<Response<dynamic>> download(
    String url,
    String target, {
    int? streamAbove,
    CancelToken? cancelToken,
    ProgressCallback? onProgress,
  }) {
    final owner = account();
    final limit = Uri.parse(url).path == "/api/drive/download"
        ? driveQuota
        : transferLimit;
    return _downloads.run(cancelToken, () async {
      _session(owner, cancelToken);
      final root =
          cacheRoot ??
          Directory('${(await getTemporaryDirectory()).path}/qx_transfers');
      await root.create(recursive: true);
      final key = sha256
          .convert(
            utf8.encode(jsonEncode([owner, AppConfig.transferIdentity(url)])),
          )
          .toString();
      final base = '${root.path}/$key';
      if (!_destinations.add(base)) throw const TransferFailure('该文件正在下载中');
      final partial = File('$base.partial'), info = File('$base.partial.meta');
      Future<void> reset() async {
        if (await partial.exists()) await partial.delete();
        if (await info.exists()) await info.delete();
      }

      try {
        unawaited(_prune(root));
        if (await partial.exists() &&
            DateTime.now().difference(await partial.lastModified()) >
                const Duration(hours: 24)) {
          await reset();
        }
        return await _retry(cancelToken, () async {
          _session(owner, cancelToken);
          int offset = 0;
          String? previous;
          int? priorTotal;
          if (await partial.exists() && await info.exists()) {
            final fields = await info.readAsLines();
            if (fields.length == 2 &&
                RegExp(r'^"[a-z0-9-]{1,100}"$').hasMatch(fields.first)) {
              previous = fields.first;
              priorTotal = int.tryParse(fields.last);
              offset = await partial.length();
              if (offset >= (priorTotal ?? 0) || (priorTotal ?? 0) > limit) {
                offset = 0;
              }
            }
          }
          final response = await dio.get<ResponseBody>(
            url,
            options: Options(
              responseType: ResponseType.stream,
              followRedirects: false,
              extra: {transferAccountKey: owner},
              receiveTimeout: const Duration(seconds: 45),
              headers: {
                'Accept-Encoding': 'identity',
                if (offset > 0) ...{
                  'Range': 'bytes=$offset-',
                  'If-Range': previous,
                },
              },
            ),
            cancelToken: cancelToken,
          );
          final body = response.data!;
          final headers = response.headers;
          final tag = headers.value('etag');
          final digest = headers.value('x-content-sha256');
          final size = int.tryParse(headers.value('content-length') ?? '');
          final sensitive = (headers.value('cache-control') ?? '')
              .toLowerCase()
              .contains('no-store');
          final resumable =
              !sensitive &&
              tag != null &&
              RegExp(r'^"[a-z0-9-]{1,100}"$').hasMatch(tag);
          bool consumed = false;
          try {
            if (response.statusCode == 200) {
              offset = 0;
              await reset();
            } else if (response.statusCode != 206 ||
                offset <= 0 ||
                tag != previous ||
                !resumable) {
              await reset();
              throw const TransferFailure('文件版本变化，请重新下载');
            }
            final contentRange = headers.value('content-range');
            if (size == null ||
                size <= 0 ||
                size + offset > limit ||
                (offset > 0 && priorTotal != offset + size) ||
                (offset > 0 &&
                    contentRange !=
                        'bytes $offset-${offset + size - 1}/${offset + size}') ||
                (offset == 0 && contentRange != null) ||
                (digest != null &&
                    (!RegExp(r'^[0-9a-f]{64}$').hasMatch(digest) ||
                        tag != '"sha256-$digest"')) ||
                (tag?.startsWith('"sha256-') == true && digest == null)) {
              await reset();
              throw const TransferFailure('下载范围或文件长度异常');
            }
            final total = size + offset;
            if (streamAbove != null && total > streamAbove) {
              throw const PreferStreaming();
            }
            if (resumable && offset == 0) {
              await info.writeAsString('$tag\n$total', flush: true);
            }
            final output = await partial.open(
              mode: offset == 0 ? FileMode.write : FileMode.append,
            );
            int received = offset;
            final clock = Stopwatch()..start();
            try {
              consumed = true;
              // Await disk writes to apply backpressure. Keep transport errors
              // separate from file sink errors when the socket closes early.
              await for (final block in body.stream.timeout(
                const Duration(seconds: 45),
              )) {
                _session(owner, cancelToken);
                received += block.length;
                if (received > total) {
                  throw const TransferFailure('下载文件超出预期大小');
                }
                await output.writeFrom(block);
                if (clock.elapsedMilliseconds >= 80 ||
                    received == offset + block.length ||
                    received == total) {
                  onProgress?.call(min(received, total - 1), total);
                  clock.reset();
                }
              }
              await output.flush();
            } finally {
              await output.close();
            }
            _session(owner, cancelToken);
            if (received != total || await partial.length() != total) {
              throw const HttpException('文件接收不完整');
            }
            if (digest != null &&
                await _hashFile(partial, cancelToken) != digest) {
              await reset();
              throw const TransferFailure('下载文件校验失败，请重新下载');
            }
            _session(owner, cancelToken);
            final destination = File(target);
            await destination.parent.create(recursive: true);
            _session(owner, cancelToken);
            await partial.rename(destination.path);
            try {
              if (await info.exists()) await info.delete();
            } on FileSystemException {
              // The verified file is published. A leftover validator is stale.
            }
            onProgress?.call(total, total);
            headers.set('content-length', total);
            headers.removeAll('content-range');
            response.statusCode = 200;
            return response;
          } catch (e) {
            if (!resumable ||
                (size != null &&
                    await partial.exists() &&
                    await partial.length() >= offset + size)) {
              await reset();
            }
            rethrow;
          } finally {
            if (!consumed) {
              await body.stream.listen(null, onError: (Object _) {}).cancel();
            }
          }
        });
      } on DioException catch (e) {
        if (const {401, 403, 404, 410, 416}.contains(e.response?.statusCode)) {
          await reset();
        }
        rethrow;
      } finally {
        _destinations.remove(base);
      }
    });
  }
}

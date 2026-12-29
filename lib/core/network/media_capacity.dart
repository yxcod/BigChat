import 'package:dio/dio.dart';

const mediaFullMessage = '服务器空间不足发送失败';

bool serverStorageFull(Object error) =>
    error is DioException && error.response?.statusCode == 507;

String uploadFailure(Object error, String fallback) =>
    error is DioException && error.response?.statusCode == 413
    ? '文件超过单次上传限制，请压缩文件或减小文件大小'
    : serverStorageFull(error)
    ? mediaFullMessage
    : fallback;

// Only server multipart uploads spool large bodies. LAN transfers, downloads
// and ordinary chat operations never need this extra round trip.
bool needsMediaCheck(String path, int bytes) =>
    bytes >= 1024 * 1024 &&
    const {
      '/api/image/upload',
      '/api/video/upload',
      '/api/audio/upload',
      '/api/file/upload',
      '/api/group/resource/upload',
      '/api/group/resource/cover/upload',
    }.contains(path);

Future<void> checkMediaCapacity(Dio dio, RequestOptions request) async {
  final body = request.data;
  if (body is! FormData || !needsMediaCheck(request.uri.path, body.length)) {
    return;
  }
  try {
    await dio.post(
      '/api/media/capacity',
      data: {'bytes': body.length},
      cancelToken: request.cancelToken,
      options: Options(receiveTimeout: const Duration(seconds: 6)),
    );
  } on DioException catch (e) {
    // Older servers have no capacity endpoint. Upload remains authoritative.
    if (const {403, 404, 405}.contains(e.response?.statusCode)) return;
    rethrow;
  }
}

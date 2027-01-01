import 'package:flutter_base/core/network/media_capacity.dart';
import 'dart:async';
import 'dart:typed_data';
import 'dart:io';
import '../core/network/large_transfer.dart';

import 'package:flutter_base/core/config/app_config.dart';
import 'package:dio/dio.dart';
import './gloabl.dart';
import '../core/network/app_connection_monitor.dart';
import '../core/media/voice_message.dart';
import '../core/cache/app_image_cache.dart';

class HttpUtil {
  static void Function()? onSafetyLock;
  static final HttpUtil _instance = HttpUtil._internal();
  static late Dio _dio;
  // 使用GlobalUtil实例
  final GlobalUtil _globalUtil = GlobalUtil();

  LargeTransfer get transfers =>
      LargeTransfer(_dio, () => _globalUtil.userName ?? '');

  factory HttpUtil() {
    return _instance;
  }

  HttpUtil._internal() {
    _dio = Dio(
      BaseOptions(
        baseUrl: _globalUtil.baseURL,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 10),
        sendTimeout: const Duration(seconds: 10),
        headers: {'Content-Type': 'application/json;charset=UTF-8'},
      ),
    );

    // 添加请求拦截器
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final owner = options.extra[transferAccountKey];
          if (owner != null &&
              (owner != _globalUtil.userName || _globalUtil.token?.isNotEmpty != true)) {
            return handler.reject(DioException(
              requestOptions: options,
              type: DioExceptionType.cancel,
              error: '登录状态已变化',
            ));
          }
          if (options.path.startsWith('/api/') &&
              options.baseUrl == AppConfig.apiBaseUrl) {
            options.path = AppConfig.requestUrl('${options.baseUrl}${options.path}');
          } else {
            options.path = AppConfig.requestUrl(options.path);
          }
          if (AppConfig.isServer(options.uri) &&
              _globalUtil.token?.isNotEmpty == true) {
            options.followRedirects = false;
            options.headers['Authorization'] = 'Bearer ${_globalUtil.token}';
            options.headers.addAll(AppConfig.driveHeaders(options.uri, _globalUtil.token!));
            if (options.data is FormData) {
              try {
                await checkMediaCapacity(_dio, options);
              } on DioException catch (e) {
                return handler.reject(e);
              } catch (e) {
                return handler.reject(DioException(requestOptions: options, error: e));
              }
            }
          }
          return handler.next(options);
        },
        onResponse: (response, handler) {
          AppConnectionMonitor.instance.reportHttpReachable();
          // 统一处理响应数据
          if (response.statusCode == 200 ||
              (response.statusCode == 206 &&
                  response.requestOptions.extra.containsKey(transferAccountKey))) {
            return handler.next(response);
          } else {
            return handler.reject(
              DioException(
                requestOptions: response.requestOptions,
                response: response,
                error: '请求失败，状态码：${response.statusCode}',
              ),
            );
          }
        },
        onError: (DioException e, handler) {
          final code = e.response?.statusCode;
          final gateway = const {
            502,
            503,
            504,
            520,
            521,
            522,
            523,
            524,
            530,
          }.contains(code);
          if (gateway && AppConfig.autoRoute) {
            unawaited(AppConfig.routes.gatewayFailed(e.requestOptions.uri));
          } else if (const {
            DioExceptionType.connectionError,
            DioExceptionType.connectionTimeout,
            DioExceptionType.sendTimeout,
            DioExceptionType.receiveTimeout,
            DioExceptionType.badCertificate,
          }.contains(e.type)) {
            // Affect subsequent requests only. Never replay this operation.
            AppConfig.routes.failed(e.requestOptions.uri);
          }
          if (e.response != null && !gateway) {
            AppConnectionMonitor.instance.reportHttpReachable();
            if (e.response?.statusCode == 423 &&
                e.response?.data is Map &&
                e.response?.data['code'] == 107) {
              onSafetyLock?.call();
            }
          } else if (e.type != DioExceptionType.cancel) {
            AppConnectionMonitor.instance.reportHttpUnavailable();
          }
          if (e.requestOptions.extra.containsKey(transferAccountKey)) {
            return handler.next(e);
          }
          // 统一处理错误
          String errorMsg = '网络请求失败';
          if (e.type == DioExceptionType.connectionTimeout) {
            errorMsg = '连接超时';
          } else if (e.type == DioExceptionType.sendTimeout) {
            errorMsg = '发送超时';
          } else if (e.type == DioExceptionType.receiveTimeout) {
            errorMsg = '接收超时';
          } else if (e.type == DioExceptionType.cancel) {
            errorMsg = '请求取消';
          } else if (e.type == DioExceptionType.badResponse) {
            errorMsg = uploadFailure(e, '服务器错误，状态码：${e.response?.statusCode}');
          } else if (e.type == DioExceptionType.unknown) {
            errorMsg = '网络错误，请检查网络连接';
          }

          return handler.reject(
            DioException(
              requestOptions: e.requestOptions,
              response: e.response,
              error: errorMsg,
            ),
          );
        },
      ),
    );
  }

  // GET请求
  Future<Response> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onReceiveProgress,
  }) async {
    return await _dio.get(
      path,
      queryParameters: queryParameters,
      options: options,
      cancelToken: cancelToken,
      onReceiveProgress: onReceiveProgress,
    );
  }

  // POST请求
  Future<Response> post(
    String path, {
    data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
  }) {
    return _dio.post(
      path,
      data: data,
      queryParameters: queryParameters,
      options: options,
      cancelToken: cancelToken,
      onSendProgress: onSendProgress,
      onReceiveProgress: onReceiveProgress,
    );
  }

  // PUT请求
  Future<Response> put(
    String path, {
    data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
  }) {
    return _dio.put(
      path,
      data: data,
      queryParameters: queryParameters,
      options: options,
      cancelToken: cancelToken,
      onSendProgress: onSendProgress,
      onReceiveProgress: onReceiveProgress,
    );
  }

  // DELETE请求
  Future<Response> delete(
    String path, {
    data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    return await _dio.delete(
      path,
      data: data,
      queryParameters: queryParameters,
      options: options,
      cancelToken: cancelToken,
    );
  }

  // 上传文件
  Future<Response> upload(
    String path,
    List<MultipartFile> files, {
    String fieldName = 'files',
    Map<String, dynamic>? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
  }) async {
    FormData formData = FormData.fromMap({...?data, fieldName: files});

    return await _dio.post(
      path,
      data: formData,
      queryParameters: queryParameters,
      options: options,
      cancelToken: cancelToken,
      onSendProgress: onSendProgress,
    );
  }

  // 上传图片
  DioMediaType _imageMediaType(String imageName) {
    final extension = imageName.contains('.')
        ? imageName.split('.').last.toLowerCase()
        : 'jpg';
    return DioMediaType('image', extension == 'jpg' ? 'jpeg' : extension);
  }

  Future<bool> uploadImageFile(
    String imageName,
    String filePath, {
    bool cachePhoto = false,
    String? userName,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
  }) async {
    final file = await MultipartFile.fromFile(
      filePath,
      filename: imageName,
      contentType: _imageMediaType(imageName),
    );
    final owner = userName ?? _globalUtil.userName;
    final uploaded = await _uploadImageMultipart(
      imageName,
      file,
      userName: owner,
      queryParameters: queryParameters,
      options: options,
      cancelToken: cancelToken,
      onSendProgress: onSendProgress,
    );
    // Seed only normal photo uploads. The request's privacy flag is fixed
    // even if the chat switches modes while the upload is in flight.
    if (uploaded &&
        cachePhoto &&
        queryParameters?['privacy']?.toString() != '1' &&
        owner != null &&
        owner == _globalUtil.userName &&
        _globalUtil.token != null) {
      await AppImageCache.cacheUploadedFile(
        _globalUtil.getImageURL(owner, imageName),
        filePath,
      );
    }
    return uploaded;
  }

  Future<bool> uploadImage(
    String imageName,
    Uint8List imageData, {
    String? userName,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
  }) async {
    final file = MultipartFile.fromBytes(
      imageData,
      filename: imageName,
      contentType: _imageMediaType(imageName),
    );
    return _uploadImageMultipart(
      imageName,
      file,
      userName: userName,
      queryParameters: queryParameters,
      options: options,
      cancelToken: cancelToken,
      onSendProgress: onSendProgress,
    );
  }

  Future<bool> _uploadImageMultipart(
    String imageName,
    MultipartFile file, {
    String? userName,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
  }) async {
    final formData = FormData.fromMap({'file': file});
    final finalUserName = userName ?? (_globalUtil.userName ?? '');
    if (finalUserName.isEmpty) {
      throw Exception('无法获取当前用户信息');
    }

    final uploadQueryParameters = <String, dynamic>{
      ...?queryParameters,
      'userName': finalUserName,
      'imageName': imageName,
    };
    final response = await _dio.post(
      '/api/image/upload',
      data: formData,
      queryParameters: uploadQueryParameters,
      options:
          options ??
          Options(
            sendTimeout: const Duration(seconds: 60),
            receiveTimeout: const Duration(seconds: 30),
          ),
      cancelToken: cancelToken,
      onSendProgress: onSendProgress,
    );

    // 解析响应数据
    if (response.data != null && response.data is Map<String, dynamic>) {
      final responseData = response.data as Map<String, dynamic>;
      // 检查code值，100表示上传成功
      if (responseData.containsKey('code') && responseData['code'] == 100) {
        return true;
      } else {
        // 上传失败，抛出异常或返回false
        throw Exception('上传失败，错误码: ${responseData['code']}');
      }
    } else {
      // 响应格式错误
      throw Exception('上传失败，响应格式错误');
    }
  }

  DioMediaType _videoMediaType(String videoName) {
    final extension = videoName.contains('.')
        ? videoName.split('.').last.toLowerCase()
        : 'mp4';
    return switch (extension) {
      'mov' => DioMediaType('video', 'quicktime'),
      'm4v' => DioMediaType('video', 'x-m4v'),
      _ => DioMediaType('video', 'mp4'),
    };
  }

  Future<bool> uploadVideoFile(
    String videoName,
    String filePath, {
    String? userName,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
    bool privacy = false,
  }) async {
    final finalUserName = userName ?? (_globalUtil.userName ?? '');
    if (finalUserName.isEmpty) throw Exception('无法获取当前用户信息');
    final length = await File(filePath).length();
    if (privacy && length > legacyTransferLimit) {
      throw const TransferFailure('隐私消息不能超过300MB');
    }
    if (!privacy && length >= transferThreshold) {
      await transfers.upload(
        file: File(filePath),
        owner: finalUserName,
        kind: 'video',
        name: videoName,
        cancelToken: cancelToken,
        onProgress: onSendProgress,
      );
      return true;
    }
    final file = await MultipartFile.fromFile(
      filePath,
      filename: videoName,
      contentType: _videoMediaType(videoName),
    );
    final response = await _dio.post(
      '/api/video/upload',
      data: FormData.fromMap({'file': file}),
      queryParameters: {
        'userName': finalUserName,
        'videoName': videoName,
        if (privacy) 'privacy': '1',
      },
      options: Options(
        sendTimeout: const Duration(minutes: 20),
        receiveTimeout: const Duration(minutes: 2),
      ),
      cancelToken: cancelToken,
      onSendProgress: onSendProgress,
    );
    final data = response.data;
    if (data is Map && data['code'] == 100) return true;
    throw Exception(data is Map ? (data['message'] ?? '视频上传失败') : '视频上传失败');
  }

  Future<bool> uploadChatFile(
    String fileName,
    String filePath, {
    String? userName,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
    bool privacy = false,
  }) async {
    final finalUserName = userName ?? (_globalUtil.userName ?? '');
    if (finalUserName.isEmpty) throw Exception('无法获取当前用户信息');
    final length = await File(filePath).length();
    if (privacy && length > legacyTransferLimit) {
      throw const TransferFailure('隐私消息不能超过300MB');
    }
    if (!privacy && length >= transferThreshold) {
      await transfers.upload(
        file: File(filePath),
        owner: finalUserName,
        kind: 'file',
        name: fileName,
        cancelToken: cancelToken,
        onProgress: onSendProgress,
      );
      return true;
    }
    final file = await MultipartFile.fromFile(filePath, filename: fileName);
    final response = await _dio.post(
      '/api/file/upload',
      data: FormData.fromMap({'file': file}),
      queryParameters: {
        'userName': finalUserName,
        'fileName': fileName,
        if (privacy) 'privacy': '1',
      },
      options: Options(
        sendTimeout: const Duration(minutes: 20),
        receiveTimeout: const Duration(minutes: 2),
      ),
      cancelToken: cancelToken,
      onSendProgress: onSendProgress,
    );
    final data = response.data;
    if (data is Map && data['code'] == 100) return true;
    throw Exception(data is Map ? (data['message'] ?? '文件上传失败') : '文件上传失败');
  }

  Future<bool> uploadAudioFile(
    String audioName,
    String filePath, {
    String? userName,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
    bool privacy = false,
  }) async {
    final finalUserName = userName ?? (_globalUtil.userName ?? '');
    if (finalUserName.isEmpty) throw Exception('无法获取当前用户信息');
    final file = await MultipartFile.fromFile(
      filePath,
      filename: audioName,
      contentType: DioMediaType('audio', 'mp4'),
    );
    final response = await _dio.post(
      '/api/audio/upload',
      data: FormData.fromMap({'file': file}),
      queryParameters: {
        'userName': finalUserName,
        'audioName': audioName,
        if (privacy) 'privacy': '1',
      },
      options: Options(
        sendTimeout: const Duration(minutes: 2),
        receiveTimeout: const Duration(minutes: 1),
      ),
      cancelToken: cancelToken,
      onSendProgress: onSendProgress,
    );
    final data = response.data;
    if (data is Map && data['code'] == 100) return true;
    throw Exception(data is Map ? (data['message'] ?? '语音上传失败') : '语音上传失败');
  }

  Future<VoiceTranscriptionResult> transcribeAudio({
    required String ownerId,
    required String audioName,
  }) async {
    final userName = _globalUtil.userName ?? '';
    if (userName.isEmpty || ownerId.isEmpty || audioName.isEmpty) {
      throw Exception('语音信息不完整');
    }
    try {
      final response = await _dio.post(
        '/api/audio/transcribe',
        data: {
          'userName': userName,
          'ownerId': ownerId,
          'audioName': audioName,
        },
        options: Options(
          sendTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 25),
        ),
      );
      final data = response.data;
      if (data is Map && data['code'] == 100) {
        return VoiceTranscriptionResult.fromJson(data);
      }
      throw Exception(data is Map ? (data['message'] ?? '语音转文字失败') : '语音转文字失败');
    } on DioException catch (error) {
      final data = error.response?.data;
      if (data is Map && data['message']?.toString().isNotEmpty == true) {
        throw Exception(data['message'].toString());
      }
      rethrow;
    }
  }

  Future<Response<dynamic>> downloadFile(
    String url,
    String savePath, {
    int? streamAbove,
    CancelToken? cancelToken,
    ProgressCallback? onReceiveProgress,
  }) {
    final normalized = AppConfig.resourceUrl(url);
    final uri = Uri.tryParse(normalized);
    if (uri != null &&
        AppConfig.isServer(uri) &&
        LargeTransfer.paths.contains(uri.path) &&
        uri.queryParameters['privacy'] != '1' &&
        uri.queryParameters['thumb'] != '1') {
      return transfers.download(
        normalized,
        savePath,
        streamAbove: streamAbove,
        cancelToken: cancelToken,
        onProgress: onReceiveProgress,
      );
    }
    return _dio.download(
      url,
      savePath,
      cancelToken: cancelToken,
      onReceiveProgress: onReceiveProgress,
      options: Options(receiveTimeout: const Duration(minutes: 20)),
    );
  }

  // 下载文件
  Future<Response> download(
    String url,
    String savePath, {
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onReceiveProgress,
  }) async {
    return await _dio.download(
      url,
      savePath,
      queryParameters: queryParameters,
      options: options,
      cancelToken: cancelToken,
      onReceiveProgress: onReceiveProgress,
    );
  }
}

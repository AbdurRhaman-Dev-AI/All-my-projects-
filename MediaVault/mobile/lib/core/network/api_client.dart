import 'package:dio/dio.dart';

import '../constants/api_constants.dart';

class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient({required String baseUrl})
      : baseUrl = _normalizeBaseUrl(baseUrl),
        _dio = Dio(
          BaseOptions(
            baseUrl: _normalizeBaseUrl(baseUrl),
            connectTimeout: ApiConstants.connectTimeout,
            receiveTimeout: ApiConstants.receiveTimeout,
            sendTimeout: ApiConstants.connectTimeout,
            headers: const {'Content-Type': 'application/json'},
          ),
        );

  final String baseUrl;
  final Dio _dio;

  static String _normalizeBaseUrl(String raw) {
    var trimmed = raw.trim();
    if (trimmed.isEmpty) return ApiConstants.defaultBaseUrl;
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      trimmed = 'http://$trimmed';
    }
    return trimmed.replaceAll(RegExp(r'/+$'), '');
  }

  String resolveUrl(String path) {
    final cleaned = path.startsWith('/') ? path : '/$path';
    return '$baseUrl$cleaned';
  }

  Future<T> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    Duration? timeout,
  }) async {
    try {
      final res = await _dio.get<T>(
        path,
        queryParameters: queryParameters,
        options: timeout != null ? Options(receiveTimeout: timeout) : null,
      );
      return res.data as T;
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<T> post<T>(
    String path, {
    Object? data,
    Duration? timeout,
  }) async {
    try {
      final res = await _dio.post<T>(
        path,
        data: data,
        options: timeout != null ? Options(receiveTimeout: timeout) : null,
      );
      return res.data as T;
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<T> patch<T>(String path, {Object? data}) async {
    try {
      final res = await _dio.patch<T>(path, data: data);
      return res.data as T;
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<T> delete<T>(String path) async {
    try {
      final res = await _dio.delete<T>(path);
      return res.data as T;
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Future<void> downloadFile(
    String path,
    String savePath, {
    Map<String, dynamic>? queryParameters,
    void Function(int received, int total)? onReceiveProgress,
  }) async {
    try {
      await _dio.download(
        path,
        savePath,
        queryParameters: queryParameters,
        onReceiveProgress: onReceiveProgress,
        options: Options(receiveTimeout: const Duration(minutes: 10)),
      );
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  ApiException _mapError(DioException e) {
    final status = e.response?.statusCode;
    final body = e.response?.data;

    if (body is Map && body['detail'] != null) {
      final detail = body['detail'].toString().trim();
      if (detail.isNotEmpty) {
        return ApiException(detail, statusCode: status);
      }
    }

    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return ApiException(
          'Request timed out. Verify your MediaVault server is running at $baseUrl.',
          statusCode: status,
        );
      case DioExceptionType.connectionError:
        return ApiException(
          'Cannot reach MediaVault server at $baseUrl. Check Wi-Fi and Server URL in Settings.',
          statusCode: status,
        );
      default:
        return ApiException(
          status != null
              ? 'Server returned error ($status).'
              : (e.message ?? 'Network request failed.'),
          statusCode: status,
        );
    }
  }
}

import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_config.dart';
import 'api_exceptions.dart';
import 'auth_token_provider.dart';

typedef AuthTokenReader = String? Function();
typedef UnauthorizedCallback = void Function();

class ApiClient {
  static const Duration defaultConnectTimeout = Duration(seconds: 10);
  static const Duration defaultReceiveTimeout = Duration(seconds: 15);
  static const Duration defaultSendTimeout = Duration(seconds: 15);

  final Dio _dio;
  final UnauthorizedCallback? onUnauthorized;

  ApiClient({
    required ApiConfig config,
    Dio? dio,
    AuthTokenReader? tokenReader,
    this.onUnauthorized,
  }) : _dio = dio ?? Dio() {
    _dio.options = _dio.options.copyWith(
      baseUrl: config.baseUrl,
      connectTimeout: defaultConnectTimeout,
      receiveTimeout: defaultReceiveTimeout,
      sendTimeout: defaultSendTimeout,
      headers: <String, Object?>{
        ..._dio.options.headers,
        Headers.acceptHeader: Headers.jsonContentType,
      },
    );

    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final token = tokenReader?.call()?.trim();
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
        onError: (error, handler) {
          if (error.response?.statusCode == 401) {
            onUnauthorized?.call();
          }
          handler.next(error);
        },
      ),
    );
  }

  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) {
    return _request(
      () => _dio.get<dynamic>(
        path,
        queryParameters: queryParameters,
        options: options,
      ),
    );
  }

  Future<dynamic> post(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) {
    return _request(
      () => _dio.post<dynamic>(
        path,
        data: data,
        queryParameters: queryParameters,
        options: options,
      ),
    );
  }

  Future<dynamic> put(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) {
    return _request(
      () => _dio.put<dynamic>(
        path,
        data: data,
        queryParameters: queryParameters,
        options: options,
      ),
    );
  }

  Future<dynamic> patch(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) {
    return _request(
      () => _dio.patch<dynamic>(
        path,
        data: data,
        queryParameters: queryParameters,
        options: options,
      ),
    );
  }

  Future<dynamic> delete(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) {
    return _request(
      () => _dio.delete<dynamic>(
        path,
        data: data,
        queryParameters: queryParameters,
        options: options,
      ),
    );
  }

  Future<dynamic> _request(Future<Response<dynamic>> Function() call) async {
    try {
      final response = await call();
      return response.data;
    } on DioException catch (error) {
      throw mapDioException(error);
    }
  }

  static ApiException mapDioException(DioException error) {
    if (error.type == DioExceptionType.connectionError ||
        error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.sendTimeout) {
      return NetworkOfflineException(details: error.message);
    }

    final response = error.response;
    if (response == null) {
      return NetworkOfflineException(details: error.message);
    }

    final statusCode = response.statusCode ?? 500;
    final parsed = _parseErrorPayload(response.data);

    return switch (statusCode) {
      401 => UnauthorizedException(
          statusCode: statusCode,
          code: parsed.code ?? 'token_invalid',
          message: parsed.message ?? 'Autenticação necessária.',
          details: parsed.details,
        ),
      403 => ForbiddenException(
          statusCode: statusCode,
          code: parsed.code ?? 'insufficient_permissions',
          message: parsed.message ?? 'Acesso negado.',
          details: parsed.details,
        ),
      404 => NotFoundException(
          statusCode: statusCode,
          code: parsed.code ?? 'resource_not_found',
          message: parsed.message ?? 'Recurso não encontrado.',
          details: parsed.details,
        ),
      409 => ConflictException(
          statusCode: statusCode,
          code: parsed.code ?? 'conflict',
          message: parsed.message ?? 'Conflito ao processar a requisição.',
          details: parsed.details,
        ),
      400 || 422 => ValidationException(
          statusCode: statusCode,
          code: parsed.code ?? 'validation_error',
          message: parsed.message ?? 'Erro de validação nos dados enviados.',
          details: parsed.details,
        ),
      _ => ServerException(
          statusCode: statusCode,
          code: parsed.code ?? 'server_error',
          message: parsed.message ?? 'Erro ao comunicar com o servidor.',
          details: parsed.details,
        ),
    };
  }

  static ({String? code, String? message, Object? details}) _parseErrorPayload(
    Object? rawData,
  ) {
    Map<Object?, Object?>? root;
    if (rawData is Map<Object?, Object?>) {
      root = rawData;
    } else if (rawData is String && rawData.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(rawData);
        if (decoded is Map<Object?, Object?>) {
          root = decoded;
        }
      } catch (_) {
        return (code: null, message: null, details: null);
      }
    }

    if (root == null) {
      return (code: null, message: null, details: null);
    }

    final nested = root['error'];
    final source = nested is Map<Object?, Object?> ? nested : root;
    final code = source['code'] is String ? source['code']! as String : null;
    final message =
        source['message'] is String ? source['message']! as String : null;
    return (code: code, message: message, details: source['details']);
  }
}

final apiClientProvider = Provider<ApiClient>((ref) {
  final config = ref.watch(apiConfigProvider);
  return ApiClient(
    config: config,
    tokenReader: () => ref.read(authTokenProvider),
    onUnauthorized: () {
      ref.read(authTokenProvider.notifier).state = null;
      ref.read(authSessionExpiredCountProvider.notifier).state++;
    },
  );
});

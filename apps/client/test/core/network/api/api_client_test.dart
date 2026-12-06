import 'dart:convert';
import 'dart:typed_data';

import 'package:client/core/network/api/api_client.dart';
import 'package:client/core/network/api/api_config.dart';
import 'package:client/core/network/api/api_exceptions.dart';
import 'package:client/core/network/api/auth_token_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

typedef _AdapterHandler = Future<ResponseBody> Function(RequestOptions options);

class _FakeHttpClientAdapter implements HttpClientAdapter {
  _AdapterHandler handler;
  RequestOptions? lastOptions;

  _FakeHttpClientAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    lastOptions = options;
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(int statusCode, Object body) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: ['application/json; charset=utf-8'],
    },
  );
}

void main() {
  group('ApiClient', () {
    test('configures default timeouts and injects Authorization Bearer header when token is present', () async {
      final adapter = _FakeHttpClientAdapter(
        (_) async => _jsonResponse(200, {'status': 'ok'}),
      );
      final dio = Dio()..httpClientAdapter = adapter;
      final client = ApiClient(
        config: const ApiConfig(apiBaseUrl: 'http://localhost:80'),
        dio: dio,
        tokenReader: () => 'jwt-secret-token',
      );

      expect(dio.options.connectTimeout, const Duration(seconds: 10));
      expect(dio.options.receiveTimeout, const Duration(seconds: 15));
      expect(dio.options.sendTimeout, const Duration(seconds: 15));

      final data = await client.get('/api/v1/course');
      expect(data, {'status': 'ok'});
      expect(
        adapter.lastOptions?.headers['Authorization'],
        'Bearer jwt-secret-token',
      );
    });

    test('omits Authorization header when token is null or empty', () async {
      final adapter = _FakeHttpClientAdapter(
        (_) async => _jsonResponse(200, {'items': <Object>[]}),
      );
      final dio = Dio()..httpClientAdapter = adapter;
      final client = ApiClient(
        config: const ApiConfig(apiBaseUrl: 'http://localhost:80'),
        dio: dio,
        tokenReader: () => '',
      );

      await client.get('/api/v1/projects');
      expect(adapter.lastOptions?.headers.containsKey('Authorization'), isFalse);
    });

    test('maps Gateway ErrorResponse to typed ApiExceptions and notifies 401 expiry', () async {
      var expiredNotifications = 0;
      final cases = <(int, String, String, Type)>[
        (401, 'token_expired', 'Sessão expirada.', UnauthorizedException),
        (403, 'insufficient_permissions', 'Acesso negado.', ForbiddenException),
        (404, 'resource_not_found', 'Não encontrado.', NotFoundException),
        (409, 'conflict', 'Registro duplicado.', ConflictException),
        (422, 'validation_error', 'Dados inválidos.', ValidationException),
        (500, 'internal_server_error', 'Erro interno.', ServerException),
        (503, 'service_unavailable', 'Indisponível.', ServerException),
      ];

      for (final (status, code, message, expectedType) in cases) {
        final adapter = _FakeHttpClientAdapter(
          (_) async => _jsonResponse(status, {
            'error': {
              'code': code,
              'message': message,
              'details': status == 422 ? [{'field': 'email'}] : null,
            },
          }),
        );
        final dio = Dio()..httpClientAdapter = adapter;
        final client = ApiClient(
          config: const ApiConfig(apiBaseUrl: 'http://localhost:80'),
          dio: dio,
          onUnauthorized: () => expiredNotifications++,
        );

        await expectLater(
          () => client.get('/api/v1/test'),
          throwsA(
            predicate<Object>((error) {
              return error.runtimeType == expectedType &&
                  error is ApiException &&
                  error.statusCode == status &&
                  error.code == code &&
                  error.message == message;
            }),
          ),
        );
      }

      expect(expiredNotifications, 1);
    });

    test('maps non-JSON error body safely to ServerException without TypeError', () async {
      final adapter = _FakeHttpClientAdapter(
        (_) async => ResponseBody.fromString(
          '<html><body>502 Bad Gateway</body></html>',
          502,
          headers: {
            Headers.contentTypeHeader: ['text/html'],
          },
        ),
      );
      final dio = Dio()..httpClientAdapter = adapter;
      final client = ApiClient(
        config: const ApiConfig(apiBaseUrl: 'http://localhost:80'),
        dio: dio,
      );

      await expectLater(
        () => client.get('/api/v1/course'),
        throwsA(
          isA<ServerException>().having((e) => e.statusCode, 'statusCode', 502),
        ),
      );
    });

    test('maps connection and timeout errors to NetworkOfflineException', () async {
      for (final type in [
        DioExceptionType.connectionError,
        DioExceptionType.connectionTimeout,
        DioExceptionType.receiveTimeout,
        DioExceptionType.sendTimeout,
      ]) {
        final adapter = _FakeHttpClientAdapter(
          (options) async => throw DioException(
            requestOptions: options,
            type: type,
            message: 'network failure',
          ),
        );
        final dio = Dio()..httpClientAdapter = adapter;
        final client = ApiClient(
          config: const ApiConfig(apiBaseUrl: 'http://localhost:80'),
          dio: dio,
        );

        await expectLater(
          () => client.get('/api/v1/course'),
          throwsA(isA<NetworkOfflineException>()),
        );
      }
    });

    test('apiClientProvider wires authTokenProvider and increments session expired counter on 401', () async {
      final adapter = _FakeHttpClientAdapter(
        (_) async => _jsonResponse(401, {
          'error': {
            'code': 'token_invalid',
            'message': 'Token expirado.',
            'details': null,
          },
        }),
      );
      final dio = Dio()..httpClientAdapter = adapter;
      final container = ProviderContainer(
        overrides: [
          apiConfigProvider.overrideWithValue(
            const ApiConfig(apiBaseUrl: 'http://localhost:80'),
          ),
          apiClientProvider.overrideWith((ref) {
            return ApiClient(
              config: ref.watch(apiConfigProvider),
              dio: dio,
              tokenReader: () => ref.read(authTokenProvider),
              onUnauthorized: () {
                ref.read(authTokenProvider.notifier).state = null;
                ref.read(authSessionExpiredCountProvider.notifier).state++;
              },
            );
          }),
        ],
      );
      addTearDown(container.dispose);

      container.read(authTokenProvider.notifier).state = 'expired-jwt';

      await expectLater(
        () => container.read(apiClientProvider).get('/api/v1/admin/metrics/realtime'),
        throwsA(isA<UnauthorizedException>()),
      );

      expect(container.read(authTokenProvider), isNull);
      expect(container.read(authSessionExpiredCountProvider), 1);
    });
  });
}

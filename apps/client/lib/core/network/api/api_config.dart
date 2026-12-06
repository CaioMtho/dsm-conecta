import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ApiConfig {
  final String _rawApiBaseUrl;
  final String _rawWsBaseUrl;
  final bool? isWebOverride;
  final TargetPlatform? platformOverride;

  const ApiConfig({
    String apiBaseUrl = const String.fromEnvironment(
      'API_BASE_URL',
      defaultValue: '',
    ),
    String wsBaseUrl = const String.fromEnvironment(
      'WS_BASE_URL',
      defaultValue: '',
    ),
    this.isWebOverride,
    this.platformOverride,
  })  : _rawApiBaseUrl = apiBaseUrl,
        _rawWsBaseUrl = wsBaseUrl;

  String get baseUrl {
    final trimmed = _rawApiBaseUrl.trim();
    if (trimmed.isNotEmpty) {
      return _stripTrailingSlashes(trimmed);
    }
    final isWeb = isWebOverride ?? kIsWeb;
    final platform = platformOverride ?? defaultTargetPlatform;
    if (!isWeb && platform == TargetPlatform.android) {
      return 'http://10.0.2.2:80';
    }
    return 'http://localhost:80';
  }

  String get wsBaseUrl {
    final trimmed = _rawWsBaseUrl.trim();
    if (trimmed.isNotEmpty) {
      return _stripTrailingSlashes(trimmed);
    }
    final resolvedHttp = baseUrl;
    if (resolvedHttp.startsWith('https://')) {
      return 'wss://${resolvedHttp.substring('https://'.length)}';
    }
    if (resolvedHttp.startsWith('http://')) {
      return 'ws://${resolvedHttp.substring('http://'.length)}';
    }
    return resolvedHttp;
  }

  Uri apiUri(String path) => Uri.parse('$baseUrl${_normalizePath(path)}');

  Uri wsUri(String path) => Uri.parse('$wsBaseUrl${_normalizePath(path)}');

  static String _stripTrailingSlashes(String value) {
    var result = value;
    while (result.endsWith('/')) {
      result = result.substring(0, result.length - 1);
    }
    return result;
  }

  static String _normalizePath(String path) {
    if (path.isEmpty) return '';
    return path.startsWith('/') ? path : '/$path';
  }
}

final apiConfigProvider = Provider<ApiConfig>((ref) => const ApiConfig());

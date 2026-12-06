import 'package:client/core/network/api/api_config.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ApiConfig', () {
    test('resolves Android emulator default baseUrl and wsBaseUrl', () {
      const config = ApiConfig(
        apiBaseUrl: '',
        wsBaseUrl: '',
        isWebOverride: false,
        platformOverride: TargetPlatform.android,
      );

      expect(config.baseUrl, 'http://10.0.2.2:80');
      expect(config.wsBaseUrl, 'ws://10.0.2.2:80');
      expect(
        config.apiUri('/api/v1/course'),
        Uri.parse('http://10.0.2.2:80/api/v1/course'),
      );
      expect(
        config.wsUri('/api/v1/ws/metrics'),
        Uri.parse('ws://10.0.2.2:80/api/v1/ws/metrics'),
      );
    });

    test('resolves localhost default on Web and Desktop platforms', () {
      const webConfig = ApiConfig(
        apiBaseUrl: '',
        wsBaseUrl: '',
        isWebOverride: true,
        platformOverride: TargetPlatform.android,
      );
      const desktopConfig = ApiConfig(
        apiBaseUrl: '',
        wsBaseUrl: '',
        isWebOverride: false,
        platformOverride: TargetPlatform.linux,
      );

      expect(webConfig.baseUrl, 'http://localhost:80');
      expect(webConfig.wsBaseUrl, 'ws://localhost:80');
      expect(desktopConfig.baseUrl, 'http://localhost:80');
      expect(desktopConfig.wsBaseUrl, 'ws://localhost:80');
    });

    test('derives wss:// from https:// and strips trailing slashes', () {
      const config = ApiConfig(
        apiBaseUrl: 'https://dsm-conecta.duckdns.org/',
        wsBaseUrl: '',
      );

      expect(config.baseUrl, 'https://dsm-conecta.duckdns.org');
      expect(config.wsBaseUrl, 'wss://dsm-conecta.duckdns.org');
      expect(
        config.apiUri('api/v1/projects'),
        Uri.parse('https://dsm-conecta.duckdns.org/api/v1/projects'),
      );
      expect(
        config.wsUri('/api/v1/ws/public-metrics'),
        Uri.parse('wss://dsm-conecta.duckdns.org/api/v1/ws/public-metrics'),
      );
    });

    test('uses explicit wsBaseUrl override when provided', () {
      const config = ApiConfig(
        apiBaseUrl: 'https://api.example.com',
        wsBaseUrl: 'wss://ws.example.com/',
      );

      expect(config.baseUrl, 'https://api.example.com');
      expect(config.wsBaseUrl, 'wss://ws.example.com');
    });

    test('apiConfigProvider exposes an ApiConfig instance', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(container.read(apiConfigProvider), isA<ApiConfig>());
    });
  });
}

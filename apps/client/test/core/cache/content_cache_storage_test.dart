import 'dart:io';

import 'package:client/core/cache/cached_result.dart';
import 'package:client/core/cache/content_cache_storage.dart';
import 'package:client/core/network/api/api_exceptions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

void main() {
  group('ContentCacheStorage', () {
    late Directory tempDir;
    late Box<Map<dynamic, dynamic>> box;
    late ContentCacheStorage storage;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('dsm_content_cache_');
      Hive.init(tempDir.path);
      box = await Hive.openBox<Map<dynamic, dynamic>>(
        ContentCacheStorage.boxName,
      );
      storage = ContentCacheStorage(
        box: box,
        clock: () => DateTime.utc(2026, 12, 6, 15, 30),
      );
    });

    tearDown(() async {
      await box.close();
      await Hive.deleteFromDisk();
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('network-first saves response to Hive with data and iso-utc cached_at', () async {
      final result = await storage.fetchWithFallback<String>(
        key: 'course_info',
        fetcher: () async => <String, dynamic>{'title': 'DSM'},
        parser: (raw) => (raw as Map<dynamic, dynamic>)['title'] as String,
      );

      expect(result, isA<CachedResult<String>>());
      expect(result.data, 'DSM');
      expect(result.isFromCache, isFalse);
      expect(result.cachedAt, DateTime.utc(2026, 12, 6, 15, 30));

      final stored = box.get('course_info');
      expect(stored, isNotNull);
      expect(stored!['data'], {'title': 'DSM'});
      expect(stored['cached_at'], '2026-12-06T15:30:00.000Z');
    });

    test('falls back to cached entry on NetworkOfflineException', () async {
      await storage.put('projects', [
        {'title': 'DSM Conecta'},
      ]);

      final result = await storage.fetchWithFallback<List<String>>(
        key: 'projects',
        fetcher: () async => throw const NetworkOfflineException(),
        parser: (raw) => (raw as List<dynamic>)
            .map((e) => (e as Map<dynamic, dynamic>)['title'] as String)
            .toList(),
      );

      expect(result.data, ['DSM Conecta']);
      expect(result.isFromCache, isTrue);
      expect(result.cachedAt, DateTime.utc(2026, 12, 6, 15, 30));
    });

    test('propagates NetworkOfflineException when cache is empty', () async {
      await expectLater(
        () => storage.fetchWithFallback<String>(
          key: 'missing',
          fetcher: () async => throw const NetworkOfflineException(),
          parser: (raw) => raw.toString(),
        ),
        throwsA(isA<NetworkOfflineException>()),
      );
    });

    test('does not mask non-network HTTP errors with stale cache', () async {
      await storage.put('project_42', {'title': 'Antigo'});

      await expectLater(
        () => storage.fetchWithFallback<String>(
          key: 'project_42',
          fetcher: () async => const NotFoundException(
            message: 'Projeto removido.',
          ),
          parser: (raw) {
            if (raw is NotFoundException) throw raw;
            return (raw as Map<dynamic, dynamic>)['title'] as String;
          },
        ),
        throwsA(isA<NotFoundException>()),
      );

      await expectLater(
        () => storage.fetchWithFallback<String>(
          key: 'project_42',
          fetcher: () async => throw const NotFoundException(
            message: 'Projeto não existe.',
          ),
          parser: (raw) => (raw as Map<dynamic, dynamic>)['title'] as String,
        ),
        throwsA(isA<NotFoundException>()),
      );
    });

    test('safely discards corrupted cache entry and rethrows offline error', () async {
      await box.put('corrupted', <String, dynamic>{
        'data': 'bad',
        'cached_at': 'not-a-date',
      });

      await expectLater(
        () => storage.fetchWithFallback<String>(
          key: 'corrupted',
          fetcher: () async => throw const NetworkOfflineException(),
          parser: (raw) => raw as String,
        ),
        throwsA(isA<NetworkOfflineException>()),
      );
      expect(box.get('corrupted'), isNull);
    });

    test('rethrows NetworkOfflineException (not TypeError) when cached data fails parser', () async {
      await box.put('corrupted_data', <String, dynamic>{
        'data': 12345,
        'cached_at': '2026-12-06T15:30:00.000Z',
      });

      await expectLater(
        () => storage.fetchWithFallback<String>(
          key: 'corrupted_data',
          fetcher: () async => throw const NetworkOfflineException(),
          parser: (raw) => (raw as Map<dynamic, dynamic>)['title'] as String,
        ),
        throwsA(isA<NetworkOfflineException>()),
      );
      expect(box.get('corrupted_data'), isNull);
    });
  });
}

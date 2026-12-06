import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../network/api/api_exceptions.dart';
import 'cached_result.dart';

typedef CacheClock = DateTime Function();

class ContentCacheEntry {
  final dynamic data;
  final DateTime cachedAt;

  const ContentCacheEntry({required this.data, required this.cachedAt});
}

class ContentCacheStorage {
  static const String boxName = 'content_cache';

  Box<Map<dynamic, dynamic>>? box;
  final CacheClock _clock;
  final Map<String, Map<String, dynamic>> _fallback = {};

  ContentCacheStorage({
    this.box,
    CacheClock? clock,
  }) : _clock = clock ?? (() => DateTime.now().toUtc());

  Box<Map<dynamic, dynamic>>? get _effectiveBox {
    if (box != null && box!.isOpen) return box;
    try {
      if (Hive.isBoxOpen(boxName)) {
        box = Hive.box<Map<dynamic, dynamic>>(boxName);
        return box;
      }
    } catch (_) {}
    return null;
  }

  Future<void> init() async {
    if (_effectiveBox != null) return;
    try {
      box = await Hive.openBox<Map<dynamic, dynamic>>(boxName);
    } catch (_) {}
  }

  Future<DateTime> put(String key, dynamic data) async {
    final nowUtc = _clock().toUtc();
    final record = <String, dynamic>{
      'data': data,
      'cached_at': nowUtc.toIso8601String(),
    };
    final activeBox = _effectiveBox;
    if (activeBox != null) {
      await activeBox.put(key, record);
    } else {
      _fallback[key] = record;
    }
    return nowUtc;
  }

  Future<ContentCacheEntry?> get(String key) async {
    final activeBox = _effectiveBox;
    final raw = activeBox != null ? activeBox.get(key) : _fallback[key];
    if (raw == null) return null;

    final rawDate = raw['cached_at'];
    if (rawDate is! String) {
      await delete(key);
      return null;
    }

    final parsedDate = DateTime.tryParse(rawDate);
    if (parsedDate == null) {
      await delete(key);
      return null;
    }

    return ContentCacheEntry(
      data: raw['data'],
      cachedAt: parsedDate.toUtc(),
    );
  }

  Future<void> delete(String key) async {
    final activeBox = _effectiveBox;
    if (activeBox != null) {
      await activeBox.delete(key);
    }
    _fallback.remove(key);
  }

  Future<void> clear() async {
    final activeBox = _effectiveBox;
    if (activeBox != null) {
      await activeBox.clear();
    }
    _fallback.clear();
  }

  Future<CachedResult<T>> fetchWithFallback<T>({
    required String key,
    required Future<dynamic> Function() fetcher,
    required T Function(dynamic json) parser,
  }) async {
    try {
      final rawData = await fetcher();
      final parsed = parser(rawData);
      final cachedAt = await put(key, rawData);
      return CachedResult<T>(
        data: parsed,
        isFromCache: false,
        cachedAt: cachedAt,
      );
    } on NetworkOfflineException catch (offlineError, stackTrace) {
      final entry = await get(key);
      if (entry == null) {
        rethrow;
      }
      try {
        final parsed = parser(entry.data);
        return CachedResult<T>(
          data: parsed,
          isFromCache: true,
          cachedAt: entry.cachedAt,
        );
      } catch (_) {
        await delete(key);
        Error.throwWithStackTrace(offlineError, stackTrace);
      }
    }
  }
}

final contentCacheStorageProvider = Provider<ContentCacheStorage>(
  (ref) => ContentCacheStorage(),
);

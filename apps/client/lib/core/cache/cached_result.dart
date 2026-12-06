import 'package:flutter/foundation.dart';

@immutable
class CachedResult<T> {
  final T data;
  final bool isFromCache;
  final DateTime cachedAt;

  const CachedResult({
    required this.data,
    required this.isFromCache,
    required this.cachedAt,
  });
}

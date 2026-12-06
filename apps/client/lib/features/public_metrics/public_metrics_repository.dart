import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api/api_client.dart';
import 'public_metrics_models.dart';

class PublicMetricsRepository {
  final ApiClient _apiClient;

  const PublicMetricsRepository({required this._apiClient});

  Future<PublicMetricsResponse> fetchPublicMetrics({
    required MetricsGranularity granularity,
    DateTime? from,
    DateTime? to,
  }) async {
    final query = <String, dynamic>{
      'granularity': granularity.apiValue,
      if (from != null) 'from': from.toUtc().toIso8601String(),
      if (to != null) 'to': to.toUtc().toIso8601String(),
    };
    final payload = await _apiClient.get(
      '/api/v1/metrics/public',
      queryParameters: query,
    );
    return PublicMetricsResponse.fromJson(
      Map<String, dynamic>.from(payload as Map),
    );
  }

  Future<String> exportPublicMetricsRaw({
    required ExportFormat format,
    required MetricsGranularity granularity,
    DateTime? from,
    DateTime? to,
  }) async {
    final query = <String, dynamic>{
      'format': format.apiValue,
      'granularity': granularity.apiValue,
      if (from != null) 'from': from.toUtc().toIso8601String(),
      if (to != null) 'to': to.toUtc().toIso8601String(),
    };
    final payload = await _apiClient.get(
      '/api/v1/metrics/public/export',
      queryParameters: query,
      options: Options(
        responseType: ResponseType.plain,
        headers: <String, Object?>{
          Headers.acceptHeader: format == ExportFormat.csv
              ? 'text/csv'
              : Headers.jsonContentType,
        },
      ),
    );
    if (payload is String) return payload;
    return jsonEncode(payload);
  }
}

final publicMetricsRepositoryProvider = Provider<PublicMetricsRepository>((ref) {
  return PublicMetricsRepository(apiClient: ref.watch(apiClientProvider));
});

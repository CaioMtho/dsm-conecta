import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api/api_client.dart';
import 'metrics_models.dart';

class MetricsRepository {
  final ApiClient _apiClient;

  const MetricsRepository({required this._apiClient});

  Future<RealtimeSnapshot> fetchRealtimeSnapshot(MetricsWindow window) async {
    final payload = await _apiClient.get(
      '/api/v1/admin/metrics/realtime',
      queryParameters: <String, dynamic>{
        'window': window.apiValue,
      },
    );
    return RealtimeSnapshot.fromJson(Map<String, dynamic>.from(payload as Map));
  }

  Future<HistoricalMetricsResponse> fetchHistoricalMetrics({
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
      '/api/v1/admin/metrics/historical',
      queryParameters: query,
    );
    return HistoricalMetricsResponse.fromJson(
      Map<String, dynamic>.from(payload as Map),
    );
  }

  Future<String> exportMetricsRaw({
    required ExportFormat format,
    required MetricsGranularity granularity,
    DateTime? from,
    DateTime? to,
    bool publicOnly = false,
  }) async {
    final query = <String, dynamic>{
      'format': format.apiValue,
      'granularity': granularity.apiValue,
      'public_only': publicOnly,
      if (from != null) 'from': from.toUtc().toIso8601String(),
      if (to != null) 'to': to.toUtc().toIso8601String(),
    };
    final payload = await _apiClient.get(
      '/api/v1/admin/metrics/export',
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

final metricsRepositoryProvider = Provider<MetricsRepository>((ref) {
  return MetricsRepository(apiClient: ref.watch(apiClientProvider));
});

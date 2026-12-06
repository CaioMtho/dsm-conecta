import 'package:client/features/admin/dashboard/metrics_export_service.dart';
import 'package:client/features/admin/dashboard/metrics_models.dart';
import 'package:client/features/admin/dashboard/metrics_repository.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeMetricsRepository implements MetricsRepository {
  String exportPayload = '';
  ExportFormat? lastFormat;
  MetricsGranularity? lastGranularity;
  DateTime? lastFrom;
  DateTime? lastTo;
  bool? lastPublicOnly;

  @override
  Future<String> exportMetricsRaw({
    required ExportFormat format,
    required MetricsGranularity granularity,
    DateTime? from,
    DateTime? to,
    bool publicOnly = false,
  }) async {
    lastFormat = format;
    lastGranularity = granularity;
    lastFrom = from;
    lastTo = to;
    lastPublicOnly = publicOnly;
    return exportPayload;
  }

  @override
  Future<HistoricalMetricsResponse> fetchHistoricalMetrics({
    required MetricsGranularity granularity,
    DateTime? from,
    DateTime? to,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<RealtimeSnapshot> fetchRealtimeSnapshot(MetricsWindow window) {
    throw UnimplementedError();
  }
}

void main() {
  group('MetricsExportService', () {
    test('exports CSV with query filters and delegates to file saver', () async {
      final repo = _FakeMetricsRepository()
        ..exportPayload = 'bucket,category,event_count\n2026-12-06T18:00:00Z,interacao_tela,12\n';

      String? savedFilename;
      String? savedMimeType;
      String? savedContent;

      final service = MetricsExportService(
        repository: repo,
        fileSaver: ({
          required String filename,
          required String mimeType,
          required String content,
        }) async {
          savedFilename = filename;
          savedMimeType = mimeType;
          savedContent = content;
          return ExportDeliveryOutcome.savedOrShared;
        },
      );

      final from = DateTime.utc(2026, 12, 1);
      final to = DateTime.utc(2026, 12, 6);

      final result = await service.export(
        format: ExportFormat.csv,
        granularity: MetricsGranularity.day,
        from: from,
        to: to,
        publicOnly: false,
      );

      expect(repo.lastFormat, ExportFormat.csv);
      expect(repo.lastGranularity, MetricsGranularity.day);
      expect(repo.lastFrom, from);
      expect(repo.lastTo, to);
      expect(repo.lastPublicOnly, isFalse);
      expect(savedFilename, 'dsm-conecta-metrics-day.csv');
      expect(savedMimeType, 'text/csv; charset=utf-8');
      expect(savedContent, contains('interacao_tela,12'));
      expect(result.filename, 'dsm-conecta-metrics-day.csv');
      expect(result.outcome, ExportDeliveryOutcome.savedOrShared);
    });

    test('exports JSON with publicOnly=true and application/json mimeType', () async {
      final repo = _FakeMetricsRepository()
        ..exportPayload = '{"granularity":"hour","public_only":true,"items":[]}';

      String? savedFilename;
      String? savedMimeType;

      final service = MetricsExportService(
        repository: repo,
        fileSaver: ({
          required String filename,
          required String mimeType,
          required String content,
        }) async {
          savedFilename = filename;
          savedMimeType = mimeType;
          return ExportDeliveryOutcome.downloaded;
        },
      );

      final result = await service.export(
        format: ExportFormat.json,
        granularity: MetricsGranularity.hour,
        publicOnly: true,
      );

      expect(repo.lastFormat, ExportFormat.json);
      expect(repo.lastGranularity, MetricsGranularity.hour);
      expect(repo.lastPublicOnly, isTrue);
      expect(savedFilename, 'dsm-conecta-metrics-hour.json');
      expect(savedMimeType, 'application/json; charset=utf-8');
      expect(result.outcome, ExportDeliveryOutcome.downloaded);
    });
  });
}

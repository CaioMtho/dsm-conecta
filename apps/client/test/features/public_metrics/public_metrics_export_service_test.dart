import 'package:client/features/admin/dashboard/export_file_saver.dart';
import 'package:client/features/public_metrics/public_metrics_export_service.dart';
import 'package:client/features/public_metrics/public_metrics_models.dart';
import 'package:client/features/public_metrics/public_metrics_repository.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakePublicMetricsRepository implements PublicMetricsRepository {
  String exportPayload = '';
  ExportFormat? lastFormat;
  MetricsGranularity? lastGranularity;
  DateTime? lastFrom;
  DateTime? lastTo;

  @override
  Future<String> exportPublicMetricsRaw({
    required ExportFormat format,
    required MetricsGranularity granularity,
    DateTime? from,
    DateTime? to,
  }) async {
    lastFormat = format;
    lastGranularity = granularity;
    lastFrom = from;
    lastTo = to;
    return exportPayload;
  }

  @override
  Future<PublicMetricsResponse> fetchPublicMetrics({
    required MetricsGranularity granularity,
    DateTime? from,
    DateTime? to,
  }) {
    throw UnimplementedError();
  }
}

void main() {
  group('PublicMetricsExportService', () {
    test('exports CSV with open-data filename and delegates to file saver', () async {
      final repo = _FakePublicMetricsRepository()
        ..exportPayload =
            'bucket,category,event_count\n2026-12-06T18:00:00Z,interacao_tela,14\n';

      String? savedFilename;
      String? savedMimeType;
      String? savedContent;

      final service = PublicMetricsExportService(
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

      final result = await service.export(
        format: ExportFormat.csv,
        granularity: MetricsGranularity.day,
      );

      expect(repo.lastFormat, ExportFormat.csv);
      expect(repo.lastGranularity, MetricsGranularity.day);
      expect(savedFilename, 'dsm-conecta-dados-abertos-day.csv');
      expect(savedMimeType, 'text/csv; charset=utf-8');
      expect(savedContent, contains('interacao_tela,14'));
      expect(result.filename, 'dsm-conecta-dados-abertos-day.csv');
      expect(result.outcome, ExportDeliveryOutcome.savedOrShared);
    });

    test('exports JSON with hour granularity and application/json mimeType', () async {
      final repo = _FakePublicMetricsRepository()
        ..exportPayload = '{"granularity":"hour","public_only":true,"items":[]}';

      String? savedFilename;
      String? savedMimeType;

      final service = PublicMetricsExportService(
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
      );

      expect(repo.lastFormat, ExportFormat.json);
      expect(repo.lastGranularity, MetricsGranularity.hour);
      expect(savedFilename, 'dsm-conecta-dados-abertos-hour.json');
      expect(savedMimeType, 'application/json; charset=utf-8');
      expect(result.outcome, ExportDeliveryOutcome.downloaded);
    });
  });
}

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'export_file_saver.dart';
import 'metrics_models.dart';
import 'metrics_repository.dart';

export 'export_file_saver.dart' show ExportDeliveryOutcome, ExportFileSaverFn;

class MetricsExportResult {
  final String filename;
  final ExportFormat format;
  final ExportDeliveryOutcome outcome;

  const MetricsExportResult({
    required this.filename,
    required this.format,
    required this.outcome,
  });
}

class MetricsExportService {
  final MetricsRepository repository;
  final ExportFileSaverFn _fileSaver;

  MetricsExportService({
    required this.repository,
    ExportFileSaverFn? fileSaver,
  }) : _fileSaver = fileSaver ?? createPlatformExportFileSaver();

  Future<MetricsExportResult> export({
    required ExportFormat format,
    required MetricsGranularity granularity,
    DateTime? from,
    DateTime? to,
    bool publicOnly = false,
  }) async {
    final content = await repository.exportMetricsRaw(
      format: format,
      granularity: granularity,
      from: from,
      to: to,
      publicOnly: publicOnly,
    );
    final filename =
        'dsm-conecta-metrics-${granularity.apiValue}.${format.apiValue}';
    final outcome = await _fileSaver(
      filename: filename,
      mimeType: format.mimeType,
      content: content,
    );
    return MetricsExportResult(
      filename: filename,
      format: format,
      outcome: outcome,
    );
  }
}

final metricsExportServiceProvider = Provider<MetricsExportService>((ref) {
  return MetricsExportService(
    repository: ref.watch(metricsRepositoryProvider),
  );
});

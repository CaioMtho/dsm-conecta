import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../admin/dashboard/export_file_saver.dart';
import 'public_metrics_models.dart';
import 'public_metrics_repository.dart';

class PublicMetricsExportResult {
  final String filename;
  final ExportFormat format;
  final ExportDeliveryOutcome outcome;

  const PublicMetricsExportResult({
    required this.filename,
    required this.format,
    required this.outcome,
  });
}

class PublicMetricsExportService {
  final PublicMetricsRepository repository;
  final ExportFileSaverFn _fileSaver;

  PublicMetricsExportService({
    required this.repository,
    ExportFileSaverFn? fileSaver,
  }) : _fileSaver = fileSaver ?? createPlatformExportFileSaver();

  Future<PublicMetricsExportResult> export({
    required ExportFormat format,
    required MetricsGranularity granularity,
    DateTime? from,
    DateTime? to,
  }) async {
    final content = await repository.exportPublicMetricsRaw(
      format: format,
      granularity: granularity,
      from: from,
      to: to,
    );
    final filename =
        'dsm-conecta-dados-abertos-${granularity.apiValue}.${format.apiValue}';
    final outcome = await _fileSaver(
      filename: filename,
      mimeType: format.mimeType,
      content: content,
    );
    return PublicMetricsExportResult(
      filename: filename,
      format: format,
      outcome: outcome,
    );
  }
}

final publicMetricsExportServiceProvider =
    Provider<PublicMetricsExportService>((ref) {
  return PublicMetricsExportService(
    repository: ref.watch(publicMetricsRepositoryProvider),
  );
});

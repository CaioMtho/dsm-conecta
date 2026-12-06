import 'export_file_saver_stub.dart'
    if (dart.library.io) 'export_file_saver_io.dart'
    if (dart.library.js_interop) 'export_file_saver_web.dart';

enum ExportDeliveryOutcome { downloaded, savedOrShared }

typedef ExportFileSaverFn = Future<ExportDeliveryOutcome> Function({
  required String filename,
  required String mimeType,
  required String content,
});

ExportFileSaverFn createPlatformExportFileSaver() =>
    platformSaveExportedFile;

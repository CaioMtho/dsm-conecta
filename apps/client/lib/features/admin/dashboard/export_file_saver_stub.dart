import 'export_file_saver.dart';

Future<ExportDeliveryOutcome> platformSaveExportedFile({
  required String filename,
  required String mimeType,
  required String content,
}) async {
  return ExportDeliveryOutcome.savedOrShared;
}

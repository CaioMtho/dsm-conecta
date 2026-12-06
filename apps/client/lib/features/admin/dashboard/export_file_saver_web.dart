import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'export_file_saver.dart';

Future<ExportDeliveryOutcome> platformSaveExportedFile({
  required String filename,
  required String mimeType,
  required String content,
}) async {
  final blob = web.Blob(
    <JSAny>[content.toJS].toJS,
    web.BlobPropertyBag(type: mimeType),
  );
  final url = web.URL.createObjectURL(blob);
  try {
    final anchor = web.document.createElement('a') as web.HTMLAnchorElement
      ..href = url
      ..download = filename
      ..style.display = 'none';
    web.document.body?.append(anchor);
    anchor.click();
    anchor.remove();
  } finally {
    web.URL.revokeObjectURL(url);
  }
  return ExportDeliveryOutcome.downloaded;
}

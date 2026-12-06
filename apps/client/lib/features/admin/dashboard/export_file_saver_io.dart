import 'dart:convert';
import 'dart:io';

import 'package:share_plus/share_plus.dart';

import 'export_file_saver.dart';

Future<ExportDeliveryOutcome> platformSaveExportedFile({
  required String filename,
  required String mimeType,
  required String content,
}) async {
  final dir = await Directory.systemTemp.createTemp('dsm_conecta_export_');
  final file = File('${dir.path}/$filename');
  await file.writeAsBytes(utf8.encode(content), flush: true);

  try {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: mimeType, name: filename)],
        subject: 'Exportação DSM Conecta ($filename)',
      ),
    );
  } catch (_) {
    // Em ambientes desktop headless/sem diálogo nativo de compartilhamento,
    // o arquivo já foi gravado em disco com sucesso.
  }

  return ExportDeliveryOutcome.savedOrShared;
}

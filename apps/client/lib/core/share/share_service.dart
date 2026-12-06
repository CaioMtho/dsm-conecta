import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

typedef NativeShareFn = Future<void> Function({
  required String text,
  String? subject,
});

typedef ClipboardWriterFn = Future<void> Function(String text);

enum ShareOutcome { shared, copiedToClipboard }

class ShareService {
  final bool? isWebOverride;
  final NativeShareFn _nativeShare;
  final ClipboardWriterFn _clipboardWriter;

  ShareService({
    this.isWebOverride,
    NativeShareFn? nativeShare,
    ClipboardWriterFn? clipboardWriter,
  })  : _nativeShare = nativeShare ?? _defaultNativeShare,
        _clipboardWriter = clipboardWriter ?? _defaultClipboardWriter;

  static ShareParams buildShareParams({
    required String text,
    String? subject,
  }) {
    return ShareParams(
      text: text,
      subject: subject,
      mailToFallbackEnabled: false,
    );
  }

  static Future<void> _defaultNativeShare({
    required String text,
    String? subject,
  }) async {
    await SharePlus.instance.share(
      buildShareParams(text: text, subject: subject),
    );
  }

  static Future<void> _defaultClipboardWriter(String text) {
    return Clipboard.setData(ClipboardData(text: text));
  }

  Future<ShareOutcome> shareText({
    required String text,
    String? subject,
    BuildContext? context,
  }) async {
    final isWeb = isWebOverride ?? kIsWeb;
    try {
      await _nativeShare(text: text, subject: subject);
      return ShareOutcome.shared;
    } catch (_) {
      await _clipboardWriter(text);
      if (context != null && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isWeb
                  ? 'Conteúdo copiado para a área de transferência!'
                  : 'Link copiado para a área de transferência!',
            ),
          ),
        );
      }
      return ShareOutcome.copiedToClipboard;
    }
  }
}

final shareServiceProvider = Provider<ShareService>((ref) => ShareService());

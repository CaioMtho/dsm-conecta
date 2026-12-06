import 'dart:convert';

String? extractQrToken(String rawInput) {
  final trimmed = rawInput.trim();
  if (trimmed.isEmpty) {
    return null;
  }

  if (trimmed.startsWith('{')) {
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map<Object?, Object?>) {
        for (final key in const ['qr_token', 'token', 'code']) {
          final value = decoded[key];
          if (value is String && value.trim().isNotEmpty) {
            return value.trim();
          }
        }
        return null;
      }
    } catch (_) {
      // Fall through to treat as raw text if malformed JSON.
    }
  }

  final uri = Uri.tryParse(trimmed);
  if (uri != null && uri.hasScheme) {
    for (final key in const ['qr_token', 'token', 'code']) {
      final value = uri.queryParameters[key]?.trim();
      if (value != null && value.isNotEmpty) {
        return value;
      }
    }
    if (uri.scheme == 'http' || uri.scheme == 'https') {
      return null;
    }
  }

  return trimmed;
}

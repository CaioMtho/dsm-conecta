import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/design_system/design_system.dart';
import 'admin_content_models.dart';

typedef EventShareCallback = Future<void> Function(
  String text,
  String? subject,
);

Future<void> showEventQrModal(
  BuildContext context,
  AdminEvent event, {
  EventShareCallback? onShare,
}) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => EventQrModal(
      event: event,
      onShare: onShare,
    ),
  );
}

class EventQrModal extends StatelessWidget {
  final AdminEvent event;
  final EventShareCallback? onShare;

  const EventQrModal({
    super.key,
    required this.event,
    this.onShare,
  });

  Future<void> _copyToken(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: event.qrToken));
    if (!context.mounted) return;
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Token QR copiado para a área de transferência.'),
      ),
    );
  }

  Future<void> _shareToken(BuildContext context) async {
    final shareText = 'Check-in ${event.title}: ${event.qrToken}';
    try {
      if (onShare != null) {
        await onShare!(shareText, event.title);
      } else {
        await SharePlus.instance.share(
          ShareParams(
            text: shareText,
            subject: event.title,
            mailToFallbackEnabled: false,
          ),
        );
      }
    } catch (_) {
      if (!context.mounted) return;
      await _copyToken(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final hasToken = event.qrToken.trim().isNotEmpty;

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Projeção de QR Code',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colorScheme.primary,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                event.title,
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.md),
              if (hasToken)
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: colorScheme.surface,
                      borderRadius: AppRadius.borderMd,
                      border: Border.all(color: colorScheme.outlineVariant),
                    ),
                    child: QrImageView(
                      key: const Key('event_qr_image'),
                      data: event.qrToken,
                      version: QrVersions.auto,
                      size: 200,
                      backgroundColor: colorScheme.surface,
                      eyeStyle: QrEyeStyle(
                        eyeShape: QrEyeShape.square,
                        color: colorScheme.onSurface,
                      ),
                      dataModuleStyle: QrDataModuleStyle(
                        dataModuleShape: QrDataModuleShape.square,
                        color: colorScheme.onSurface,
                      ),
                    ),
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerLow,
                    borderRadius: AppRadius.borderMd,
                    border: Border.all(color: colorScheme.outlineVariant),
                  ),
                  child: Text(
                    'Este evento ainda não possui um token QR cadastrado.',
                    style: theme.textTheme.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                ),
              const SizedBox(height: AppSpacing.md),
              if (hasToken) ...[
                Text(
                  'Token do evento',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerLow,
                    borderRadius: AppRadius.borderSm,
                    border: Border.all(color: colorScheme.outlineVariant),
                  ),
                  child: SelectableText(
                    event.qrToken,
                    key: const Key('event_qr_token_text'),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurface,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
              ],
              Wrap(
                alignment: WrapAlignment.end,
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  if (hasToken) ...[
                    DsButton(
                      key: const Key('event_qr_copy_button'),
                      label: 'Copiar token',
                      icon: Icons.copy_outlined,
                      variant: DsButtonVariant.outlined,
                      size: DsButtonSize.small,
                      onPressed: () => _copyToken(context),
                    ),
                    DsButton(
                      key: const Key('event_qr_share_button'),
                      label: 'Compartilhar',
                      icon: Icons.share_outlined,
                      variant: DsButtonVariant.secondary,
                      size: DsButtonSize.small,
                      onPressed: () => _shareToken(context),
                    ),
                  ],
                  DsButton(
                    key: const Key('event_qr_close_button'),
                    label: 'Fechar',
                    variant: DsButtonVariant.primary,
                    size: DsButtonSize.small,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

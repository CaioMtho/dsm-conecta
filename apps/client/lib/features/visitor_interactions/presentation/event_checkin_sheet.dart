import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:uuid/uuid.dart';

import '../../../core/design_system/design_system.dart';
import '../../../core/telemetry/telemetry_dispatcher.dart';
import '../../../core/telemetry/telemetry_gatekeeper.dart';
import '../../public_content/presentation/widgets/public_content_states.dart';
import '../data/geolocation_service.dart';
import '../data/qr_token_parser.dart';
import '../data/visitor_interaction_models.dart';
import '../data/visitor_interactions_repository.dart';

typedef QrCameraScannerOpener = Future<String?> Function(BuildContext context);

Future<String?> _defaultCameraScannerOpener(BuildContext context) {
  return showDialog<String>(
    context: context,
    builder: (context) => const _CameraQrScannerDialog(),
  );
}

final qrCameraScannerOpenerProvider = Provider<QrCameraScannerOpener?>((ref) {
  final isMobileNative = !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);
  return isMobileNative ? _defaultCameraScannerOpener : null;
});

enum _CheckinMode { qrCode, geolocation }

class EventCheckinSheet extends ConsumerStatefulWidget {
  final String eventId;
  final String eventTitle;
  final bool hasEventCoordinates;

  const EventCheckinSheet({
    super.key,
    required this.eventId,
    required this.eventTitle,
    this.hasEventCoordinates = true,
  });

  @override
  ConsumerState<EventCheckinSheet> createState() => _EventCheckinSheetState();
}

class _EventCheckinSheetState extends ConsumerState<EventCheckinSheet> {
  static const Uuid _uuid = Uuid();

  late final String _ephemeralSessionId = _uuid.v4();
  final _qrController = TextEditingController();
  _CheckinMode _mode = _CheckinMode.qrCode;
  bool _isSubmitting = false;
  bool _isScanning = false;
  EventCheckinResult? _result;
  String? _errorMessage;
  bool _showQrFallbackAction = false;

  @override
  void dispose() {
    _qrController.dispose();
    super.dispose();
  }

  String _resolveSessionId() {
    final active =
        ref.read(telemetryGatekeeperProvider).currentSessionId?.trim();
    if (active != null && active.isNotEmpty) {
      return active;
    }
    return _ephemeralSessionId;
  }

  Future<void> _emitTelemetry(EventCheckinResult result) async {
    if (!mounted) return;
    TelemetryDispatcher? dispatcher;
    try {
      dispatcher = ref.read(telemetryDispatcherProvider);
    } catch (_) {}
    if (dispatcher == null) return;
    try {
      await dispatcher.dispatchEventCheckin(
        checkinId: result.checkinId,
        eventId: result.eventId,
        method: result.method,
        distanceMeters: result.distanceMeters,
      );
    } catch (_) {}
  }

  Future<void> _openCameraScanner() async {
    final opener = ref.read(qrCameraScannerOpenerProvider);
    if (opener == null || _isSubmitting || _isScanning) return;
    setState(() => _isScanning = true);
    String? rawScanned;
    try {
      rawScanned = await opener(context);
    } finally {
      if (mounted) {
        setState(() => _isScanning = false);
      }
    }
    if (!mounted || rawScanned == null) return;
    final token = extractQrToken(rawScanned);
    if (token == null) {
      setState(() {
        _result = null;
        _errorMessage = 'Não foi possível extrair um código válido do QR lido.';
      });
      return;
    }
    _qrController.text = token;
    await _submitQrToken(token);
  }

  Future<void> _submitManualQr() async {
    final token = extractQrToken(_qrController.text);
    if (token == null) {
      setState(() {
        _result = null;
        _errorMessage = 'Informe um código QR válido do evento antes de confirmar.';
      });
      return;
    }
    await _submitQrToken(token);
  }

  Future<void> _submitQrToken(String token) async {
    if (_isSubmitting) return;
    setState(() {
      _isSubmitting = true;
      _result = null;
      _errorMessage = null;
      _showQrFallbackAction = false;
    });

    try {
      final result = await ref
          .read(visitorInteractionsRepositoryProvider)
          .checkInWithQrCode(
            eventId: widget.eventId,
            sessionId: _resolveSessionId(),
            qrToken: token,
          );
      await _emitTelemetry(result);
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _result = result;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = mapCheckinErrorMessage(error);
      });
    }
  }

  Future<void> _submitGeolocation() async {
    if (_isSubmitting || !widget.hasEventCoordinates) return;
    setState(() {
      _isSubmitting = true;
      _result = null;
      _errorMessage = null;
      _showQrFallbackAction = false;
    });

    try {
      final coords = await ref
          .read(geolocationServiceProvider)
          .requestAndGetCurrentPosition();
      final result = await ref
          .read(visitorInteractionsRepositoryProvider)
          .checkInWithGeolocation(
            eventId: widget.eventId,
            sessionId: _resolveSessionId(),
            latitude: coords.latitude,
            longitude: coords.longitude,
          );
      await _emitTelemetry(result);
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _result = result;
      });
    } on GeoLocationException catch (error) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = error.message;
        _showQrFallbackAction = true;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = mapCheckinErrorMessage(error);
        _showQrFallbackAction = true;
      });
    }
  }

  void _switchToQrMode() {
    setState(() {
      _mode = _CheckinMode.qrCode;
      _errorMessage = null;
      _showQrFallbackAction = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final customColors = context.customColors;
    final cameraOpener = ref.watch(qrCameraScannerOpenerProvider);

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.how_to_reg_outlined, color: colorScheme.primary),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Check-in no Evento',
                      style: theme.textTheme.titleLarge,
                    ),
                    Text(
                      widget.eventTitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Fechar',
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              DsChip(
                label: 'QR Code',
                icon: Icons.qr_code_2,
                selected: _mode == _CheckinMode.qrCode,
                onSelected: _isSubmitting ? null : (_) => _switchToQrMode(),
              ),
              DsChip(
                label: 'Geolocalização',
                icon: Icons.my_location_outlined,
                selected: _mode == _CheckinMode.geolocation,
                onSelected: _isSubmitting
                    ? null
                    : (_) => setState(() {
                          _mode = _CheckinMode.geolocation;
                          _errorMessage = null;
                          _showQrFallbackAction = false;
                        }),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          if (_result != null) ...[
            Semantics(
              liveRegion: true,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: customColors.successContainer,
                  borderRadius: AppRadius.borderMd,
                  border: Border.all(color: customColors.success),
                ),
                child: Padding(
                  padding: AppSpacing.cardPadding,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.check_circle_outline,
                            color: customColors.onSuccessContainer,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              'Presença registrada com sucesso!',
                              style: theme.textTheme.titleSmall?.copyWith(
                                color: customColors.onSuccessContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'Horário: ${formatLocalDateTime(_result!.checkedInAt)}',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: customColors.onSuccessContainer,
                        ),
                      ),
                      if (_result!.distanceMeters != null) ...[
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          'Distância validada: ${_result!.distanceMeters!.round()} m',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: customColors.onSuccessContainer,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          if (_errorMessage != null) ...[
            Semantics(
              liveRegion: true,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colorScheme.errorContainer,
                  borderRadius: AppRadius.borderMd,
                  border: Border.all(color: colorScheme.error),
                ),
                child: Padding(
                  padding: AppSpacing.cardPadding,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.error_outline,
                            color: colorScheme.onErrorContainer,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colorScheme.onErrorContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (_showQrFallbackAction &&
                          _mode == _CheckinMode.geolocation) ...[
                        const SizedBox(height: AppSpacing.sm),
                        DsButton(
                          label: 'Usar QR Code',
                          icon: Icons.qr_code_2,
                          variant: DsButtonVariant.secondary,
                          size: DsButtonSize.small,
                          onPressed: _switchToQrMode,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          if (_mode == _CheckinMode.qrCode) ...[
            if (cameraOpener != null) ...[
              DsButton(
                label: 'Ler QR Code com Câmera',
                icon: Icons.qr_code_scanner,
                isExpanded: true,
                isLoading: _isSubmitting || _isScanning,
                onPressed: () => unawaited(_openCameraScanner()),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Ou informe manualmente o código exibido no local do evento:',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
            ] else ...[
              Text(
                'Informe o código QR oficial exibido no local do evento (aceita código direto, JSON ou link):',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            DsTextField(
              key: const Key('checkin_qr_input'),
              controller: _qrController,
              enabled: !_isSubmitting,
              label: 'Código QR do evento',
              hintText: 'Ex.: DSM-2026-FEIRA-01',
              prefixIcon: const Icon(Icons.qr_code_2),
            ),
            const SizedBox(height: AppSpacing.md),
            DsButton(
              label: 'Confirmar Check-in por QR',
              icon: Icons.check_circle_outline,
              variant: cameraOpener != null
                  ? DsButtonVariant.outlined
                  : DsButtonVariant.primary,
              isExpanded: true,
              isLoading: _isSubmitting,
              onPressed: () => unawaited(_submitManualQr()),
            ),
          ] else if (!widget.hasEventCoordinates) ...[
            Text(
              'Este evento não possui coordenadas geográficas cadastradas. Utilize o check-in por QR Code para registrar sua presença.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.md),
            DsButton(
              label: 'Usar QR Code',
              icon: Icons.qr_code_2,
              isExpanded: true,
              onPressed: _switchToQrMode,
            ),
          ] else ...[
            Text(
              'Solicitaremos permissão de localização apenas neste momento para validar se você está a até 150 metros do local do evento (RN04).',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.md),
            DsButton(
              label: 'Validar Localização e Registrar',
              icon: Icons.my_location_outlined,
              isExpanded: true,
              isLoading: _isSubmitting,
              onPressed: () => unawaited(_submitGeolocation()),
            ),
          ],
        ],
      ),
    );
  }
}

class _CameraQrScannerDialog extends StatefulWidget {
  const _CameraQrScannerDialog();

  @override
  State<_CameraQrScannerDialog> createState() => _CameraQrScannerDialogState();
}

class _CameraQrScannerDialogState extends State<_CameraQrScannerDialog> {
  bool _captured = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420, maxHeight: 480),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: AppSpacing.cardPadding,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Aponte a câmera para o QR Code',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Fechar scanner',
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ClipRRect(
                borderRadius: AppRadius.borderMd,
                child: MobileScanner(
                  errorBuilder: (context, error) {
                    return ColoredBox(
                      color: colorScheme.surfaceContainerHighest,
                      child: Padding(
                        padding: AppSpacing.pagePadding,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.videocam_off_outlined,
                              size: 40,
                              color: colorScheme.error,
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Text(
                              'Não foi possível abrir a câmera. Verifique a permissão ou informe o código manualmente.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium,
                            ),
                            const SizedBox(height: AppSpacing.md),
                            DsButton(
                              label: 'Informar código manualmente',
                              variant: DsButtonVariant.outlined,
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                  onDetect: (capture) {
                    if (_captured || !mounted) return;
                    for (final barcode in capture.barcodes) {
                      final raw = barcode.rawValue;
                      if (raw != null && raw.trim().isNotEmpty) {
                        _captured = true;
                        Navigator.of(context).pop(raw);
                        break;
                      }
                    }
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

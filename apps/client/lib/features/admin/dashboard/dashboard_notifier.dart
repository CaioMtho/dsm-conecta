import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api/api_config.dart';
import '../../../core/network/api/api_exceptions.dart';
import '../auth/auth_notifier.dart';
import 'metrics_export_service.dart';
import 'metrics_models.dart';
import 'metrics_repository.dart';
import 'metrics_ws_client.dart';

class DashboardState {
  static const Object _sentinel = Object();

  final MetricsWindow window;
  final WsConnectionStatus connectionStatus;
  final RealtimeSnapshot? snapshot;
  final List<AnomalyAlert> activeAlerts;
  final DateTime? lastHeartbeatAt;
  final bool isLoadingSnapshot;
  final String? snapshotError;

  final MetricsGranularity granularity;
  final DateTime? fromDate;
  final DateTime? toDate;
  final HistoricalMetricsResponse? historical;
  final bool isLoadingHistorical;
  final String? historicalError;

  final bool exportPublicOnly;
  final bool isExporting;
  final String? exportFeedback;
  final String? exportError;

  const DashboardState({
    this.window = MetricsWindow.m5,
    this.connectionStatus = WsConnectionStatus.disconnected,
    this.snapshot,
    this.activeAlerts = const <AnomalyAlert>[],
    this.lastHeartbeatAt,
    this.isLoadingSnapshot = false,
    this.snapshotError,
    this.granularity = MetricsGranularity.hour,
    this.fromDate,
    this.toDate,
    this.historical,
    this.isLoadingHistorical = false,
    this.historicalError,
    this.exportPublicOnly = false,
    this.isExporting = false,
    this.exportFeedback,
    this.exportError,
  });

  DashboardState copyWith({
    MetricsWindow? window,
    WsConnectionStatus? connectionStatus,
    Object? snapshot = _sentinel,
    List<AnomalyAlert>? activeAlerts,
    Object? lastHeartbeatAt = _sentinel,
    bool? isLoadingSnapshot,
    Object? snapshotError = _sentinel,
    MetricsGranularity? granularity,
    Object? fromDate = _sentinel,
    Object? toDate = _sentinel,
    Object? historical = _sentinel,
    bool? isLoadingHistorical,
    Object? historicalError = _sentinel,
    bool? exportPublicOnly,
    bool? isExporting,
    Object? exportFeedback = _sentinel,
    Object? exportError = _sentinel,
  }) {
    return DashboardState(
      window: window ?? this.window,
      connectionStatus: connectionStatus ?? this.connectionStatus,
      snapshot: identical(snapshot, _sentinel)
          ? this.snapshot
          : snapshot as RealtimeSnapshot?,
      activeAlerts: activeAlerts ?? this.activeAlerts,
      lastHeartbeatAt: identical(lastHeartbeatAt, _sentinel)
          ? this.lastHeartbeatAt
          : lastHeartbeatAt as DateTime?,
      isLoadingSnapshot: isLoadingSnapshot ?? this.isLoadingSnapshot,
      snapshotError: identical(snapshotError, _sentinel)
          ? this.snapshotError
          : snapshotError as String?,
      granularity: granularity ?? this.granularity,
      fromDate: identical(fromDate, _sentinel)
          ? this.fromDate
          : fromDate as DateTime?,
      toDate: identical(toDate, _sentinel) ? this.toDate : toDate as DateTime?,
      historical: identical(historical, _sentinel)
          ? this.historical
          : historical as HistoricalMetricsResponse?,
      isLoadingHistorical: isLoadingHistorical ?? this.isLoadingHistorical,
      historicalError: identical(historicalError, _sentinel)
          ? this.historicalError
          : historicalError as String?,
      exportPublicOnly: exportPublicOnly ?? this.exportPublicOnly,
      isExporting: isExporting ?? this.isExporting,
      exportFeedback: identical(exportFeedback, _sentinel)
          ? this.exportFeedback
          : exportFeedback as String?,
      exportError: identical(exportError, _sentinel)
          ? this.exportError
          : exportError as String?,
    );
  }
}

typedef MetricsWsClientFactory = MetricsWsClient Function({
  required WsAuthFailureCallback onAuthFailure,
});

final metricsWsClientFactoryProvider = Provider<MetricsWsClientFactory>((ref) {
  final config = ref.watch(apiConfigProvider);
  return ({required WsAuthFailureCallback onAuthFailure}) {
    return MetricsWsClient(
      config: config,
      onAuthFailure: onAuthFailure,
    );
  };
});

class DashboardNotifier extends StateNotifier<DashboardState> {
  final Ref _ref;
  final MetricsRepository repository;
  final MetricsExportService exportService;
  final MetricsWsClient _wsClient;
  final Set<String> _dismissedAlertIds = <String>{};

  StreamSubscription<MetricsWsFrame>? _framesSub;
  StreamSubscription<WsConnectionStatus>? _statusSub;
  VoidCallback? _removeLogoutHook;
  bool _started = false;
  int _historicalRequestSeq = 0;

  DashboardNotifier({
    required Ref ref,
    required this.repository,
    required this.exportService,
    required MetricsWsClientFactory wsClientFactory,
  })  : _ref = ref,
        _wsClient = wsClientFactory(
          onAuthFailure: (reason) {
            unawaited(
              ref.read(authNotifierProvider.notifier).logout(
                    sessionExpired: true,
                    reason: (reason != null && reason.trim().isNotEmpty)
                        ? reason
                        : 'Sua sessão expirou. Faça login novamente.',
                  ),
            );
          },
        ),
        super(const DashboardState()) {
    _framesSub = _wsClient.frames.listen(_handleFrame);
    _statusSub = _wsClient.statusStream.listen((status) {
      if (mounted) {
        state = state.copyWith(connectionStatus: status);
      }
    });
    _removeLogoutHook = _ref
        .read(authNotifierProvider.notifier)
        .registerBeforeLogoutHook(_wsClient.disconnect);
  }

  void start() {
    if (_started) return;
    _started = true;

    final token = _ref.read(authNotifierProvider).token;
    if (token != null && token.isNotEmpty) {
      _wsClient.connect(window: state.window, token: token);
    }
    unawaited(fetchRealtimeFallback(state.window));
    unawaited(loadHistorical());
  }

  Future<void> fetchRealtimeFallback(MetricsWindow window) async {
    state = state.copyWith(isLoadingSnapshot: true, snapshotError: null);
    try {
      final snapshot = await repository.fetchRealtimeSnapshot(window);
      if (!mounted || state.window != window) return;
      state = state.copyWith(
        snapshot: snapshot,
        activeAlerts: _mergeAlerts(state.activeAlerts, snapshot.recentAlerts),
        isLoadingSnapshot: false,
        snapshotError: null,
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      state = state.copyWith(
        isLoadingSnapshot: false,
        snapshotError: state.snapshot == null ? error.message : null,
      );
    } catch (_) {
      if (!mounted) return;
      state = state.copyWith(
        isLoadingSnapshot: false,
        snapshotError: state.snapshot == null
            ? 'Não foi possível carregar o snapshot inicial.'
            : null,
      );
    }
  }

  void setWindow(MetricsWindow nextWindow) {
    if (state.window == nextWindow) return;
    state = state.copyWith(window: nextWindow, snapshotError: null);
    final token = _ref.read(authNotifierProvider).token;
    if (token != null && token.isNotEmpty) {
      _wsClient.changeWindow(nextWindow);
    }
    unawaited(fetchRealtimeFallback(nextWindow));
  }

  void dismissAlert(String alertId) {
    _dismissedAlertIds.add(alertId);
    state = state.copyWith(
      activeAlerts: state.activeAlerts
          .where((alert) => alert.alertId != alertId)
          .toList(growable: false),
    );
  }

  Future<void> loadHistorical({
    MetricsGranularity? granularity,
    DateTime? from,
    DateTime? to,
    bool clearDateRange = false,
  }) async {
    final targetGranularity = granularity ?? state.granularity;
    final targetFrom = clearDateRange ? null : (from ?? state.fromDate);
    final targetTo = clearDateRange ? null : (to ?? state.toDate);
    final requestSeq = ++_historicalRequestSeq;

    state = state.copyWith(
      granularity: targetGranularity,
      fromDate: targetFrom,
      toDate: targetTo,
      isLoadingHistorical: true,
      historicalError: null,
    );

    try {
      final response = await repository.fetchHistoricalMetrics(
        granularity: targetGranularity,
        from: targetFrom,
        to: targetTo,
      );
      if (!mounted || requestSeq != _historicalRequestSeq) return;
      state = state.copyWith(
        historical: response,
        isLoadingHistorical: false,
        historicalError: null,
      );
    } on ApiException catch (error) {
      if (!mounted || requestSeq != _historicalRequestSeq) return;
      state = state.copyWith(
        isLoadingHistorical: false,
        historicalError: error.message,
      );
    } catch (_) {
      if (!mounted || requestSeq != _historicalRequestSeq) return;
      state = state.copyWith(
        isLoadingHistorical: false,
        historicalError: 'Não foi possível carregar as séries históricas.',
      );
    }
  }

  void setExportPublicOnly(bool value) {
    state = state.copyWith(exportPublicOnly: value);
  }

  Future<MetricsExportResult?> exportMetrics(ExportFormat format) async {
    state = state.copyWith(
      isExporting: true,
      exportFeedback: null,
      exportError: null,
    );
    try {
      final result = await exportService.export(
        format: format,
        granularity: state.granularity,
        from: state.fromDate,
        to: state.toDate,
        publicOnly: state.exportPublicOnly,
      );
      if (!mounted) return result;
      final verb = result.outcome == ExportDeliveryOutcome.downloaded
          ? 'Download iniciado'
          : 'Arquivo pronto';
      state = state.copyWith(
        isExporting: false,
        exportFeedback: '$verb: ${result.filename}',
      );
      return result;
    } on ApiException catch (error) {
      if (!mounted) return null;
      state = state.copyWith(
        isExporting: false,
        exportError: error.message,
      );
      return null;
    } catch (_) {
      if (!mounted) return null;
      state = state.copyWith(
        isExporting: false,
        exportError: 'Erro ao exportar métricas em ${format.label}.',
      );
      return null;
    }
  }

  void clearExportMessages() {
    if (state.exportFeedback != null || state.exportError != null) {
      state = state.copyWith(exportFeedback: null, exportError: null);
    }
  }

  void _handleFrame(MetricsWsFrame frame) {
    if (!mounted) return;
    switch (frame) {
      case SnapshotWsFrame(:final snapshot):
      case MetricsUpdateWsFrame(:final snapshot):
        state = state.copyWith(
          snapshot: snapshot,
          activeAlerts: _mergeAlerts(state.activeAlerts, snapshot.recentAlerts),
          isLoadingSnapshot: false,
          snapshotError: null,
        );
      case AnomalyAlertWsFrame(:final alert):
        if (_dismissedAlertIds.contains(alert.alertId)) return;
        final updated = <AnomalyAlert>[
          alert,
          ...state.activeAlerts.where((a) => a.alertId != alert.alertId),
        ];
        state = state.copyWith(activeAlerts: updated);
      case HeartbeatWsFrame(:final generatedAt):
        state = state.copyWith(lastHeartbeatAt: generatedAt);
    }
  }

  List<AnomalyAlert> _mergeAlerts(
    List<AnomalyAlert> existing,
    List<AnomalyAlert> incoming,
  ) {
    final byId = <String, AnomalyAlert>{};
    for (final alert in existing) {
      if (!_dismissedAlertIds.contains(alert.alertId)) {
        byId[alert.alertId] = alert;
      }
    }
    for (final alert in incoming) {
      if (!_dismissedAlertIds.contains(alert.alertId)) {
        byId[alert.alertId] = alert;
      }
    }
    final list = byId.values.toList(growable: false)
      ..sort((a, b) => b.detectedAt.compareTo(a.detectedAt));
    return list;
  }

  @override
  void dispose() {
    _removeLogoutHook?.call();
    unawaited(_framesSub?.cancel());
    unawaited(_statusSub?.cancel());
    _wsClient.dispose();
    super.dispose();
  }
}

final dashboardNotifierProvider =
    StateNotifierProvider.autoDispose<DashboardNotifier, DashboardState>((ref) {
  return DashboardNotifier(
    ref: ref,
    repository: ref.watch(metricsRepositoryProvider),
    exportService: ref.watch(metricsExportServiceProvider),
    wsClientFactory: ref.watch(metricsWsClientFactoryProvider),
  );
});

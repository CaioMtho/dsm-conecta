import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api/api_config.dart';
import '../../core/network/api/api_exceptions.dart';
import '../admin/dashboard/export_file_saver.dart';
import 'public_metrics_export_service.dart';
import 'public_metrics_models.dart';
import 'public_metrics_repository.dart';
import 'public_metrics_ws_client.dart';

class PublicMetricsState {
  static const Object _sentinel = Object();

  final WsConnectionStatus connectionStatus;
  final PublicRealtimeSnapshot? realtime;
  final DateTime? lastHeartbeatAt;

  final MetricsGranularity granularity;
  final DateTime? fromDate;
  final DateTime? toDate;
  final PublicMetricsResponse? publicMetrics;
  final bool isLoading;
  final String? errorMessage;

  final bool isExporting;
  final String? exportFeedback;
  final String? exportError;

  const PublicMetricsState({
    this.connectionStatus = WsConnectionStatus.disconnected,
    this.realtime,
    this.lastHeartbeatAt,
    this.granularity = MetricsGranularity.day,
    this.fromDate,
    this.toDate,
    this.publicMetrics,
    this.isLoading = false,
    this.errorMessage,
    this.isExporting = false,
    this.exportFeedback,
    this.exportError,
  });

  PublicMetricsState copyWith({
    WsConnectionStatus? connectionStatus,
    Object? realtime = _sentinel,
    Object? lastHeartbeatAt = _sentinel,
    MetricsGranularity? granularity,
    Object? fromDate = _sentinel,
    Object? toDate = _sentinel,
    Object? publicMetrics = _sentinel,
    bool? isLoading,
    Object? errorMessage = _sentinel,
    bool? isExporting,
    Object? exportFeedback = _sentinel,
    Object? exportError = _sentinel,
  }) {
    return PublicMetricsState(
      connectionStatus: connectionStatus ?? this.connectionStatus,
      realtime: identical(realtime, _sentinel)
          ? this.realtime
          : realtime as PublicRealtimeSnapshot?,
      lastHeartbeatAt: identical(lastHeartbeatAt, _sentinel)
          ? this.lastHeartbeatAt
          : lastHeartbeatAt as DateTime?,
      granularity: granularity ?? this.granularity,
      fromDate: identical(fromDate, _sentinel)
          ? this.fromDate
          : fromDate as DateTime?,
      toDate: identical(toDate, _sentinel) ? this.toDate : toDate as DateTime?,
      publicMetrics: identical(publicMetrics, _sentinel)
          ? this.publicMetrics
          : publicMetrics as PublicMetricsResponse?,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: identical(errorMessage, _sentinel)
          ? this.errorMessage
          : errorMessage as String?,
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

typedef PublicMetricsWsClientFactory = PublicMetricsWsClient Function();

final publicMetricsWsClientFactoryProvider =
    Provider<PublicMetricsWsClientFactory>((ref) {
  final config = ref.watch(apiConfigProvider);
  return () => PublicMetricsWsClient(config: config);
});

class PublicMetricsNotifier extends StateNotifier<PublicMetricsState> {
  final PublicMetricsRepository repository;
  final PublicMetricsExportService exportService;
  final PublicMetricsWsClient _wsClient;

  StreamSubscription<PublicMetricsWsFrame>? _framesSub;
  StreamSubscription<WsConnectionStatus>? _statusSub;
  bool _started = false;
  int _requestSeq = 0;

  PublicMetricsNotifier({
    required this.repository,
    required this.exportService,
    required PublicMetricsWsClientFactory wsClientFactory,
  })  : _wsClient = wsClientFactory(),
        super(const PublicMetricsState()) {
    _framesSub = _wsClient.frames.listen(_handleFrame);
    _statusSub = _wsClient.statusStream.listen((status) {
      if (mounted) {
        state = state.copyWith(connectionStatus: status);
      }
    });
  }

  void start() {
    if (_started) return;
    _started = true;
    _wsClient.connect(window: '5m');
    unawaited(loadMetrics());
  }

  Future<void> loadMetrics({
    MetricsGranularity? granularity,
    DateTime? from,
    DateTime? to,
    bool clearDateRange = false,
  }) async {
    final targetGranularity = granularity ?? state.granularity;
    final targetFrom = clearDateRange ? null : (from ?? state.fromDate);
    final targetTo = clearDateRange ? null : (to ?? state.toDate);
    final seq = ++_requestSeq;

    state = state.copyWith(
      granularity: targetGranularity,
      fromDate: targetFrom,
      toDate: targetTo,
      isLoading: true,
      errorMessage: null,
    );

    try {
      final response = await repository.fetchPublicMetrics(
        granularity: targetGranularity,
        from: targetFrom,
        to: targetTo,
      );
      if (!mounted || seq != _requestSeq) return;
      state = state.copyWith(
        publicMetrics: response,
        isLoading: false,
        errorMessage: null,
      );
    } on ApiException catch (error) {
      if (!mounted || seq != _requestSeq) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: error.message,
      );
    } catch (_) {
      if (!mounted || seq != _requestSeq) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Não foi possível carregar as métricas públicas.',
      );
    }
  }

  Future<PublicMetricsExportResult?> exportData(ExportFormat format) async {
    if (state.isExporting) return null;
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
        exportError: 'Erro ao exportar dados abertos em ${format.label}.',
      );
      return null;
    }
  }

  void clearExportMessages() {
    if (state.exportFeedback != null || state.exportError != null) {
      state = state.copyWith(exportFeedback: null, exportError: null);
    }
  }

  void _handleFrame(PublicMetricsWsFrame frame) {
    if (!mounted) return;
    switch (frame) {
      case SnapshotPublicWsFrame(:final snapshot):
      case MetricsUpdatePublicWsFrame(:final snapshot):
        state = state.copyWith(realtime: snapshot);
      case HeartbeatPublicWsFrame(:final generatedAt):
        state = state.copyWith(lastHeartbeatAt: generatedAt);
    }
  }

  @override
  void dispose() {
    unawaited(_framesSub?.cancel());
    unawaited(_statusSub?.cancel());
    _wsClient.dispose();
    super.dispose();
  }
}

final publicMetricsProvider =
    StateNotifierProvider.autoDispose<PublicMetricsNotifier, PublicMetricsState>(
  (ref) {
    return PublicMetricsNotifier(
      repository: ref.watch(publicMetricsRepositoryProvider),
      exportService: ref.watch(publicMetricsExportServiceProvider),
      wsClientFactory: ref.watch(publicMetricsWsClientFactoryProvider),
    );
  },
);

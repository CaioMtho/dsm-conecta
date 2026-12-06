import 'dart:convert';

enum MetricsWindow {
  m1('1m', '1 min'),
  m5('5m', '5 min'),
  m15('15m', '15 min'),
  m60('60m', '60 min');

  final String apiValue;
  final String label;

  const MetricsWindow(this.apiValue, this.label);
}

enum MetricsGranularity {
  hour('hour', 'Por hora'),
  day('day', 'Por dia');

  final String apiValue;
  final String label;

  const MetricsGranularity(this.apiValue, this.label);
}

enum ExportFormat {
  csv('csv', 'CSV', 'text/csv; charset=utf-8'),
  json('json', 'JSON', 'application/json; charset=utf-8');

  final String apiValue;
  final String label;
  final String mimeType;

  const ExportFormat(this.apiValue, this.label, this.mimeType);
}

enum WsConnectionStatus {
  connecting('Conectando...'),
  live('Ao vivo'),
  reconnecting('Reconectando...'),
  disconnected('Desconectado');

  final String label;

  const WsConnectionStatus(this.label);
}

class TopContentItem {
  final String screenName;
  final int accessCount;

  const TopContentItem({
    required this.screenName,
    required this.accessCount,
  });

  factory TopContentItem.fromJson(Map<String, dynamic> json) {
    return TopContentItem(
      screenName: json['screen_name'] as String? ?? '',
      accessCount: (json['access_count'] as num?)?.toInt() ?? 0,
    );
  }
}

class QuizProfileMetric {
  final int count;
  final double percentage;

  const QuizProfileMetric({
    required this.count,
    required this.percentage,
  });

  factory QuizProfileMetric.fromJson(Map<String, dynamic> json) {
    return QuizProfileMetric(
      count: (json['count'] as num?)?.toInt() ?? 0,
      percentage: (json['percentage'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class AnomalyStatus {
  final int bucketSizeSeconds;
  final int currentCount;
  final double movingAverage;
  final double stdDev;
  final double? zScore;
  final double threshold;
  final bool isAnomaly;

  const AnomalyStatus({
    required this.bucketSizeSeconds,
    required this.currentCount,
    required this.movingAverage,
    required this.stdDev,
    required this.zScore,
    required this.threshold,
    required this.isAnomaly,
  });

  factory AnomalyStatus.fromJson(Map<String, dynamic> json) {
    return AnomalyStatus(
      bucketSizeSeconds: (json['bucket_size_seconds'] as num?)?.toInt() ?? 10,
      currentCount: (json['current_count'] as num?)?.toInt() ?? 0,
      movingAverage: (json['moving_average'] as num?)?.toDouble() ?? 0.0,
      stdDev: (json['std_dev'] as num?)?.toDouble() ?? 0.0,
      zScore: (json['z_score'] as num?)?.toDouble(),
      threshold: (json['threshold'] as num?)?.toDouble() ?? 2.0,
      isAnomaly: json['is_anomaly'] as bool? ?? false,
    );
  }
}

class AnomalyAlert {
  final String alertId;
  final DateTime detectedAt;
  final String window;
  final int bucketSizeSeconds;
  final int currentCount;
  final double movingAverage;
  final double stdDev;
  final double? zScore;
  final double threshold;
  final String reason;

  const AnomalyAlert({
    required this.alertId,
    required this.detectedAt,
    required this.window,
    required this.bucketSizeSeconds,
    required this.currentCount,
    required this.movingAverage,
    required this.stdDev,
    required this.zScore,
    required this.threshold,
    required this.reason,
  });

  String get reasonLabel => switch (reason) {
        'zscore_exceeded' => 'Pico estatístico (Z-Score)',
        'spike_from_zero_baseline' => 'Pico súbito sobre base zero',
        'flat_baseline_spike' => 'Pico fora do padrão estável',
        _ => reason,
      };

  factory AnomalyAlert.fromJson(Map<String, dynamic> json) {
    return AnomalyAlert(
      alertId: json['alert_id']?.toString() ?? '',
      detectedAt:
          DateTime.tryParse(json['detected_at']?.toString() ?? '') ??
              DateTime.now().toUtc(),
      window: json['window'] as String? ?? '5m',
      bucketSizeSeconds: (json['bucket_size_seconds'] as num?)?.toInt() ?? 10,
      currentCount: (json['current_count'] as num?)?.toInt() ?? 0,
      movingAverage: (json['moving_average'] as num?)?.toDouble() ?? 0.0,
      stdDev: (json['std_dev'] as num?)?.toDouble() ?? 0.0,
      zScore: (json['z_score'] as num?)?.toDouble(),
      threshold: (json['threshold'] as num?)?.toDouble() ?? 2.0,
      reason: json['reason'] as String? ?? 'zscore_exceeded',
    );
  }
}

class RealtimeSnapshot {
  final String window;
  final DateTime generatedAt;
  final int activeVisitors;
  final int totalEvents;
  final int standVisitorCount;
  final Map<String, int> eventCheckins;
  final List<TopContentItem> topContents;
  final Map<String, QuizProfileMetric> quizDistribution;
  final AnomalyStatus anomalyStatus;
  final List<AnomalyAlert> recentAlerts;

  const RealtimeSnapshot({
    required this.window,
    required this.generatedAt,
    required this.activeVisitors,
    required this.totalEvents,
    required this.standVisitorCount,
    required this.eventCheckins,
    required this.topContents,
    required this.quizDistribution,
    required this.anomalyStatus,
    required this.recentAlerts,
  });

  int get totalEventCheckins =>
      eventCheckins.values.fold(0, (sum, value) => sum + value);

  factory RealtimeSnapshot.fromJson(Map<String, dynamic> json) {
    final rawCheckins = json['event_checkins'];
    final checkins = <String, int>{};
    if (rawCheckins is Map) {
      for (final entry in rawCheckins.entries) {
        checkins[entry.key.toString()] = (entry.value as num?)?.toInt() ?? 0;
      }
    }

    final rawTop = json['top_contents'];
    final topContents = <TopContentItem>[];
    if (rawTop is List) {
      for (final item in rawTop) {
        if (item is Map) {
          topContents.add(
            TopContentItem.fromJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    }

    final rawQuiz = json['quiz_distribution'];
    final quizDistribution = <String, QuizProfileMetric>{};
    if (rawQuiz is Map) {
      for (final entry in rawQuiz.entries) {
        if (entry.value is Map) {
          quizDistribution[entry.key.toString()] = QuizProfileMetric.fromJson(
            Map<String, dynamic>.from(entry.value as Map),
          );
        }
      }
    }

    final rawAlerts = json['recent_alerts'];
    final recentAlerts = <AnomalyAlert>[];
    if (rawAlerts is List) {
      for (final item in rawAlerts) {
        if (item is Map) {
          recentAlerts.add(
            AnomalyAlert.fromJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    }

    final rawAnomaly = json['anomaly_status'];
    final anomalyStatus = rawAnomaly is Map
        ? AnomalyStatus.fromJson(Map<String, dynamic>.from(rawAnomaly))
        : const AnomalyStatus(
            bucketSizeSeconds: 10,
            currentCount: 0,
            movingAverage: 0,
            stdDev: 0,
            zScore: null,
            threshold: 2.0,
            isAnomaly: false,
          );

    return RealtimeSnapshot(
      window: json['window'] as String? ?? '5m',
      generatedAt:
          DateTime.tryParse(json['generated_at']?.toString() ?? '') ??
              DateTime.now().toUtc(),
      activeVisitors: (json['active_visitors'] as num?)?.toInt() ?? 0,
      totalEvents: (json['total_events'] as num?)?.toInt() ?? 0,
      standVisitorCount: (json['stand_visitor_count'] as num?)?.toInt() ?? 0,
      eventCheckins: checkins,
      topContents: topContents,
      quizDistribution: quizDistribution,
      anomalyStatus: anomalyStatus,
      recentAlerts: recentAlerts,
    );
  }
}

class HistoricalMetricItem {
  final DateTime bucket;
  final String category;
  final String source;
  final String screenName;
  final String eventRefId;
  final String quizProfile;
  final int eventCount;
  final int visitorCountSum;
  final double? avgDurationSeconds;

  const HistoricalMetricItem({
    required this.bucket,
    required this.category,
    required this.source,
    required this.screenName,
    required this.eventRefId,
    required this.quizProfile,
    required this.eventCount,
    required this.visitorCountSum,
    this.avgDurationSeconds,
  });

  factory HistoricalMetricItem.fromJson(Map<String, dynamic> json) {
    return HistoricalMetricItem(
      bucket: DateTime.tryParse(json['bucket']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      category: json['category'] as String? ?? '',
      source: json['source'] as String? ?? '',
      screenName: json['screen_name'] as String? ?? '',
      eventRefId: json['event_ref_id'] as String? ?? '',
      quizProfile: json['quiz_profile'] as String? ?? '',
      eventCount: (json['event_count'] as num?)?.toInt() ?? 0,
      visitorCountSum: (json['visitor_count_sum'] as num?)?.toInt() ?? 0,
      avgDurationSeconds: (json['avg_duration_seconds'] as num?)?.toDouble(),
    );
  }
}

class HistoricalMetricsResponse {
  final MetricsGranularity granularity;
  final DateTime from;
  final DateTime to;
  final String? category;
  final String? source;
  final List<HistoricalMetricItem> items;

  const HistoricalMetricsResponse({
    required this.granularity,
    required this.from,
    required this.to,
    this.category,
    this.source,
    required this.items,
  });

  factory HistoricalMetricsResponse.fromJson(Map<String, dynamic> json) {
    final granularityStr = json['granularity'] as String? ?? 'hour';
    final granularity = granularityStr == 'day'
        ? MetricsGranularity.day
        : MetricsGranularity.hour;
    final rawItems = json['items'];
    final items = <HistoricalMetricItem>[];
    if (rawItems is List) {
      for (final item in rawItems) {
        if (item is Map) {
          items.add(
            HistoricalMetricItem.fromJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    }
    return HistoricalMetricsResponse(
      granularity: granularity,
      from: DateTime.tryParse(json['from']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      to: DateTime.tryParse(json['to']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      category: json['category'] as String?,
      source: json['source'] as String?,
      items: items,
    );
  }
}

sealed class MetricsWsFrame {
  final DateTime generatedAt;

  const MetricsWsFrame({required this.generatedAt});

  static MetricsWsFrame? tryParse(Object? raw) {
    Map<String, dynamic>? decoded;
    if (raw is String) {
      try {
        final parsed = jsonDecode(raw);
        if (parsed is Map) {
          decoded = Map<String, dynamic>.from(parsed);
        }
      } catch (_) {
        return null;
      }
    } else if (raw is Map) {
      decoded = Map<String, dynamic>.from(raw);
    }

    if (decoded == null) return null;

    final type = decoded['type'] as String?;
    final generatedAt =
        DateTime.tryParse(decoded['generated_at']?.toString() ?? '') ??
            DateTime.now().toUtc();

    switch (type) {
      case 'snapshot':
        final data = decoded['data'];
        if (data is! Map) return null;
        return SnapshotWsFrame(
          generatedAt: generatedAt,
          snapshot: RealtimeSnapshot.fromJson(Map<String, dynamic>.from(data)),
        );
      case 'metrics_update':
        final data = decoded['data'];
        if (data is! Map) return null;
        return MetricsUpdateWsFrame(
          generatedAt: generatedAt,
          snapshot: RealtimeSnapshot.fromJson(Map<String, dynamic>.from(data)),
        );
      case 'anomaly_alert':
        final alert = decoded['alert'];
        if (alert is! Map) return null;
        return AnomalyAlertWsFrame(
          generatedAt: generatedAt,
          alert: AnomalyAlert.fromJson(Map<String, dynamic>.from(alert)),
        );
      case 'heartbeat':
        return HeartbeatWsFrame(generatedAt: generatedAt);
      default:
        return null;
    }
  }
}

final class SnapshotWsFrame extends MetricsWsFrame {
  final RealtimeSnapshot snapshot;

  const SnapshotWsFrame({
    required super.generatedAt,
    required this.snapshot,
  });
}

final class MetricsUpdateWsFrame extends MetricsWsFrame {
  final RealtimeSnapshot snapshot;

  const MetricsUpdateWsFrame({
    required super.generatedAt,
    required this.snapshot,
  });
}

final class AnomalyAlertWsFrame extends MetricsWsFrame {
  final AnomalyAlert alert;

  const AnomalyAlertWsFrame({
    required super.generatedAt,
    required this.alert,
  });
}

final class HeartbeatWsFrame extends MetricsWsFrame {
  const HeartbeatWsFrame({required super.generatedAt});
}

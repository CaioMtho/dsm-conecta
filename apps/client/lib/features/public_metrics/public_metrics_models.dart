import 'dart:convert';

import '../admin/dashboard/metrics_models.dart';

export '../admin/dashboard/metrics_models.dart'
    show
        ExportFormat,
        HistoricalMetricItem,
        MetricsGranularity,
        QuizProfileMetric,
        TopContentItem,
        WsConnectionStatus;

const int kPublicMinGroupSize = 10;

class PrivacyPolicyMetadata {
  final int minGroupSize;
  final bool anonymized;

  const PrivacyPolicyMetadata({
    this.minGroupSize = kPublicMinGroupSize,
    this.anonymized = true,
  });

  factory PrivacyPolicyMetadata.fromJson(Map<String, dynamic> json) {
    return PrivacyPolicyMetadata(
      minGroupSize:
          (json['min_group_size'] as num?)?.toInt() ?? kPublicMinGroupSize,
      anonymized: json['anonymized'] as bool? ?? true,
    );
  }
}

class PublicMetricsResponse {
  final MetricsGranularity granularity;
  final DateTime from;
  final DateTime to;
  final PrivacyPolicyMetadata privacyPolicy;
  final List<HistoricalMetricItem> items;

  const PublicMetricsResponse({
    required this.granularity,
    required this.from,
    required this.to,
    required this.privacyPolicy,
    required this.items,
  });

  factory PublicMetricsResponse.fromJson(Map<String, dynamic> json) {
    final granularityStr = json['granularity'] as String? ?? 'day';
    final granularity = granularityStr == 'hour'
        ? MetricsGranularity.hour
        : MetricsGranularity.day;

    final rawPolicy = json['privacy_policy'];
    final privacyPolicy = rawPolicy is Map
        ? PrivacyPolicyMetadata.fromJson(Map<String, dynamic>.from(rawPolicy))
        : const PrivacyPolicyMetadata();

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

    return PublicMetricsResponse(
      granularity: granularity,
      from: DateTime.tryParse(json['from']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      to: DateTime.tryParse(json['to']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      privacyPolicy: privacyPolicy,
      items: items,
    );
  }
}

class PublicRealtimeSnapshot {
  final String window;
  final DateTime generatedAt;
  final int? activeVisitors;
  final bool suppressedBelowThreshold;
  final int? totalEvents;
  final int? standVisitorCount;
  final Map<String, int> eventCheckins;
  final List<TopContentItem> topContents;
  final Map<String, QuizProfileMetric> quizDistribution;

  const PublicRealtimeSnapshot({
    required this.window,
    required this.generatedAt,
    required this.activeVisitors,
    required this.suppressedBelowThreshold,
    required this.totalEvents,
    required this.standVisitorCount,
    required this.eventCheckins,
    required this.topContents,
    required this.quizDistribution,
  });

  bool get canShowNumericActiveVisitors =>
      !suppressedBelowThreshold &&
      activeVisitors != null &&
      activeVisitors! >= kPublicMinGroupSize;

  factory PublicRealtimeSnapshot.fromJson(Map<String, dynamic> json) {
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

    return PublicRealtimeSnapshot(
      window: json['window'] as String? ?? '5m',
      generatedAt: DateTime.tryParse(json['generated_at']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      activeVisitors: (json['active_visitors'] as num?)?.toInt(),
      suppressedBelowThreshold:
          json['suppressed_below_threshold'] as bool? ?? true,
      totalEvents: (json['total_events'] as num?)?.toInt(),
      standVisitorCount: (json['stand_visitor_count'] as num?)?.toInt(),
      eventCheckins: checkins,
      topContents: topContents,
      quizDistribution: quizDistribution,
    );
  }
}

sealed class PublicMetricsWsFrame {
  final DateTime generatedAt;

  const PublicMetricsWsFrame({required this.generatedAt});

  static PublicMetricsWsFrame? tryParse(Object? raw) {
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
        return SnapshotPublicWsFrame(
          generatedAt: generatedAt,
          snapshot:
              PublicRealtimeSnapshot.fromJson(Map<String, dynamic>.from(data)),
        );
      case 'metrics_update':
        final data = decoded['data'];
        if (data is! Map) return null;
        return MetricsUpdatePublicWsFrame(
          generatedAt: generatedAt,
          snapshot:
              PublicRealtimeSnapshot.fromJson(Map<String, dynamic>.from(data)),
        );
      case 'heartbeat':
        return HeartbeatPublicWsFrame(generatedAt: generatedAt);
      default:
        return null;
    }
  }
}

final class SnapshotPublicWsFrame extends PublicMetricsWsFrame {
  final PublicRealtimeSnapshot snapshot;

  const SnapshotPublicWsFrame({
    required super.generatedAt,
    required this.snapshot,
  });
}

final class MetricsUpdatePublicWsFrame extends PublicMetricsWsFrame {
  final PublicRealtimeSnapshot snapshot;

  const MetricsUpdatePublicWsFrame({
    required super.generatedAt,
    required this.snapshot,
  });
}

final class HeartbeatPublicWsFrame extends PublicMetricsWsFrame {
  const HeartbeatPublicWsFrame({required super.generatedAt});
}

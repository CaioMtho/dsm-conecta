import 'dart:async';
import 'dart:convert';

import 'package:client/core/network/api/api_config.dart';
import 'package:client/features/public_metrics/public_metrics_models.dart';
import 'package:client/features/public_metrics/public_metrics_ws_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class _FakeWebSocketSink implements WebSocketSink {
  final _FakeWebSocketChannel _channel;
  bool closed = false;

  _FakeWebSocketSink(this._channel);

  @override
  void add(dynamic data) {}

  @override
  void addError(Object error, [StackTrace? stackTrace]) {}

  @override
  Future<dynamic> addStream(Stream<dynamic> stream) async {}

  @override
  Future<dynamic> close([int? closeCode, String? closeReason]) async {
    closed = true;
    await _channel.closeFromServer(code: closeCode, reason: closeReason);
  }

  @override
  Future<dynamic> get done => _channel._doneCompleter.future;
}

class _FakeWebSocketChannel extends Fake implements WebSocketChannel {
  final StreamController<dynamic> _incoming =
      StreamController<dynamic>.broadcast();
  final Completer<void> _doneCompleter = Completer<void>();
  // ignore: close_sinks
  late final _FakeWebSocketSink _sink = _FakeWebSocketSink(this);
  int? _closeCode;
  String? _closeReason;

  @override
  int? get closeCode => _closeCode;

  @override
  String? get closeReason => _closeReason;

  @override
  String? get protocol => null;

  @override
  Future<void> get ready => Future<void>.value();

  @override
  Stream<dynamic> get stream => _incoming.stream;

  @override
  WebSocketSink get sink => _sink;

  void emitJson(Map<String, Object?> payload) {
    _incoming.add(jsonEncode(payload));
  }

  Future<void> closeFromServer({int? code, String? reason}) async {
    _closeCode = code;
    _closeReason = reason;
    if (!_incoming.isClosed) {
      await _incoming.close();
    }
    if (!_doneCompleter.isCompleted) {
      _doneCompleter.complete();
    }
  }
}

Map<String, Object?> _samplePublicSnapshotJson({
  bool suppressed = false,
  int? activeVisitors = 18,
}) =>
    {
      'window': '5m',
      'generated_at': '2026-12-06T18:00:00Z',
      'active_visitors': activeVisitors,
      'suppressed_below_threshold': suppressed,
      'total_events': 142,
      'stand_visitor_count': 35,
      'event_checkins': {'feira-tecnologica': 12},
      'top_contents': [
        {'screen_name': '/projetos', 'access_count': 48},
      ],
      'quiz_distribution': {
        'backend_dados': {'count': 12, 'percentage': 54.55},
        'fullstack': {'count': 10, 'percentage': 45.45},
      },
    };

void main() {
  group('PublicMetricsWsClient', () {
    test('builds public ws URI without token', () {
      final devUri = PublicMetricsWsClient.buildPublicMetricsUri(
        config: const ApiConfig(apiBaseUrl: 'http://localhost:80'),
      );
      expect(devUri.scheme, 'ws');
      expect(devUri.path, '/api/v1/ws/public-metrics');
      expect(devUri.queryParameters['window'], '5m');
      expect(devUri.queryParameters.containsKey('token'), isFalse);

      final prodUri = PublicMetricsWsClient.buildPublicMetricsUri(
        config: const ApiConfig(apiBaseUrl: 'https://dsm-conecta.duckdns.org'),
        window: '5m',
      );
      expect(prodUri.scheme, 'wss');
      expect(prodUri.host, 'dsm-conecta.duckdns.org');
      expect(prodUri.path, '/api/v1/ws/public-metrics');
      expect(prodUri.queryParameters['window'], '5m');
    });

    test('parses snapshot, metrics_update and heartbeat frames', () async {
      final channels = <_FakeWebSocketChannel>[];
      final client = PublicMetricsWsClient(
        config: const ApiConfig(apiBaseUrl: 'http://localhost:80'),
        channelFactory: (uri) {
          final ch = _FakeWebSocketChannel();
          channels.add(ch);
          return ch;
        },
      );
      addTearDown(client.dispose);

      final frames = <PublicMetricsWsFrame>[];
      final statuses = <WsConnectionStatus>[];
      final frameSub = client.frames.listen(frames.add);
      final statusSub = client.statusStream.listen(statuses.add);
      addTearDown(frameSub.cancel);
      addTearDown(statusSub.cancel);

      client.connect();
      await Future<void>.delayed(Duration.zero);

      channels.single.emitJson({
        'type': 'snapshot',
        'generated_at': '2026-12-06T18:00:00Z',
        'data': _samplePublicSnapshotJson(),
      });
      channels.single.emitJson({
        'type': 'metrics_update',
        'generated_at': '2026-12-06T18:01:00Z',
        'data': _samplePublicSnapshotJson(
          suppressed: true,
          activeVisitors: null,
        ),
      });
      channels.single.emitJson({
        'type': 'heartbeat',
        'generated_at': '2026-12-06T18:02:00Z',
      });

      await Future<void>.delayed(Duration.zero);

      expect(statuses, contains(WsConnectionStatus.live));
      expect(frames, hasLength(3));
      expect(frames[0], isA<SnapshotPublicWsFrame>());
      expect(
        (frames[0] as SnapshotPublicWsFrame).snapshot.activeVisitors,
        18,
      );
      expect(frames[1], isA<MetricsUpdatePublicWsFrame>());
      expect(
        (frames[1] as MetricsUpdatePublicWsFrame)
            .snapshot
            .suppressedBelowThreshold,
        isTrue,
      );
      expect(
        (frames[1] as MetricsUpdatePublicWsFrame).snapshot.activeVisitors,
        isNull,
      );
      expect(frames[2], isA<HeartbeatPublicWsFrame>());
    });

    test('reconnects with backoff when connection fails or closes', () async {
      var attemptCount = 0;
      Timer? pendingTimer;
      final channels = <_FakeWebSocketChannel>[];

      final client = PublicMetricsWsClient(
        config: const ApiConfig(apiBaseUrl: 'http://localhost:80'),
        channelFactory: (_) {
          attemptCount++;
          if (attemptCount == 1) {
            throw StateError('WS unavailable');
          }
          final ch = _FakeWebSocketChannel();
          channels.add(ch);
          return ch;
        },
        timerFactory: (duration, callback) {
          pendingTimer?.cancel();
          pendingTimer = Timer(const Duration(milliseconds: 1), callback);
          return pendingTimer!;
        },
      );
      addTearDown(client.dispose);

      client.connect();
      expect(client.status, WsConnectionStatus.reconnecting);

      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(attemptCount, 2);
      expect(channels, hasLength(1));
      expect(client.status, WsConnectionStatus.live);
    });
  });
}

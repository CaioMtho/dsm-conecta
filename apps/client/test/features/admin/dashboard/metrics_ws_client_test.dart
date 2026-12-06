import 'dart:async';
import 'dart:convert';

import 'package:client/core/network/api/api_config.dart';
import 'package:client/features/admin/dashboard/metrics_models.dart';
import 'package:client/features/admin/dashboard/metrics_ws_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class _FakeWebSocketSink implements WebSocketSink {
  final _FakeWebSocketChannel _channel;
  bool closed = false;
  int? sentCloseCode;
  String? sentCloseReason;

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
    sentCloseCode = closeCode;
    sentCloseReason = closeReason;
    await _channel.closeFromServer(code: closeCode, reason: closeReason);
  }

  @override
  Future<dynamic> get done => _channel._doneCompleter.future;
}

class _FakeWebSocketChannel extends Fake implements WebSocketChannel {
  final StreamController<dynamic> _incoming = StreamController<dynamic>.broadcast();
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

Map<String, Object?> _sampleSnapshotJson({String window = '5m'}) => {
      'window': window,
      'generated_at': '2026-12-06T18:00:00Z',
      'active_visitors': 18,
      'total_events': 142,
      'stand_visitor_count': 35,
      'event_checkins': {'ev-1': 12},
      'top_contents': [
        {'screen_name': '/projetos', 'access_count': 48},
      ],
      'quiz_distribution': {
        'backend_dados': {'count': 7, 'percentage': 35.0},
        'fullstack': {'count': 13, 'percentage': 65.0},
      },
      'anomaly_status': {
        'bucket_size_seconds': 10,
        'current_count': 6,
        'moving_average': 4.2,
        'std_dev': 1.1,
        'z_score': 1.64,
        'threshold': 2.0,
        'is_anomaly': false,
      },
      'recent_alerts': <Object?>[],
    };

void main() {
  group('MetricsWsClient', () {
    test('builds ws:// in dev and wss:// in prod with window and token', () {
      final devUri = MetricsWsClient.buildMetricsUri(
        config: const ApiConfig(apiBaseUrl: 'http://localhost:80'),
        window: MetricsWindow.m15,
        token: 'jwt-123',
      );
      expect(devUri.scheme, 'ws');
      expect(devUri.path, '/api/v1/ws/metrics');
      expect(devUri.queryParameters['window'], '15m');
      expect(devUri.queryParameters['token'], 'jwt-123');

      final prodUri = MetricsWsClient.buildMetricsUri(
        config: const ApiConfig(apiBaseUrl: 'https://dsm.duckdns.org'),
        window: MetricsWindow.m60,
        token: 'jwt-prod',
      );
      expect(prodUri.scheme, 'wss');
      expect(prodUri.host, 'dsm.duckdns.org');
      expect(prodUri.queryParameters['window'], '60m');
      expect(prodUri.queryParameters['token'], 'jwt-prod');
    });

    test('parses snapshot, metrics_update, anomaly_alert and heartbeat frames', () async {
      final channels = <_FakeWebSocketChannel>[];
      final uris = <Uri>[];
      final client = MetricsWsClient(
        config: const ApiConfig(apiBaseUrl: 'http://localhost:80'),
        channelFactory: (uri) {
          uris.add(uri);
          final ch = _FakeWebSocketChannel();
          channels.add(ch);
          return ch;
        },
      );
      addTearDown(client.dispose);

      final frames = <MetricsWsFrame>[];
      final statuses = <WsConnectionStatus>[];
      final frameSub = client.frames.listen(frames.add);
      final statusSub = client.statusStream.listen(statuses.add);
      addTearDown(frameSub.cancel);
      addTearDown(statusSub.cancel);

      client.connect(window: MetricsWindow.m5, token: 'jwt-abc');
      await Future<void>.delayed(Duration.zero);

      expect(uris.length, 1);
      final ch = channels.single;

      ch.emitJson({
        'type': 'snapshot',
        'window': '5m',
        'generated_at': '2026-12-06T18:00:00Z',
        'data': _sampleSnapshotJson(),
      });
      ch.emitJson({
        'type': 'metrics_update',
        'window': '5m',
        'generated_at': '2026-12-06T18:00:02Z',
        'data': _sampleSnapshotJson(),
      });
      ch.emitJson({
        'type': 'anomaly_alert',
        'generated_at': '2026-12-06T18:00:03Z',
        'alert': {
          'alert_id': 'alert-1',
          'detected_at': '2026-12-06T18:00:03Z',
          'window': '5m',
          'bucket_size_seconds': 10,
          'current_count': 42,
          'moving_average': 5.0,
          'std_dev': 2.0,
          'z_score': 18.5,
          'threshold': 2.0,
          'reason': 'zscore_exceeded',
        },
      });
      ch.emitJson({
        'type': 'heartbeat',
        'generated_at': '2026-12-06T18:00:30Z',
      });

      await Future<void>.delayed(Duration.zero);

      expect(frames.length, 4);
      expect(frames[0], isA<SnapshotWsFrame>());
      expect((frames[0] as SnapshotWsFrame).snapshot.activeVisitors, 18);
      expect(frames[1], isA<MetricsUpdateWsFrame>());
      expect(frames[2], isA<AnomalyAlertWsFrame>());
      expect((frames[2] as AnomalyAlertWsFrame).alert.zScore, 18.5);
      expect(frames[3], isA<HeartbeatWsFrame>());
      expect(statuses, contains(WsConnectionStatus.live));
    });

    test('computes exponential backoff 1s, 2s, 4s, 8s, 16s capped at 30s', () {
      expect(MetricsWsClient.backoffForAttempt(0), const Duration(seconds: 1));
      expect(MetricsWsClient.backoffForAttempt(1), const Duration(seconds: 2));
      expect(MetricsWsClient.backoffForAttempt(2), const Duration(seconds: 4));
      expect(MetricsWsClient.backoffForAttempt(3), const Duration(seconds: 8));
      expect(MetricsWsClient.backoffForAttempt(4), const Duration(seconds: 16));
      expect(MetricsWsClient.backoffForAttempt(5), const Duration(seconds: 30));
      expect(MetricsWsClient.backoffForAttempt(9), const Duration(seconds: 30));
    });

    test('reconnects automatically with backoff on unexpected disconnect', () async {
      final channels = <_FakeWebSocketChannel>[];
      final scheduledDelays = <Duration>[];
      final pendingCallbacks = <void Function()>[];

      final client = MetricsWsClient(
        config: const ApiConfig(apiBaseUrl: 'http://localhost:80'),
        channelFactory: (_) {
          final ch = _FakeWebSocketChannel();
          channels.add(ch);
          return ch;
        },
        timerFactory: (duration, callback) {
          scheduledDelays.add(duration);
          pendingCallbacks.add(callback);
          return Timer(const Duration(days: 1), () {});
        },
      );
      addTearDown(client.dispose);

      client.connect(window: MetricsWindow.m5, token: 'jwt-1');
      await Future<void>.delayed(Duration.zero);
      expect(channels.length, 1);

      await channels[0].closeFromServer(code: 1006, reason: 'network drop');
      await Future<void>.delayed(Duration.zero);

      expect(client.status, WsConnectionStatus.reconnecting);
      expect(scheduledDelays, [const Duration(seconds: 1)]);

      pendingCallbacks.removeLast()();
      await Future<void>.delayed(Duration.zero);
      expect(channels.length, 2);

      await channels[1].closeFromServer(code: 1006, reason: 'network drop 2');
      await Future<void>.delayed(Duration.zero);

      expect(scheduledDelays, [
        const Duration(seconds: 1),
        const Duration(seconds: 2),
      ]);
    });

    test('stops reconnecting and triggers onAuthFailure on close code 1008', () async {
      final channels = <_FakeWebSocketChannel>[];
      final scheduledDelays = <Duration>[];
      String? authFailureReason;

      final client = MetricsWsClient(
        config: const ApiConfig(apiBaseUrl: 'http://localhost:80'),
        channelFactory: (_) {
          final ch = _FakeWebSocketChannel();
          channels.add(ch);
          return ch;
        },
        timerFactory: (duration, callback) {
          scheduledDelays.add(duration);
          return Timer(const Duration(days: 1), () {});
        },
        onAuthFailure: (reason) => authFailureReason = reason,
      );
      addTearDown(client.dispose);

      client.connect(window: MetricsWindow.m5, token: 'expired-jwt');
      await Future<void>.delayed(Duration.zero);

      await channels.single.closeFromServer(
        code: 1008,
        reason: 'Token inválido ou expirado.',
      );
      await Future<void>.delayed(Duration.zero);

      expect(authFailureReason, 'Token inválido ou expirado.');
      expect(scheduledDelays, isEmpty);
      expect(client.status, WsConnectionStatus.disconnected);
    });

    test('changeWindow closes current channel and reconnects immediately', () async {
      final uris = <Uri>[];
      final client = MetricsWsClient(
        config: const ApiConfig(apiBaseUrl: 'http://localhost:80'),
        channelFactory: (uri) {
          uris.add(uri);
          return _FakeWebSocketChannel();
        },
      );
      addTearDown(client.dispose);

      client.connect(window: MetricsWindow.m5, token: 'jwt-1');
      await Future<void>.delayed(Duration.zero);
      client.changeWindow(MetricsWindow.m15);
      await Future<void>.delayed(Duration.zero);

      expect(uris.length, 2);
      expect(uris[0].queryParameters['window'], '5m');
      expect(uris[1].queryParameters['window'], '15m');
    });
  });
}

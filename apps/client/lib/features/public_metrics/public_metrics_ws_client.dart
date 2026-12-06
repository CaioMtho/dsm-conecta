import 'dart:async';

import 'package:web_socket_channel/web_socket_channel.dart';

import '../../core/network/api/api_config.dart';
import 'public_metrics_models.dart';

typedef PublicWebSocketChannelFactory = WebSocketChannel Function(Uri uri);
typedef PublicReconnectTimerFactory = Timer Function(
  Duration duration,
  void Function() callback,
);

class PublicMetricsWsClient {
  static const Duration maxBackoff = Duration(seconds: 30);

  final ApiConfig config;
  final PublicWebSocketChannelFactory _channelFactory;
  final PublicReconnectTimerFactory _timerFactory;

  final StreamController<PublicMetricsWsFrame> _framesController =
      StreamController<PublicMetricsWsFrame>.broadcast();
  final StreamController<WsConnectionStatus> _statusController =
      StreamController<WsConnectionStatus>.broadcast();

  WsConnectionStatus _status = WsConnectionStatus.disconnected;
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  Timer? _reconnectTimer;
  String _activeWindow = '5m';
  int _reconnectAttempt = 0;
  bool _intentionallyClosed = false;
  bool _disposed = false;

  PublicMetricsWsClient({
    required this.config,
    PublicWebSocketChannelFactory? channelFactory,
    PublicReconnectTimerFactory? timerFactory,
  })  : _channelFactory = channelFactory ?? WebSocketChannel.connect,
        _timerFactory = timerFactory ?? Timer.new;

  Stream<PublicMetricsWsFrame> get frames => _framesController.stream;
  Stream<WsConnectionStatus> get statusStream => _statusController.stream;
  WsConnectionStatus get status => _status;

  static Uri buildPublicMetricsUri({
    required ApiConfig config,
    String window = '5m',
  }) {
    final base = config.wsUri('/api/v1/ws/public-metrics');
    return base.replace(
      queryParameters: <String, String>{
        'window': window,
      },
    );
  }

  static Duration backoffForAttempt(int attempt) {
    final clampedAttempt = attempt.clamp(0, 10);
    final seconds = 1 << clampedAttempt;
    if (seconds >= maxBackoff.inSeconds) {
      return maxBackoff;
    }
    return Duration(seconds: seconds);
  }

  void connect({String window = '5m'}) {
    if (_disposed) return;
    _activeWindow = window;
    _intentionallyClosed = false;
    _reconnectAttempt = 0;
    _cancelReconnectTimer();
    _openSocket();
  }

  void disconnect() {
    _intentionallyClosed = true;
    _cancelReconnectTimer();
    _closeCurrentChannel();
    _emitStatus(WsConnectionStatus.disconnected);
  }

  void _openSocket() {
    _closeCurrentChannel();
    if (_disposed) return;

    _emitStatus(
      _reconnectAttempt == 0
          ? WsConnectionStatus.connecting
          : WsConnectionStatus.reconnecting,
    );

    final uri = buildPublicMetricsUri(
      config: config,
      window: _activeWindow,
    );

    late final WebSocketChannel channel;
    try {
      channel = _channelFactory(uri);
    } catch (_) {
      _scheduleReconnect();
      return;
    }
    _channel = channel;

    unawaited(
      channel.ready.then((_) {
        if (identical(_channel, channel) && !_disposed && !_intentionallyClosed) {
          _emitStatus(WsConnectionStatus.live);
        }
      }).catchError((Object _) {
        if (identical(_channel, channel)) {
          _handleClosed(channel);
        }
      }),
    );

    _subscription = channel.stream.listen(
      (dynamic raw) {
        if (!identical(_channel, channel) || _disposed) return;
        _reconnectAttempt = 0;
        if (_status != WsConnectionStatus.live) {
          _emitStatus(WsConnectionStatus.live);
        }
        final frame = PublicMetricsWsFrame.tryParse(raw);
        if (frame != null && !_framesController.isClosed) {
          _framesController.add(frame);
        }
      },
      onError: (Object _) {
        if (identical(_channel, channel)) {
          _handleClosed(channel);
        }
      },
      onDone: () {
        if (identical(_channel, channel)) {
          _handleClosed(channel);
        }
      },
      cancelOnError: true,
    );
  }

  void _handleClosed(WebSocketChannel closedChannel) {
    if (!identical(_channel, closedChannel)) return;
    _closeCurrentChannel();

    if (_disposed || _intentionallyClosed) {
      _emitStatus(WsConnectionStatus.disconnected);
      return;
    }

    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_disposed || _intentionallyClosed) return;
    _cancelReconnectTimer();
    _emitStatus(WsConnectionStatus.reconnecting);
    final delay = backoffForAttempt(_reconnectAttempt);
    _reconnectAttempt++;
    _reconnectTimer = _timerFactory(delay, () {
      _reconnectTimer = null;
      if (!_disposed && !_intentionallyClosed) {
        _openSocket();
      }
    });
  }

  void _cancelReconnectTimer() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
  }

  void _closeCurrentChannel() {
    final sub = _subscription;
    _subscription = null;
    if (sub != null) {
      unawaited(sub.cancel());
    }
    final ch = _channel;
    _channel = null;
    if (ch != null) {
      unawaited(ch.sink.close().catchError((Object _) {}));
    }
  }

  void _emitStatus(WsConnectionStatus next) {
    _status = next;
    if (!_statusController.isClosed) {
      _statusController.add(next);
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _intentionallyClosed = true;
    _cancelReconnectTimer();
    unawaited(_subscription?.cancel());
    _subscription = null;
    _closeCurrentChannel();
    unawaited(_framesController.close());
    unawaited(_statusController.close());
  }
}

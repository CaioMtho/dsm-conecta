import 'dart:async';

import 'package:web_socket_channel/web_socket_channel.dart';

import '../../../core/network/api/api_config.dart';
import 'metrics_models.dart';

typedef WebSocketChannelFactory = WebSocketChannel Function(Uri uri);
typedef ReconnectTimerFactory = Timer Function(
  Duration duration,
  void Function() callback,
);
typedef WsAuthFailureCallback = void Function(String? reason);

class MetricsWsClient {
  static const int policyViolationCloseCode = 1008;
  static const Duration maxBackoff = Duration(seconds: 30);

  final ApiConfig config;
  final WebSocketChannelFactory _channelFactory;
  final ReconnectTimerFactory _timerFactory;
  final WsAuthFailureCallback? onAuthFailure;

  final StreamController<MetricsWsFrame> _framesController =
      StreamController<MetricsWsFrame>.broadcast();
  final StreamController<WsConnectionStatus> _statusController =
      StreamController<WsConnectionStatus>.broadcast();

  WsConnectionStatus _status = WsConnectionStatus.disconnected;
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  Timer? _reconnectTimer;
  MetricsWindow? _activeWindow;
  String? _activeToken;
  int _reconnectAttempt = 0;
  bool _intentionallyClosed = false;
  bool _disposed = false;

  MetricsWsClient({
    required this.config,
    WebSocketChannelFactory? channelFactory,
    ReconnectTimerFactory? timerFactory,
    this.onAuthFailure,
  })  : _channelFactory = channelFactory ?? WebSocketChannel.connect,
        _timerFactory = timerFactory ?? Timer.new;

  Stream<MetricsWsFrame> get frames => _framesController.stream;
  Stream<WsConnectionStatus> get statusStream => _statusController.stream;
  WsConnectionStatus get status => _status;

  static Uri buildMetricsUri({
    required ApiConfig config,
    required MetricsWindow window,
    required String token,
  }) {
    final base = config.wsUri('/api/v1/ws/metrics');
    return base.replace(
      queryParameters: <String, String>{
        'window': window.apiValue,
        'token': token,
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

  void connect({
    required MetricsWindow window,
    required String token,
  }) {
    if (_disposed) return;
    _activeWindow = window;
    _activeToken = token;
    _intentionallyClosed = false;
    _reconnectAttempt = 0;
    _cancelReconnectTimer();
    _openSocket();
  }

  void changeWindow(MetricsWindow window) {
    if (_disposed) return;
    _activeWindow = window;
    final token = _activeToken;
    if (token == null || token.isEmpty) return;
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
    final window = _activeWindow;
    final token = _activeToken;
    if (_disposed || window == null || token == null || token.isEmpty) {
      return;
    }

    _emitStatus(
      _reconnectAttempt == 0
          ? WsConnectionStatus.connecting
          : WsConnectionStatus.reconnecting,
    );

    final uri = buildMetricsUri(
      config: config,
      window: window,
      token: token,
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
        final frame = MetricsWsFrame.tryParse(raw);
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
    final closeCode = closedChannel.closeCode;
    final closeReason = closedChannel.closeReason;
    _closeCurrentChannel();

    if (_disposed || _intentionallyClosed) {
      _emitStatus(WsConnectionStatus.disconnected);
      return;
    }

    if (closeCode == policyViolationCloseCode) {
      _intentionallyClosed = true;
      _cancelReconnectTimer();
      _emitStatus(WsConnectionStatus.disconnected);
      onAuthFailure?.call(closeReason);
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

import 'dart:async';
import 'dart:convert';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'api_config.dart';

class WebSocketService {
  final String baseUrl;
  final _eventsController = StreamController<Map<String, dynamic>>.broadcast();

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  Timer? _reconnectTimer;
  Timer? _heartbeatTimer;

  String? _activeToken;
  bool _manuallyClosed = false;
  int _reconnectAttempt = 0;

  WebSocketService({required this.baseUrl});

  Stream<Map<String, dynamic>> get events => _eventsController.stream;

  void connect(String token) {
    _manuallyClosed = false;
    _activeToken = token;
    _reconnectAttempt = 0;
    _openSocket();
  }

  void _openSocket() {
    final token = _activeToken;
    if (_manuallyClosed || token == null || token.isEmpty) return;

    _cleanupSocket();

    try {
      final uri = _buildWsUri(baseUrl, token);
      final channel = WebSocketChannel.connect(uri);
      _channel = channel;

      // Prevent unhandled async errors when the server is unreachable.
      channel.ready.catchError((_) {
        _scheduleReconnect();
      });

      _subscription = channel.stream.listen(
        (dynamic data) {
          _reconnectAttempt = 0;
          if (data is String) {
            try {
              final decoded = jsonDecode(data);
              if (decoded is Map<String, dynamic>) {
                _eventsController.add(decoded);
              }
            } catch (_) {
              // Ignore malformed frames
            }
          }
        },
        onDone: _scheduleReconnect,
        onError: (_) => _scheduleReconnect(),
        cancelOnError: false,
      );

      _heartbeatTimer?.cancel();
      _heartbeatTimer = Timer.periodic(const Duration(seconds: 25), (_) {
        sendHeartbeat();
      });
    } catch (_) {
      _scheduleReconnect();
    }
  }

  Uri _buildWsUri(String rawBaseUrl, String token) {
    if (rawBaseUrl == ApiConfig.normalizedBaseUrl && ApiConfig.isConfigured) {
      return ApiConfig.wsUri(token);
    }
    final httpUri = Uri.parse(rawBaseUrl);
    final wsScheme = httpUri.scheme == 'https' ? 'wss' : 'ws';
    return httpUri.replace(
      scheme: wsScheme,
      path: '${httpUri.path}/ws',
      queryParameters: {'token': token},
    );
  }

  void _scheduleReconnect() {
    _heartbeatTimer?.cancel();
    if (_manuallyClosed || _activeToken == null) return;
    _reconnectTimer?.cancel();
    _reconnectAttempt++;
    final seconds = (_reconnectAttempt * 2).clamp(2, 15);
    _reconnectTimer = Timer(Duration(seconds: seconds), _openSocket);
  }

  void sendTyping(String chatId, bool isTyping) {
    _send({
      'type': isTyping ? 'typing:start' : 'typing:stop',
      'chatId': chatId,
    });
  }

  void sendHeartbeat() {
    _send({'type': 'presence:heartbeat'});
  }

  void _send(Map<String, dynamic> payload) {
    final ch = _channel;
    if (ch == null) return;
    try {
      ch.sink.add(jsonEncode(payload));
    } catch (_) {
      // Ignore send errors on closed socket
    }
  }

  void _cleanupSocket() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _subscription?.cancel();
    _subscription = null;
    _channel?.sink.close();
    _channel = null;
  }

  void disconnect() {
    _manuallyClosed = true;
    _activeToken = null;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _cleanupSocket();
  }

  void dispose() {
    disconnect();
    _eventsController.close();
  }
}

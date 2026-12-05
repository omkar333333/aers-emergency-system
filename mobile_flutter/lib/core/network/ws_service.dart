import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:web_socket_channel/web_socket_channel.dart';

import '../config/app_config.dart';

enum WsConnectionState { disconnected, connecting, connected }

class WsService {
  WebSocketChannel? _channel;
  Timer? _reconnectTimer;
  Timer? _pingTimer;
  Timer? _readyTimeoutTimer;
  int _attempt = 0;
  bool _manualClose = false;

  final _controller = StreamController<Map<String, dynamic>>.broadcast();
  final _stateController = StreamController<WsConnectionState>.broadcast();

  Stream<Map<String, dynamic>> get events => _controller.stream;
  Stream<WsConnectionState> get connectionStates => _stateController.stream;

  void connect(String pathWithQuery) {
    _manualClose = false;
    unawaited(_open(pathWithQuery));
  }

  Future<void> _open(String pathWithQuery) async {
    if (_manualClose) return;
    if (!_stateController.isClosed) {
      _stateController.add(WsConnectionState.connecting);
    }
    final uri = Uri.parse('${AppConfig.wsBaseUrl}$pathWithQuery');
    try {
      final channel = WebSocketChannel.connect(uri);
      _channel = channel;

      _readyTimeoutTimer?.cancel();
      bool timedOut = false;
      final readyCompleter = Completer<void>();
      _readyTimeoutTimer = Timer(const Duration(seconds: 6), () {
        timedOut = true;
        if (!readyCompleter.isCompleted) {
          readyCompleter.completeError(TimeoutException('WebSocket handshake timed out'));
        }
        try {
          channel.sink.close();
        } catch (_) {}
      });
      unawaited(channel.ready.then((_) {
        _readyTimeoutTimer?.cancel();
        if (!readyCompleter.isCompleted) readyCompleter.complete();
      }).catchError((Object e) {
        _readyTimeoutTimer?.cancel();
        if (!readyCompleter.isCompleted) readyCompleter.completeError(e);
      }));

      await readyCompleter.future;
      if (timedOut || _manualClose || _channel != channel) return;

      if (!_stateController.isClosed) {
        _stateController.add(WsConnectionState.connected);
      }
      _attempt = 0;

      _pingTimer?.cancel();
      _pingTimer = Timer.periodic(const Duration(seconds: 20), (_) {
        try {
          _channel?.sink.add('ping');
        } catch (_) {}
      });

      channel.stream.listen(
        (raw) {
          try {
            final parsed = jsonDecode(raw.toString()) as Map<String, dynamic>;
            if (!_controller.isClosed) _controller.add(parsed);
          } catch (_) {}
        },
        onError: (_) => _scheduleReconnect(pathWithQuery),
        onDone: () => _scheduleReconnect(pathWithQuery),
      );
    } catch (_) {
      _scheduleReconnect(pathWithQuery);
    }
  }

  void _scheduleReconnect(String pathWithQuery) {
    if (_manualClose) return;
    if (!_stateController.isClosed) {
      _stateController.add(WsConnectionState.disconnected);
    }
    _pingTimer?.cancel();
    final delaySec = min(30, pow(2, _attempt).toInt());
    _attempt++;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(Duration(seconds: delaySec), () => _open(pathWithQuery));
  }

  void dispose() {
    _manualClose = true;
    _readyTimeoutTimer?.cancel();
    _reconnectTimer?.cancel();
    _pingTimer?.cancel();
    _channel?.sink.close();
    _controller.close();
    _stateController.close();
  }
}

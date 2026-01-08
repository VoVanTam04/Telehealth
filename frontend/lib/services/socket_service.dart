import 'package:socket_io_client/socket_io_client.dart' as IO;

class SocketService {
  static final SocketService _inst = SocketService._internal();
  factory SocketService() => _inst;
  SocketService._internal();

  IO.Socket? _socket;

  void connectAsPatient({
    required String baseUrl,     // VD: http://10.0.2.2:3000
    required String patientId,   // String
    void Function()? onConnected,
    void Function()? onDisconnected,
    void Function(Object err)? onError,
  }) {
    final opts = IO.OptionBuilder()
        .setTransports(['websocket'])
        .enableForceNew()
        .enableAutoConnect()
        .setQuery({'role': 'patient', 'patientId': patientId})
        .build();

    _socket?.dispose();
    _socket = IO.io(baseUrl, opts);

    _socket!
      ..on('connect', (_) => onConnected?.call())
      ..on('disconnect', (_) => onDisconnected?.call())
      ..on('connect_error', (e) => onError?.call(e))
      ..connect();
  }

  void on(String event, Function(dynamic data) handler) {
    _socket?.on(event, handler);
  }

  void off(String event) {
    _socket?.off(event);
  }

  void dispose() {
    _socket?.dispose();
    _socket = null;
  }
}

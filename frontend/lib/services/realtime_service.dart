import 'package:socket_io_client/socket_io_client.dart' as io;
import 'package:flutter/foundation.dart';

typedef PaymentUpdatedHandler = void Function(Map<String, dynamic> payload);
typedef AppointmentCreatedHandler = void Function(Map<String, dynamic> payload);
typedef StatusUpdatedHandler = void Function(Map<String, dynamic> payload);
typedef EarlyJoinHandler = void Function(Map<String, dynamic> payload);

class RealtimeService {
  final String baseUrl;   // ví dụ: http://192.168.1.44:3000
  final String namespace; // /realtime
  io.Socket? _socket;
  final _connected = ValueNotifier<bool>(false);

  // ✅ nhớ các room cần ở, để khi connect/reconnect sẽ join lại
  final Set<String> _desiredRooms = <String>{};

  RealtimeService({ required this.baseUrl, this.namespace = '/realtime' });

  ValueListenable<bool> get isConnected => _connected;

  void connect({String? jwt}) {
    if (_socket != null) return;
    final url = '$baseUrl$namespace';
    _socket = io.io(
      url,
      io.OptionBuilder()
        // Cho phép cả websocket và polling để tăng tương thích mạng/thực tế thiết bị
        .setTransports(['websocket', 'polling'])
        .enableReconnection()
        .setReconnectionDelay(1000)
        .setExtraHeaders({'Accept': 'application/json'})
        .setAuth(jwt == null ? {} : {'token': jwt})
        .build(),
    );

    // 🔗 Connected (kể cả sau khi tự reconnect) -> join lại tất cả phòng
    _socket!.on('connect', (_) {
      _connected.value = true;
      debugPrint('[RT] connected ${_socket!.id}');
      _rejoinDesiredRooms();
    });

    _socket!.on('disconnect', (_) {
      _connected.value = false;
      debugPrint('[RT] disconnected');
    });
    _socket!.on('connect_error', (e) => debugPrint('[RT] connect_error: $e'));
    _socket!.on('error', (e) => debugPrint('[RT] error: $e'));
  }

  void dispose() {
    _socket?.dispose();
    _socket = null;
    _connected.value = false;
    _desiredRooms.clear();
  }
  void onEarlyJoin(EarlyJoinHandler handler) {
    _socket?.off('appointment.early_join');
    _socket?.on('appointment.early_join', (data) {
      if (data is Map) handler(Map<String, dynamic>.from(data));
    });
  }
  void joinUserRoom(int userId) => joinRooms(['user:$userId']);
  void joinAppointmentRoom(int apptId) => joinRooms(['appointment:$apptId']);
  // -- Rooms -------------------------------------------------
  void joinRooms(List<String> rooms) {
    _desiredRooms.addAll(rooms);
    if (_socket != null && _connected.value) {
      // ignore: avoid_print
      print('[RT] join rooms: ${rooms.join(', ')}');
      _socket!.emit('join', {'rooms': rooms});
    }
  }

  void leaveRooms(List<String> rooms) {
    for (final r in rooms) { _desiredRooms.remove(r); }
    if (_socket != null && _connected.value) {
      _socket!.emit('leave', {'rooms': rooms});
    }
  }

  void _rejoinDesiredRooms() {
    if (_desiredRooms.isEmpty) return;
    _socket?.emit('join', {'rooms': _desiredRooms.toList()});
  }

  // Tiện ích chuyên biệt
  void joinDoctorRoom(int doctorId) => joinRooms(['doctor:$doctorId']);
  void leaveDoctorRoom(int doctorId) => leaveRooms(['doctor:$doctorId']);

  // -- Events ------------------------------------------------
  void onAppointmentCreated(AppointmentCreatedHandler handler) {
    _socket?.off('appointment.created');
    _socket?.on('appointment.created', (data) {
      if (data is Map) handler(Map<String, dynamic>.from(data));
    });
  }
  void onPaymentUpdated(PaymentUpdatedHandler handler) {
    _socket?.off('appointment.payment_updated');
    _socket?.on('appointment.payment_updated', (data) {
      if (data is Map) handler(Map<String, dynamic>.from(data));
    });
  }
  void onStatusUpdated(StatusUpdatedHandler handler) {
    _socket?.off('appointment.status_updated');
    _socket?.on('appointment.status_updated', (data) {
      if (data is Map) handler(Map<String, dynamic>.from(data));
    });
  }
}

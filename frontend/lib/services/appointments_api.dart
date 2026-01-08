import 'dart:convert';
import 'package:http/http.dart' as http;
import '../app_config.dart';

class AppointmentBrief {
  final int id;
  final String otherName;   // tên đối tác: với bệnh nhân -> bác sĩ; với bác sĩ -> bệnh nhân
  final String? otherAvatar;
  final String status;      // trạng thái (PENDING, CONFIRMED, COMPLETED...)
  final DateTime? startTime; // giờ khám thực tế mới nhất (nếu BE trả về)
  
  AppointmentBrief({
    required this.id,
    required this.otherName,
    required this.otherAvatar,
    required this.status,
    this.startTime,
  });

  factory AppointmentBrief.fromJsonForPatient(Map<String, dynamic> j) {
    final doc = j['doctor'] as Map<String, dynamic>? ?? {};
    // Tùy backend trả về trường nào, lấy ưu tiên startTime, fallback appointmentTime
    DateTime? sTime;
    final timeStr = j['startTime'] ?? j['appointmentTime'] ?? j['date'];
    if (timeStr is String && timeStr.isNotEmpty) {
      sTime = DateTime.tryParse(timeStr);
    }
    return AppointmentBrief(
      id: (j['id'] as num).toInt(),
      otherName: (doc['name'] ?? 'Bác sĩ').toString(),
      otherAvatar: (doc['avatar'] as String?),
      status: (j['status'] ?? '').toString(),
      startTime: sTime,
    );
  }

  factory AppointmentBrief.fromJsonForDoctor(Map<String, dynamic> j) {
    final p = j['patient'] as Map<String, dynamic>? ?? {};
    DateTime? sTime;
    final timeStr = j['startTime'] ?? j['appointmentTime'] ?? j['date'];
    if (timeStr is String && timeStr.isNotEmpty) {
      sTime = DateTime.tryParse(timeStr);
    }
    return AppointmentBrief(
      id: (j['id'] as num).toInt(),
      otherName: (p['name'] ?? 'Bệnh nhân').toString(),
      otherAvatar: (p['avatar'] as String?),
      status: (j['status'] ?? '').toString(),
      startTime: sTime,
    );
  }
}

class AppointmentsApi {
  /// Bệnh nhân xem danh sách cuộc hẹn của mình
  static Future<List<AppointmentBrief>> listForPatient(int patientId) async {
    final base = await AppConfig.apiBase();
    final url = Uri.parse('$base/appointments/mine?patientId=$patientId');
    final res = await http.get(url);
    if (res.statusCode != 200) return [];
    final data = jsonDecode(res.body);
    final list = (data is List) ? data : (data['items'] ?? []) as List;
    return list
        .map((e) => AppointmentBrief.fromJsonForPatient(e as Map<String, dynamic>))
        .toList();
  }

  /// Bác sĩ xem danh sách cuộc hẹn của mình
  static Future<List<AppointmentBrief>> listForDoctor(int doctorId) async {
    final base = await AppConfig.apiBase();
    final url = Uri.parse('$base/appointments/mine?doctorId=$doctorId');
    final res = await http.get(url);
    if (res.statusCode != 200) return [];
    final data = jsonDecode(res.body);
    final list = (data is List) ? data : (data['items'] ?? []) as List;
    return list
        .map((e) => AppointmentBrief.fromJsonForDoctor(e as Map<String, dynamic>))
        .toList();
  }
}

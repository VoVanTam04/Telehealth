import 'dart:convert';
import 'package:http/http.dart' as http;

import '../app_config.dart';
import '../models/appointment.dart';
import '../models/appointment_mapper.dart';
import '../models/appointment_detail.dart';

/// Thông tin về một slot thời gian
/// 
/// Chứa thông tin về trạng thái của slot:
/// - time: Thời gian slot
/// - available: Slot có sẵn để đặt (true nếu có thể đặt)
/// - booked: Slot đã được đặt (true nếu đã có appointment)
/// - past: Slot đã qua (true nếu là quá khứ)
class SlotInfo {
  final DateTime time;
  final bool available;
  final bool booked;
  final bool past;

  const SlotInfo({
    required this.time,
    required this.available,
    required this.booked,
    required this.past,
  });
}

class AppointmentService {
  /// Lấy danh sách slots của bác sĩ cho một ngày
  /// 
  /// Trả về danh sách SlotInfo bao gồm:
  /// - time: Thời gian slot
  /// - available: Slot có sẵn để đặt
  /// - booked: Slot đã được đặt
  /// - past: Slot đã qua (quá khứ)
  Future<List<SlotInfo>> getDoctorSlots({
    required int doctorId,
    required DateTime date,
  }) async {
    final dateStr =
        '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';

    final base = await AppConfig.apiBase();
    final url = Uri.parse('$base/appointments/doctor/$doctorId/slots?date=$dateStr');

    final res = await http.get(url);
    if (res.statusCode == 200) {
      final arr = jsonDecode(res.body) as List;
      return arr
          .map<SlotInfo>((e) {
            final map = e as Map<String, dynamic>;
            return SlotInfo(
              time: DateTime.parse(map['time'] as String).toLocal(),
              available: map['available'] as bool? ?? false,
              booked: map['booked'] as bool? ?? false,
              past: map['past'] as bool? ?? false,
            );
          })
          .toList();
    }
    throw Exception('getDoctorSlots failed: ${res.statusCode} ${res.body}');
  }

  Future<Appointment> create({
    required int patientId,
    required int doctorId,
    required DateTime appointmentTime,
    required String reason,
    String? symptoms,
    String? note,
    int? amount,
    String? triageId,
    List<AttachmentItem>? attachments,
  }) async {
    final base = await AppConfig.apiBase();
    final url = Uri.parse('$base/appointments');
    final atIso = appointmentTime.toIso8601String();

    final body = <String, dynamic>{
      'patientId': patientId,
      'doctorId': doctorId,
      'appointmentTime': atIso,
      'reason': reason,
      if (symptoms != null && symptoms.isNotEmpty) 'symptoms': symptoms,
      if (note != null && note.isNotEmpty) 'note': note,
      if (amount != null) 'amount': amount,
      if (triageId != null) 'triageId': triageId,
      if (attachments != null && attachments.isNotEmpty)
        'attachments': attachments.map((e) => e.toJson()).toList(),
    };

    final res = await http.post(
      url,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(body),
    );

    if (res.statusCode >= 200 && res.statusCode < 300) {
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      return mapAppointmentFromBackend(data);
    }
    throw Exception('Create appt failed: ${res.statusCode} ${res.body}');
  }

  Future<List<Appointment>> listMine({
    required String role,
    required int userId,
    String? status,
  }) async {
    final q = Uri(queryParameters: {
      'role': role,
      'userId': '$userId',
      if (status != null && status.isNotEmpty) 'status': status,
    }).query;

    final base = await AppConfig.apiBase();
    final url = Uri.parse('$base/appointments/mine?$q');

    final res = await http.get(url);

    if (res.statusCode == 200) {
      final arr = jsonDecode(res.body) as List;
      return arr
          .map((e) => mapAppointmentFromBackend(e as Map<String, dynamic>))
          .toList();
    }
    throw Exception('List appt failed: ${res.statusCode} ${res.body}');
  }

  Future<Appointment> updateStatus({
    required int id,
    required String status,
    String? reason,
  }) async {
    final base = await AppConfig.apiBase();
    final url = Uri.parse('$base/appointments/$id/status');

    final res = await http.patch(
      url,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'status': status,
        if (reason != null && reason.isNotEmpty) 'reason': reason,
      }),
    );

    if (res.statusCode >= 200 && res.statusCode < 300) {
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      return mapAppointmentFromBackend(data);
    }
    throw Exception('Update status failed: ${res.statusCode} ${res.body}');
  }

  Future<PendingList> getPending({
    required int doctorId,
    int page = 1,
    int limit = 20,
  }) async {
    final base = await AppConfig.apiBase();
    final url = Uri.parse('$base/appointments/pending?doctorId=$doctorId&page=$page&limit=$limit');
    final res = await http.get(url);

    if (res.statusCode == 200) {
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      return PendingList.fromJson(data);
    }
    throw Exception('Get pending failed: ${res.statusCode} ${res.body}');
  }

  Future<AppointmentDetail> getDetail(int id) async {
    final base = await AppConfig.apiBase();
    final url = Uri.parse('$base/appointments/$id/detail');
    final res = await http.get(url);

    if (res.statusCode == 200) {
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      return AppointmentDetail.fromJson(data);
    }
    throw Exception('Get detail failed: ${res.statusCode} ${res.body}');
  }

  Future<void> approve({
    required int id,
    String? doctorComment,
  }) async {
    final base = await AppConfig.apiBase();
    final url = Uri.parse('$base/appointments/$id/approve');

    final res = await http.patch(
      url,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        if (doctorComment != null && doctorComment.isNotEmpty) 'doctorComment': doctorComment,
      }),
    );

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Approve failed: ${res.statusCode} ${res.body}');
    }
  }

  Future<void> reject({
    required int id,
    required String rejectReason,
  }) async {
    final base = await AppConfig.apiBase();
    final url = Uri.parse('$base/appointments/$id/reject');

    final res = await http.patch(
      url,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'rejectReason': rejectReason}),
    );

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Reject failed: ${res.statusCode} ${res.body}');
    }
  }

  // ===================== ADD NEW: COMPLETE & AUTO-RESCHEDULE =====================
  /// Bác sĩ kết thúc ca khám, truyền thời gian thực tế khám xong để BE dời lịch tự động.
  Future<void> completeAppointment({
    required int id,
    required DateTime realEndTime,
  }) async {
    final base = await AppConfig.apiBase();
    final url = Uri.parse('$base/appointments/$id/complete');

    final res = await http.post(
      url,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'realEndTime': realEndTime.toIso8601String()}),
    );

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Complete appointment failed: ${res.statusCode} ${res.body}');
    }
    // Bạn có thể parse response nếu cần trả về lịch đã được dời, ví dụ:
    // final data = jsonDecode(res.body); return data['updatedAppointments'];
  }

  // ===================== RESCHEDULE METHODS =====================
  /// Bác sĩ đồng ý đề xuất dời lịch - gửi thông báo cho bệnh nhân
  Future<void> doctorAcceptReschedule({
    required List<int> appointmentIds,
    required DateTime realEndTime,
  }) async {
    final base = await AppConfig.apiBase();
    final url = Uri.parse('$base/appointments/doctor-accept-reschedule');

    final res = await http.post(
      url,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'appointmentIds': appointmentIds,
        'realEndTime': realEndTime.toIso8601String(),
      }),
    );

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Doctor accept reschedule failed: ${res.statusCode} ${res.body}');
    }
  }

  /// Bệnh nhân đồng ý dời lịch
  Future<void> acceptReschedule({
    required int appointmentId,
    required DateTime newTime,
  }) async {
    final base = await AppConfig.apiBase();
    final url = Uri.parse('$base/appointments/$appointmentId/accept-reschedule');

    final res = await http.post(
      url,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'newTime': newTime.toIso8601String(),
      }),
    );

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Accept reschedule failed: ${res.statusCode} ${res.body}');
    }
  }

  /// Bệnh nhân từ chối dời lịch
  Future<void> rejectReschedule({
    required int appointmentId,
    String actor = 'patient',
  }) async {
    final base = await AppConfig.apiBase();
    final url = Uri.parse('$base/appointments/$appointmentId/reject-reschedule');

    final res = await http.post(
      url,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'actor': actor}),
    );

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Reject reschedule failed: ${res.statusCode} ${res.body}');
    }
  }

  /// Bệnh nhân đề xuất đổi lịch
  Future<void> requestReschedule({
    required int appointmentId,
    required DateTime newTime,
    String actor = 'patient',
  }) async {
    final base = await AppConfig.apiBase();
    final url = Uri.parse('$base/appointments/$appointmentId/request-reschedule');

    final res = await http.post(
      url,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'newTime': newTime.toIso8601String(),
        'actor': actor,
      }),
    );

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Request reschedule failed: ${res.statusCode} ${res.body}');
    }
  }

  // ===================== HISTORY METHODS =====================
  /// Lấy lịch sử khám (COMPLETED) với filter theo ngày
  Future<HistoryResponse> getHistory({
    required String role,
    required int userId,
    DateTime? fromDate,
    DateTime? toDate,
    int page = 1,
    int limit = 50,
  }) async {
    final base = await AppConfig.apiBase();
    final queryParams = <String, String>{
      'role': role,
      'userId': userId.toString(),
      'page': page.toString(),
      'limit': limit.toString(),
    };

    if (fromDate != null) {
      queryParams['fromDate'] = '${fromDate.year.toString().padLeft(4, '0')}-'
          '${fromDate.month.toString().padLeft(2, '0')}-'
          '${fromDate.day.toString().padLeft(2, '0')}';
    }
    if (toDate != null) {
      queryParams['toDate'] = '${toDate.year.toString().padLeft(4, '0')}-'
          '${toDate.month.toString().padLeft(2, '0')}-'
          '${toDate.day.toString().padLeft(2, '0')}';
    }

    final url = Uri.parse('$base/appointments/history').replace(queryParameters: queryParams);
    final res = await http.get(url);

    if (res.statusCode == 200) {
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      return HistoryResponse.fromJson(data);
    }
    throw Exception('Get history failed: ${res.statusCode} ${res.body}');
  }
}

// ===================== HISTORY RESPONSE MODEL =====================
class HistoryResponse {
  final List<Appointment> items;
  final int total;
  final int page;
  final int limit;
  final int totalPages;

  HistoryResponse({
    required this.items,
    required this.total,
    required this.page,
    required this.limit,
    required this.totalPages,
  });

  factory HistoryResponse.fromJson(Map<String, dynamic> json) {
    return HistoryResponse(
      items: (json['items'] as List)
          .map((e) => mapAppointmentFromBackend(e as Map<String, dynamic>))
          .toList(),
      total: json['total'] as int,
      page: json['page'] as int,
      limit: json['limit'] as int,
      totalPages: json['totalPages'] as int,
    );
  }
}

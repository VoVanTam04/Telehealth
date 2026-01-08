import 'appointment.dart';

// Hàm parse ISO về local, có kiểm tra null & định dạng
DateTime _parseIsoLocal(dynamic v) {
  if (v == null) return DateTime.now();
  try {
    return DateTime.parse(v.toString()).toLocal();
  } catch (_) {
    return DateTime.now();
  }
}

class AppointmentDetail {
  final int id;
  final DateTime appointmentTime;
  final int? amount;
  final String status;

  final String? reason;
  final String? cancelReason;
  final String? symptoms;
  final String? note;
  final List<AttachmentItem> attachments;

  final DetailPatient? patient;
  final DetailDoctor? doctor;

  AppointmentDetail({
    required this.id,
    required this.appointmentTime,
    required this.status,
    this.amount,
    this.reason,
    this.cancelReason,
    this.symptoms,
    this.note,
    this.attachments = const [],
    this.patient,
    this.doctor,
  });

  factory AppointmentDetail.fromJson(Map<String, dynamic> j) {
    List<AttachmentItem> atts = const [];
    final a = j['attachments'];
    if (a is List) {
      atts = a.map((e) => AttachmentItem.fromJson(Map<String, dynamic>.from(e))).toList();
    }
    return AppointmentDetail(
      id: int.tryParse(j['id'].toString()) ?? 0,
      appointmentTime: _parseIsoLocal(j['appointmentTime']),
      amount: j['amount'] == null ? null : int.tryParse(j['amount'].toString()),
      status: j['status']?.toString() ?? 'PENDING',
      reason: j['reason']?.toString(),
      cancelReason: j['cancelReason']?.toString(),
      symptoms: j['symptoms']?.toString(),
      note: j['note']?.toString(),
      attachments: atts,
      patient: j['patient'] == null
          ? null
          : DetailPatient.fromJson(Map<String, dynamic>.from(j['patient'])),
      doctor: j['doctor'] == null
          ? null
          : DetailDoctor.fromJson(Map<String, dynamic>.from(j['doctor'])),
    );
  }
}

class DetailPatient {
  final int id;
  final String? name;
  final String? gender;
  final String? phone;
  final DateTime? birthday; // ngày (không timezone)
  final String? avatarUrl;

  DetailPatient({
    required this.id,
    this.name,
    this.gender,
    this.phone,
    this.birthday,
    this.avatarUrl,
  });

  factory DetailPatient.fromJson(Map<String, dynamic> j) {
    DateTime? bday;
    final bd = j['birthday']?.toString();
    if (bd != null && bd.isNotEmpty) {
      try {
        bday = DateTime.parse(bd);
      } catch (_) {}
    }
    return DetailPatient(
      id: int.tryParse(j['id'].toString()) ?? 0,
      name: j['name']?.toString(),
      gender: j['gender']?.toString(),
      phone: j['phone']?.toString(),
      birthday: bday,
      avatarUrl: j['avatarUrl']?.toString(),
    );
  }
}

class DetailDoctor {
  final int id;
  final String? name;
  final String? specialty;
  final String? avatarUrl;

  DetailDoctor({
    required this.id,
    this.name,
    this.specialty,
    this.avatarUrl,
  });

  factory DetailDoctor.fromJson(Map<String, dynamic> j) => DetailDoctor(
    id: int.tryParse(j['id'].toString()) ?? 0,
    name: j['name']?.toString(),
    specialty: j['specialty']?.toString(),
    avatarUrl: j['avatarUrl']?.toString(),
  );
}

/// Danh sách pending
class PendingList {
  final int total;
  final int page;
  final int limit;
  final List<PendingItem> items;

  PendingList({
    required this.total,
    required this.page,
    required this.limit,
    required this.items,
  });

  factory PendingList.fromJson(Map<String, dynamic> j) {
    final List<PendingItem> items = (j['items'] as List? ?? [])
        .map((e) => PendingItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    return PendingList(
      total: int.tryParse(j['total'].toString()) ?? items.length,
      page: int.tryParse(j['page']?.toString() ?? '1') ?? 1,
      limit: int.tryParse(j['limit']?.toString() ?? '20') ?? 20,
      items: items,
    );
  }
}

class PendingItem {
  final int id;
  final DateTime appointmentTime;
  final String? reason;
  final String? symptoms;
  final String? note;
  final DetailPatient? patient;

  PendingItem({
    required this.id,
    required this.appointmentTime,
    this.reason,
    this.symptoms,
    this.note,
    this.patient,
  });

  factory PendingItem.fromJson(Map<String, dynamic> j) => PendingItem(
    id: int.tryParse(j['id'].toString()) ?? 0,
    appointmentTime: _parseIsoLocal(j['appointmentTime']),
    reason: j['reason']?.toString(),
    symptoms: j['symptoms']?.toString(),
    note: j['note']?.toString(),
    patient: j['patient'] == null ? null : DetailPatient.fromJson(Map<String, dynamic>.from(j['patient'])),
  );
}

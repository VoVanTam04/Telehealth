import 'doctor.dart';

class Appointment {
  final String id;
  final Doctor doctor;
  final DateTime time;

  // Thêm: id bệnh nhân (để BS bắn FCM đúng đối tượng)
  final String? patientId;

  // Bổ sung luồng duyệt
  final String? reason;
  final String? symptoms;
  final List<AttachmentItem>? attachments;

  final String patientNote;
  final int? amount;          // null = QR động (nhập tiền khi quét)
  final String status;        // 'PENDING' | 'CONFIRMED' | ...
  final String paymentStatus; // 'UNPAID' | 'PAID'
  final String? paymentRef;   // mã giao dịch (tuỳ chọn)
  final String? doctorComment;
  final String? rejectReason;
  final String? cancelReason;

  const Appointment({
    required this.id,
    required this.doctor,
    required this.time,
    this.patientId,
    required this.patientNote,
    this.amount,
    this.status = 'PENDING',
    this.paymentStatus = 'UNPAID',
    this.paymentRef,
    this.reason,
    this.symptoms,
    this.attachments,
    this.doctorComment,
    this.rejectReason,
    this.cancelReason,
  });

  Appointment copyWith({
    Doctor? doctor,
    DateTime? time,
    String? patientId,
    String? patientNote,
    int? amount,
    String? status,
    String? paymentStatus,
    String? paymentRef,
    String? reason,
    String? symptoms,
    List<AttachmentItem>? attachments,
    String? doctorComment,
    String? rejectReason,
    String? cancelReason,
  }) {
    return Appointment(
      id: id,
      doctor: doctor ?? this.doctor,
      time: time ?? this.time,
      patientId: patientId ?? this.patientId,
      patientNote: patientNote ?? this.patientNote,
      amount: amount ?? this.amount,
      status: status ?? this.status,
      paymentStatus: paymentStatus ?? this.paymentStatus,
      paymentRef: paymentRef ?? this.paymentRef,
      reason: reason ?? this.reason,
      symptoms: symptoms ?? this.symptoms,
      attachments: attachments ?? this.attachments,
      doctorComment: doctorComment ?? this.doctorComment,
      rejectReason: rejectReason ?? this.rejectReason,
      cancelReason: cancelReason ?? this.cancelReason,
    );
  }
}

/// Dùng chung cho cả detail & create payload
class AttachmentItem {
  final String name;
  final String url;
  final String? type;

  const AttachmentItem({required this.name, required this.url, this.type});

  factory AttachmentItem.fromJson(Map<String, dynamic> j) =>
      AttachmentItem(name: j['name'] ?? '', url: j['url'] ?? '', type: j['type']);

  Map<String, dynamic> toJson() => {'name': name, 'url': url, if (type != null) 'type': type};
}

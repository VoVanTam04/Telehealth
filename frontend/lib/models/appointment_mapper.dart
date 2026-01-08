import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'appointment.dart';
import 'doctor.dart';

Appointment mapAppointmentFromBackend(Map<String, dynamic> j) {
  debugPrint('[APPT][RAW] $j');

  String s(dynamic v) => (v?.toString() ?? '').trim();

  String firstNonEmpty(List<dynamic> candidates, {String fallback = ''}) {
    for (final c in candidates) {
      final v = s(c);
      if (v.isNotEmpty) return v;
    }
    return fallback;
  }

  int safeInt(dynamic v, [int fallback = 0]) {
    if (v == null) return fallback;
    if (v is int) return v;
    if (v is String) return int.tryParse(v) ?? fallback;
    return fallback;
  }

  // ---------- Doctor fields ----------
  final doctorId   = firstNonEmpty([j['doctorId'], j['doctor_id']], fallback: '0');
  final doctorName = firstNonEmpty([j['doctorName'], j['u_name'], j['name']], fallback: 'Bác sĩ');
  final specialty  = firstNonEmpty([j['doctorSpecialty'], j['specialty']]);
  final city       = firstNonEmpty([j['doctorCity'], j['city']], fallback: 'TP HCM');

  // ---------- Patient fields ----------
  final patientId  = firstNonEmpty([j['patientId'], j['a_patientId'], j['patient_id']]);

  String bankBin = s(j['bankBin']).replaceAll(RegExp(r'[^0-9]'), '');
  if (bankBin.length != 6) bankBin = '';
  String bankName = s(j['doctorBank']).toLowerCase().replaceAll(' ', '');
  String account  = s(j['doctorBankAccount']).replaceAll(RegExp(r'[^0-9]'), '');
  if (account.length > 19) account = account.substring(0, 19);

  final doctorFee = safeInt(j['doctorFee'], 0);

  // ---------- Appointment fields ----------
  final idRaw = firstNonEmpty([j['id']], fallback: '0');
  final id = idRaw.isEmpty ? '0' : idRaw;

  // LẤY GIỜ KHÁM ĐÚNG NHẤT (ưu tiên trường mới nhất từ BE)
  DateTime time;
  try {
    final timeStr = firstNonEmpty([j['appointmentTime'], j['startTime'], j['date']]);
    time = DateTime.parse(timeStr).toLocal();
  } catch (_) {
    debugPrint('[APPT][WARN] appointmentTime/startTime parse failed → now()');
    time = DateTime.now();
  }

  int? amount;
  final amt = j['amount'];
  if (amt == null) {
    amount = null;
  } else if (amt is int) {
    amount = amt;
  } else if (amt is String) {
    amount = int.tryParse(amt);
  }

  final status        = firstNonEmpty([j['status']],        fallback: 'PENDING');
  final paymentStatus = firstNonEmpty([j['paymentStatus']], fallback: 'UNPAID');
  final paymentRefRaw = firstNonEmpty([j['paymentRef']]);
  final paymentRef    = paymentRefRaw.isEmpty ? null : paymentRefRaw;
  final note          = firstNonEmpty([j['note']]);

  // NEW: duyệt
  final reason    = s(j['reason']).isEmpty ? null : s(j['reason']);
  final symptoms  = s(j['symptoms']).isEmpty ? null : s(j['symptoms']);
  final reject    = s(j['rejectReason']).isEmpty ? null : s(j['rejectReason']);
  final dcomment  = s(j['doctorComment']).isEmpty ? null : s(j['doctorComment']);
  final cancel    = s(j['cancelReason']).isEmpty ? null : s(j['cancelReason']);

  List<AttachmentItem>? attachments;
  final rawAttach = j['attachments'];
  if (rawAttach is List) {
    attachments = rawAttach.map((e) => AttachmentItem.fromJson(Map<String, dynamic>.from(e))).toList();
  } else if (rawAttach is String && rawAttach.isNotEmpty) {
    try {
      final arr = (jsonDecode(rawAttach) as List).cast<dynamic>();
      attachments = arr.map((e) => AttachmentItem.fromJson(Map<String, dynamic>.from(e))).toList();
    } catch (_) {}
  }

  final doctor = Doctor(
    id: doctorId,
    name: doctorName,
    specialty: specialty,
    fee: doctorFee,
    account: account,
    bank: bankName.isEmpty ? null : bankName,
    bankBin: bankBin.isEmpty ? null : bankBin,
    city: city,
  );

  return Appointment(
    id: id,
    doctor: doctor,
    time: time,
    patientId: patientId.isEmpty ? null : patientId,
    patientNote: note,
    amount: amount,
    status: status,
    paymentStatus: paymentStatus,
    paymentRef: paymentRef,
    reason: reason,
    symptoms: symptoms,
    attachments: attachments,
    doctorComment: dcomment,
    rejectReason: reject,
    cancelReason: cancel,
  );
}

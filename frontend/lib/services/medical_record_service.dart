import 'dart:convert';
import 'package:http/http.dart' as http;
import '../app_config.dart';
import 'session_service.dart';

class MedicalRecord {
  final int id;
  final int patientId;
  final int doctorId;
  final int? appointmentId;
  final String? chiefComplaint;
  final String? symptoms;
  final String? diagnosis;
  final String? treatment;
  final String? prescription;
  final String? notes;
  final List<dynamic>? attachments;
  final DateTime visitDate;
  final String? visitType;
  final String? doctorName;
  final String? doctorSpecialty;
  final DateTime createdAt;
  final DateTime updatedAt;

  MedicalRecord({
    required this.id,
    required this.patientId,
    required this.doctorId,
    this.appointmentId,
    this.chiefComplaint,
    this.symptoms,
    this.diagnosis,
    this.treatment,
    this.prescription,
    this.notes,
    this.attachments,
    required this.visitDate,
    this.visitType,
    this.doctorName,
    this.doctorSpecialty,
    required this.createdAt,
    required this.updatedAt,
  });

  factory MedicalRecord.fromJson(Map<String, dynamic> json) {
    return MedicalRecord(
      id: json['id'] as int,
      patientId: json['patientId'] as int,
      doctorId: json['doctorId'] as int,
      appointmentId: json['appointmentId'] as int?,
      chiefComplaint: json['chiefComplaint'] as String?,
      symptoms: json['symptoms'] as String?,
      diagnosis: json['diagnosis'] as String?,
      treatment: json['treatment'] as String?,
      prescription: json['prescription'] as String?,
      notes: json['notes'] as String?,
      attachments: json['attachments'] != null
          ? (json['attachments'] is String
              ? jsonDecode(json['attachments'] as String)
              : json['attachments'] as List<dynamic>?)
          : null,
      visitDate: DateTime.parse(json['visitDate'] as String).toLocal(),
      visitType: json['visitType'] as String?,
      doctorName: json['doctorName'] as String?,
      doctorSpecialty: json['doctorSpecialty'] as String?,
      createdAt: DateTime.parse(json['createdAt'] as String).toLocal(),
      updatedAt: DateTime.parse(json['updatedAt'] as String).toLocal(),
    );
  }
}

class MedicalRecordListResponse {
  final List<MedicalRecord> records;
  final int total;
  final int page;
  final int limit;

  MedicalRecordListResponse({
    required this.records,
    required this.total,
    required this.page,
    required this.limit,
  });
}

class MedicalRecordService {
  /// Lấy danh sách hồ sơ của bệnh nhân
  Future<MedicalRecordListResponse> getPatientRecords({
    required int patientId,
    int page = 1,
    int limit = 20,
  }) async {
    final base = await AppConfig.apiBase();
    final token = SessionService.I.jwt;

    final headers = {
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };

    final url = Uri.parse('$base/medical-records/patient/$patientId?page=$page&limit=$limit');
    // ignore: avoid_print
    print('[MedicalRecordService] Fetching patient records from: $url');
    
    try {
      final res = await http.get(
        url,
        headers: headers,
      ).timeout(
        const Duration(seconds: 10),
        onTimeout: () {
          throw Exception('Request timeout after 10 seconds');
        },
      );

      // ignore: avoid_print
      print('[MedicalRecordService] Patient records response status: ${res.statusCode}');
      // ignore: avoid_print
      print('[MedicalRecordService] Patient records response body length: ${res.body.length}');

      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body) as Map<String, dynamic>;
        final records = (decoded['records'] as List)
            .map((r) => MedicalRecord.fromJson(r as Map<String, dynamic>))
            .toList();
        // ignore: avoid_print
        print('[MedicalRecordService] Parsed ${records.length} records');
        return MedicalRecordListResponse(
          records: records,
          total: decoded['total'] as int,
          page: decoded['page'] as int,
          limit: decoded['limit'] as int,
        );
      }
      throw Exception('Get patient records failed: ${res.statusCode} ${res.body}');
    } catch (e) {
      // ignore: avoid_print
      print('[MedicalRecordService] Error fetching patient records: $e');
      rethrow;
    }
  }

  /// Lấy chi tiết một hồ sơ
  Future<MedicalRecord> getRecord(int recordId) async {
    final base = await AppConfig.apiBase();
    final token = SessionService.I.jwt;

    final headers = {
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };

    final url = Uri.parse('$base/medical-records/$recordId');
    // ignore: avoid_print
    print('Fetching medical record from: $url');
    
    try {
      final res = await http.get(
        url,
        headers: headers,
      ).timeout(
        const Duration(seconds: 10),
        onTimeout: () {
          throw Exception('Request timeout after 10 seconds');
        },
      );

      // ignore: avoid_print
      print('Medical record response status: ${res.statusCode}');
      // ignore: avoid_print
      print('Medical record response body: ${res.body}');

      if (res.statusCode == 200) {
        final json = jsonDecode(res.body) as Map<String, dynamic>;
        return MedicalRecord.fromJson(json);
      }
      throw Exception('Get medical record failed: ${res.statusCode} ${res.body}');
    } catch (e) {
      // ignore: avoid_print
      print('Error fetching medical record: $e');
      rethrow;
    }
  }

  /// Tạo hoặc cập nhật hồ sơ từ lịch khám
  Future<MedicalRecord> createOrUpdateFromAppointment({
    required int appointmentId,
    String? diagnosis,
    String? treatment,
    String? prescription,
    String? notes,
  }) async {
    // Nếu prescription là String, convert sang structured format
    List<Map<String, dynamic>>? prescriptionList;
    if (prescription != null && prescription.isNotEmpty) {
      prescriptionList = [
        {
          'name': prescription,
          'dosage': '',
          'frequency': '',
          'duration': '',
          'note': '',
        }
      ];
    }
    
    return createMedicalRecord(
      appointmentId: appointmentId,
      diagnosis: diagnosis,
      treatment: treatment,
      prescription: prescriptionList,
      notes: notes,
    );
  }

  /// Tạo hoặc cập nhật hồ sơ từ lịch khám (với structured prescription)
  Future<MedicalRecord> createMedicalRecord({
    required int appointmentId,
    String? diagnosis,
    String? icd10Code,
    String? treatment,
    List<Map<String, dynamic>>? prescription,
    String? notes,
    String? followUpDate,
  }) async {
    final base = await AppConfig.apiBase();
    final token = SessionService.I.jwt;

    final headers = {
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };

    final body = <String, dynamic>{
      'appointmentId': appointmentId,
    };

    if (diagnosis != null && diagnosis.isNotEmpty) {
      body['diagnosis'] = diagnosis;
    }
    if (icd10Code != null && icd10Code.isNotEmpty) {
      body['icd10Code'] = icd10Code;
    }
    if (treatment != null && treatment.isNotEmpty) {
      body['treatment'] = treatment;
    }
    if (prescription != null && prescription.isNotEmpty) {
      body['prescription'] = prescription;
    }
    if (notes != null && notes.isNotEmpty) {
      body['notes'] = notes;
    }
    if (followUpDate != null && followUpDate.isNotEmpty) {
      body['followUpDate'] = followUpDate;
    }

    final res = await http.post(
      Uri.parse('$base/medical-records'),
      headers: headers,
      body: jsonEncode(body),
    );

    if (res.statusCode == 200 || res.statusCode == 201) {
      return MedicalRecord.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
    }
    throw Exception('Create medical record failed: ${res.statusCode} ${res.body}');
  }

  /// Cập nhật hồ sơ
  Future<MedicalRecord> updateRecord({
    required int recordId,
    String? diagnosis,
    String? treatment,
    String? prescription,
    String? notes,
  }) async {
    final base = await AppConfig.apiBase();
    final token = SessionService.I.jwt;

    final headers = {
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };

    final res = await http.patch(
      Uri.parse('$base/medical-records/$recordId'),
      headers: headers,
      body: jsonEncode({
        if (diagnosis != null) 'diagnosis': diagnosis,
        if (treatment != null) 'treatment': treatment,
        if (prescription != null) 'prescription': prescription,
        if (notes != null) 'notes': notes,
      }),
    );

    if (res.statusCode == 200) {
      return MedicalRecord.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
    }
    throw Exception('Update medical record failed: ${res.statusCode} ${res.body}');
  }

  /// Tìm hồ sơ theo appointmentId
  Future<MedicalRecord?> findByAppointmentId(int appointmentId) async {
    final base = await AppConfig.apiBase();
    final token = SessionService.I.jwt;

    final headers = {
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };

    final res = await http.get(
      Uri.parse('$base/medical-records/appointment/$appointmentId'),
      headers: headers,
    );

    if (res.statusCode == 200) {
      final body = jsonDecode(res.body);
      if (body == null) return null;
      return MedicalRecord.fromJson(body as Map<String, dynamic>);
    }
    if (res.statusCode == 404) return null;
    throw Exception('Find medical record by appointment failed: ${res.statusCode} ${res.body}');
  }
}


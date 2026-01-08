import 'dart:convert';
import 'package:http/http.dart' as http;
import '../app_config.dart';

class DoctorBrief {
  final int id;
  final String name;
  final String? specialty;
  final int? fee;
  final String? bank;
  final String? bankAccount;
  final String? city;
  final String? email;
  final String? avatar;

  // 🔥 NEW: cấu hình lịch làm việc theo hồ sơ
  final String? workStart;       // 'HH:mm'
  final String? workEnd;         // 'HH:mm'
  final int? slotIntervalMin;    // phút

  // 🔥 NEW: Thông tin bổ sung cho hồ sơ bác sĩ
  final String? bio;              // Mô tả ngắn
  final int? experienceYears;    // Số năm kinh nghiệm
  final String? qualifications;  // Bằng cấp, chứng chỉ

  // 🔥 NEW: Thống kê và đánh giá
  final double? averageRating;   // Rating trung bình (1-5)
  final int? totalReviews;        // Tổng số đánh giá
  final int? completedAppointments; // Số lượt khám đã hoàn thành

  DoctorBrief({
    required this.id,
    required this.name,
    this.specialty,
    this.fee,
    this.bank,
    this.bankAccount,
    this.city,
    this.email,
    this.avatar,
    this.workStart,
    this.workEnd,
    this.slotIntervalMin,
    this.bio,
    this.experienceYears,
    this.qualifications,
    this.averageRating,
    this.totalReviews,
    this.completedAppointments,
  });

  factory DoctorBrief.fromJson(Map<String, dynamic> j) {
    // Debug log to check API response
    print('[DoctorBrief.fromJson] $j');
    int _toInt(dynamic v) {
      if (v is int) return v;
      return int.tryParse(v?.toString() ?? '') ?? 0;
    }

    int? _toIntOrNull(dynamic v) {
      if (v == null) return null;
      if (v is int) return v;
      return int.tryParse(v.toString());
    }

    double? _toDoubleOrNull(dynamic v) {
      if (v == null) return null;
      if (v is double) return v;
      if (v is int) return v.toDouble();
      return double.tryParse(v.toString());
    }

    return DoctorBrief(
      id: _toInt(j['id'] ?? j['doctorId']),
      name: j['name'] ?? j['doctorName'] ?? 'Bác sĩ',
      specialty: j['specialty'] ?? j['doctorSpecialty'],
      fee: _toIntOrNull(j['fee'] ?? j['doctorFee']),
      bank: j['bank'] ?? j['doctorBank'],
      bankAccount: j['bankAccount'] ?? j['doctorBankAccount'],
      city: j['city'] ?? j['doctorCity'],
      email: j['email'],
      avatar: j['avatar'],

      // 🔥 map keys BE (camelCase); fallback nếu BE trả snake_case
      workStart: j['workStart'] ?? j['work_start'],
      workEnd: j['workEnd'] ?? j['work_end'],
      slotIntervalMin: _toIntOrNull(j['slotIntervalMin'] ?? j['slot_interval_min']),

      // 🔥 NEW: Thông tin bổ sung
      bio: j['bio'],
      experienceYears: _toIntOrNull(j['experienceYears'] ?? j['experience_years']),
      qualifications: j['qualifications'],

      // 🔥 NEW: Thống kê và đánh giá
      averageRating: _toDoubleOrNull(j['averageRating'] ?? j['average_rating']),
      totalReviews: _toIntOrNull(j['totalReviews'] ?? j['total_reviews']),
      completedAppointments: _toIntOrNull(j['completedAppointments'] ?? j['completed_appointments']),
    );
  }
}

class DoctorService {
  Future<List<DoctorBrief>> listDoctors({
    String? city,
    String? specialty,
    String? searchQuery,
    int? minFee,
    int? maxFee,
  }) async {
    final qp = Uri(queryParameters: {
      'role': 'doctor',
      if (city != null && city.isNotEmpty) 'city': city,
      if (specialty != null && specialty.isNotEmpty) 'specialty': specialty,
      if (searchQuery != null && searchQuery.isNotEmpty) 'q': searchQuery,
      if (minFee != null) 'minFee': minFee.toString(),
      if (maxFee != null) 'maxFee': maxFee.toString(),
    }).query;

    final base = await AppConfig.apiBase();
    final url = Uri.parse('$base/users${qp.isNotEmpty ? '?$qp' : ''}');
    final res = await http.get(url);
    print('[DoctorService.listDoctors] response: ${res.body}');
    if (res.statusCode == 200) {
      final decoded = jsonDecode(res.body);
      List<dynamic> doctorsList = [];
      if (decoded is Map && decoded['data'] is List) {
        doctorsList = decoded['data'] as List;
      } else if (decoded is List) {
        doctorsList = decoded;
      }
      
      // Lấy thêm stats cho mỗi bác sĩ
      final doctors = <DoctorBrief>[];
      for (final docJson in doctorsList) {
        try {
          final doctorId = (docJson['id'] ?? docJson['doctorId']).toString();
          final stats = await getDoctorStats(int.tryParse(doctorId) ?? 0);
          final merged = <String, dynamic>{...docJson as Map<String, dynamic>, ...stats};
          doctors.add(DoctorBrief.fromJson(merged));
        } catch (e) {
          // Nếu lỗi lấy stats, vẫn thêm bác sĩ với thông tin cơ bản
          doctors.add(DoctorBrief.fromJson(docJson as Map<String, dynamic>));
        }
      }
      return doctors;
    }
    throw Exception('listDoctors thất bại: ${res.statusCode} ${res.body}');
  }

  // Lấy thống kê bác sĩ (rating, số lượt khám)
  Future<Map<String, dynamic>> getDoctorStats(int doctorId) async {
    final base = await AppConfig.apiBase();
    try {
      final res = await http.get(Uri.parse('$base/users/$doctorId/doctor-stats'));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body) as Map<String, dynamic>;
        return {
          'averageRating': decoded['averageRating'],
          'totalReviews': decoded['totalReviews'],
          'completedAppointments': decoded['completedAppointments'],
        };
      }
    } catch (e) {
      print('[DoctorService.getDoctorStats] Error: $e');
    }
    return {
      'averageRating': null,
      'totalReviews': 0,
      'completedAppointments': 0,
    };
  }

  Future<DoctorBrief> getDoctor(int id) async {
    final base = await AppConfig.apiBase();
    final res = await http.get(Uri.parse('$base/users/$id'));
    if (res.statusCode == 200) {
      final decoded = jsonDecode(res.body);
      final doctorData = decoded is Map && decoded['data'] != null ? decoded['data'] : decoded;
      
      // Lấy thêm stats
      final stats = await getDoctorStats(id);
      final merged = <String, dynamic>{...doctorData as Map<String, dynamic>, ...stats};
      
      return DoctorBrief.fromJson(merged);
    }
    throw Exception('getDoctor failed: ${res.statusCode} ${res.body}');
  }

  // Lấy thông tin bác sĩ kèm stats (dùng cho public profile)
  Future<DoctorBrief> getDoctorWithStats(int id) async {
    final base = await AppConfig.apiBase();
    final res = await http.get(Uri.parse('$base/users/$id/doctor-stats'));
    if (res.statusCode == 200) {
      final decoded = jsonDecode(res.body) as Map<String, dynamic>;
      return DoctorBrief.fromJson(decoded);
    }
    throw Exception('getDoctorWithStats failed: ${res.statusCode} ${res.body}');
  }

  // 🔥 NEW: bổ sung các tham số mới
  Future<DoctorBrief> updateProfile({
    required int id,
    String? name,
    String? specialty,
    int? fee,
    String? bank,
    String? bankAccount,
    String? city,
    String? workStart,        // 'HH:mm'
    String? workEnd,          // 'HH:mm'
    int? slotIntervalMin,     // phút
    String? bio,              // Mô tả ngắn
    int? experienceYears,     // Số năm kinh nghiệm
    String? qualifications,   // Bằng cấp, chứng chỉ
  }) async {
    final base = await AppConfig.apiBase();
    final body = <String, dynamic>{
      if (name != null) 'name': name,
      if (specialty != null) 'specialty': specialty,
      if (fee != null) 'fee': fee,
      if (bank != null) 'bank': bank,
      if (bankAccount != null) 'bankAccount': bankAccount,
      if (city != null) 'city': city,
      if (workStart != null) 'workStart': workStart,
      if (workEnd != null) 'workEnd': workEnd,
      if (slotIntervalMin != null) 'slotIntervalMin': slotIntervalMin,
      if (bio != null) 'bio': bio,
      if (experienceYears != null) 'experienceYears': experienceYears,
      if (qualifications != null) 'qualifications': qualifications,
    };

    final res = await http.patch(
      Uri.parse('$base/users/$id/profile'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(body),
    );
    if (res.statusCode >= 200 && res.statusCode < 300) {
      final decoded = jsonDecode(res.body);
      return DoctorBrief.fromJson(decoded is Map && decoded['data'] != null ? decoded['data'] : decoded);
    }
    throw Exception('updateProfile failed: ${res.statusCode} ${res.body}');
  }
}

import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../app_config.dart';
import 'session_service.dart';

class DoctorTransactionDto {
  final int id;
  final DateTime date;
  final int amount;
  final String paymentStatus; // 'PAID' | 'PENDING' | 'REFUNDED'
  final String patientName;

  DoctorTransactionDto({
    required this.id,
    required this.date,
    required this.amount,
    required this.paymentStatus,
    required this.patientName,
  });

  factory DoctorTransactionDto.fromJson(Map<String, dynamic> j) {
    final rawDate = j['date'] ?? j['paidAt'] ?? j['appointmentTime'];
    return DoctorTransactionDto(
      id: (j['id'] ?? 0) as int,
      date: DateTime.parse(rawDate as String),
      amount: (j['amount'] ?? 0) as int,
      paymentStatus: (j['paymentStatus'] ?? j['status'] ?? 'PENDING').toString(),
      patientName: (j['patientName'] ?? j['patient'] ?? 'Bệnh nhân').toString(),
    );
  }
}

class DoctorEarningsDto {
  final int total;
  final int completedCount;
  final int pendingCount;
  final List<DoctorTransactionDto> transactions;

  DoctorEarningsDto({
    required this.total,
    required this.completedCount,
    required this.pendingCount,
    required this.transactions,
  });

  factory DoctorEarningsDto.fromJson(Map<String, dynamic> j) {
    final tx = (j['transactions'] as List? ?? [])
        .map((e) => DoctorTransactionDto.fromJson(e as Map<String, dynamic>))
        .toList();
    return DoctorEarningsDto(
      total: (j['total'] ?? j['totalMonth'] ?? 0) as int,
      completedCount: (j['completedCount'] ?? j['completed'] ?? 0) as int,
      pendingCount: (j['pendingCount'] ?? j['pending'] ?? 0) as int,
      transactions: tx,
    );
  }
}

class EarningsHttpError implements Exception {
  final Uri url;
  final int status;
  final String body;
  EarningsHttpError(this.url, this.status, this.body);
  @override
  String toString() => 'EarningsHttpError($status $url): $body';
}

class EarningsService {
  Future<DoctorEarningsDto> getDoctorEarnings({
    required int doctorId,
    required DateTime from,
    required DateTime to,
    String? token,
  }) async {
    final base = await AppConfig.apiBase();
    String d(DateTime x) =>
        '${x.year.toString().padLeft(4, '0')}-${x.month.toString().padLeft(2, '0')}-${x.day.toString().padLeft(2, '0')}';

    // Endpoint đúng: /earnings/doctor/:doctorId
    final url = Uri.parse('$base/earnings/doctor/$doctorId?from=${d(from)}&to=${d(to)}');

    // Lấy token từ SessionService
    token ??= SessionService.I.jwt;

    final headers = {
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };

    try {
      debugPrint('[EARNINGS] GET $url');
      final res = await http.get(url, headers: headers);
      debugPrint('[EARNINGS] <-- ${res.statusCode} ${res.reasonPhrase}');
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final data = json.decode(res.body) as Map<String, dynamic>;
        return DoctorEarningsDto.fromJson(data);
      } else {
        debugPrint('[EARNINGS] BODY: ${res.body}');
        throw EarningsHttpError(url, res.statusCode, res.body);
      }
    } catch (e) {
      debugPrint('[EARNINGS] EXCEPTION on $url: $e');
      if (e is EarningsHttpError) rethrow;
      throw EarningsHttpError(url, 0, e.toString());
    }
  }
}

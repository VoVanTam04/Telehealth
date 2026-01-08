import 'dart:convert';
import 'package:http/http.dart' as http;
import '../app_config.dart';

class DashboardStats {
  final TodayStats today;
  final PeriodStats thisWeek;
  final PeriodStats thisMonth;
  final PeriodStats total;
  final WaitingRoomStats waitingRoom;
  final AlertsStats alerts;

  DashboardStats({
    required this.today,
    required this.thisWeek,
    required this.thisMonth,
    required this.total,
    required this.waitingRoom,
    required this.alerts,
  });

  factory DashboardStats.fromJson(Map<String, dynamic> json) {
    return DashboardStats(
      today: TodayStats.fromJson(json['today']),
      thisWeek: PeriodStats.fromJson(json['thisWeek']),
      thisMonth: PeriodStats.fromJson(json['thisMonth']),
      total: PeriodStats.fromJson(json['total']),
      waitingRoom: WaitingRoomStats.fromJson(json['waitingRoom']),
      alerts: AlertsStats.fromJson(json['alerts']),
    );
  }
}

class TodayStats {
  final int appointments;
  final int revenue;

  TodayStats({required this.appointments, required this.revenue});

  factory TodayStats.fromJson(Map<String, dynamic> json) {
    return TodayStats(
      appointments: json['appointments'] ?? 0,
      revenue: json['revenue'] ?? 0,
    );
  }
}

class PeriodStats {
  final int appointments;
  final int revenue;

  PeriodStats({required this.appointments, required this.revenue});

  factory PeriodStats.fromJson(Map<String, dynamic> json) {
    return PeriodStats(
      appointments: json['appointments'] ?? 0,
      revenue: json['revenue'] ?? 0,
    );
  }
}

class WaitingRoomStats {
  final int checkedIn;
  final int unpaid;
  final int pending;

  WaitingRoomStats({
    required this.checkedIn,
    required this.unpaid,
    required this.pending,
  });

  factory WaitingRoomStats.fromJson(Map<String, dynamic> json) {
    return WaitingRoomStats(
      checkedIn: json['checkedIn'] ?? 0,
      unpaid: json['unpaid'] ?? 0,
      pending: json['pending'] ?? 0,
    );
  }
}

class AlertsStats {
  final int pendingApprovals;
  final int pendingPayments;
  final int upcomingIn30Min;

  AlertsStats({
    required this.pendingApprovals,
    required this.pendingPayments,
    required this.upcomingIn30Min,
  });

  factory AlertsStats.fromJson(Map<String, dynamic> json) {
    return AlertsStats(
      pendingApprovals: json['pendingApprovals'] ?? 0,
      pendingPayments: json['pendingPayments'] ?? 0,
      upcomingIn30Min: json['upcomingIn30Min'] ?? 0,
    );
  }
}

class RevenueDataPoint {
  final String date;
  final int revenue;
  final int appointments;

  RevenueDataPoint({
    required this.date,
    required this.revenue,
    required this.appointments,
  });

  factory RevenueDataPoint.fromJson(Map<String, dynamic> json) {
    return RevenueDataPoint(
      date: json['date'] ?? '',
      revenue: json['revenue'] ?? 0,
      appointments: json['appointments'] ?? 0,
    );
  }
}

class DashboardRevenue {
  final List<RevenueDataPoint> last7Days;
  final List<RevenueDataPoint> byWeek;
  final List<RevenueDataPoint> byMonth;

  DashboardRevenue({
    required this.last7Days,
    required this.byWeek,
    required this.byMonth,
  });

  factory DashboardRevenue.fromJson(Map<String, dynamic> json) {
    return DashboardRevenue(
      last7Days: (json['last7Days'] as List?)
              ?.map((e) => RevenueDataPoint.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      byWeek: (json['byWeek'] as List?)
              ?.map((e) => RevenueDataPoint.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      byMonth: (json['byMonth'] as List?)
              ?.map((e) => RevenueDataPoint.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }
}

class TodayScheduleItem {
  final int id;
  final DateTime appointmentTime;
  final String status;
  final String paymentStatus;
  final int? amount;
  final String? reason;
  final int? patientId;

  TodayScheduleItem({
    required this.id,
    required this.appointmentTime,
    required this.status,
    required this.paymentStatus,
    this.amount,
    this.reason,
    this.patientId,
  });

  factory TodayScheduleItem.fromJson(Map<String, dynamic> json) {
    return TodayScheduleItem(
      id: json['id'] ?? 0,
      appointmentTime: DateTime.parse(json['appointmentTime']),
      status: json['status'] ?? '',
      paymentStatus: json['paymentStatus'] ?? '',
      amount: json['amount'],
      reason: json['reason'],
      patientId: json['patientId'],
    );
  }
}

class DashboardService {
  Future<DashboardStats> getStats(int doctorId) async {
    final base = await AppConfig.apiBase();
    final url = Uri.parse('$base/users/$doctorId/dashboard/stats');

    final res = await http.get(url);

    if (res.statusCode == 200) {
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      return DashboardStats.fromJson(data);
    }
    throw Exception('Get dashboard stats failed: ${res.statusCode} ${res.body}');
  }

  Future<DashboardRevenue> getRevenue(int doctorId) async {
    final base = await AppConfig.apiBase();
    final url = Uri.parse('$base/users/$doctorId/dashboard/revenue');

    final res = await http.get(url);

    if (res.statusCode == 200) {
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      return DashboardRevenue.fromJson(data);
    }
    throw Exception('Get dashboard revenue failed: ${res.statusCode} ${res.body}');
  }

  Future<List<TodayScheduleItem>> getTodaySchedule(int doctorId) async {
    final base = await AppConfig.apiBase();
    final url = Uri.parse('$base/users/$doctorId/dashboard/today-schedule');

    final res = await http.get(url);

    if (res.statusCode == 200) {
      final data = jsonDecode(res.body) as List;
      return data
          .map((e) => TodayScheduleItem.fromJson(e as Map<String, dynamic>))
          .toList();
    }
    throw Exception('Get today schedule failed: ${res.statusCode} ${res.body}');
  }
}


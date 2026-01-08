import 'dart:convert';
import 'package:http/http.dart' as http;
import '../app_config.dart';
import 'session_service.dart';
import 'package:flutter/foundation.dart'; // Thêm dòng này
DateTime _parseTimestamp(String value) {
  try {
    // 1. Chuyển khoảng trống thành T cho đúng chuẩn ISO 8601
    String formatted = value.replaceFirst(' ', 'T');

    // 2. Xử lý phần nghìn giây (SQL Server datetime2 có 7 chữ số, Dart chỉ nhận tối đa 6)
    if (formatted.contains('.')) {
      final parts = formatted.split('.');
      String timePart = parts[1];
      
      // Tìm vị trí kết thúc của phần số (loại bỏ Z hoặc múi giờ nếu có)
      final firstNonDigit = timePart.indexOf(RegExp(r'[^0-9]'));
      if (firstNonDigit != -1) {
        String digits = timePart.substring(0, firstNonDigit);
        String suffix = timePart.substring(firstNonDigit);
        if (digits.length > 6) digits = digits.substring(0, 6);
        formatted = "${parts[0]}.$digits$suffix";
      } else {
        if (timePart.length > 6) timePart = timePart.substring(0, 6);
        formatted = "${parts[0]}.$timePart";
      }
    }

    // 3. Ép kiểu UTC nếu chuỗi chưa có ký hiệu múi giờ
    if (!formatted.endsWith('Z') && !formatted.contains('+')) {
      formatted += 'Z';
    }

    return DateTime.parse(formatted).toUtc(); 
  } catch (e) {
    debugPrint("Lỗi parse ngày: $e");
    return DateTime.now().toUtc();
  }
}
class AppNotification {
  final int id;
  final int userId;
  final String title;
  final String? body;
  final String? type;
  final Map<String, dynamic>? data;
  final bool isRead;
  final DateTime createdAt;
  final DateTime? readAt;

  AppNotification({
    required this.id,
    required this.userId,
    required this.title,
    this.body,
    this.type,
    this.data,
    required this.isRead,
    required this.createdAt,
    this.readAt,
  });

  factory AppNotification.fromJson(Map<String, dynamic> j) {
    Map<String, dynamic>? parsedData;
    if (j['data'] != null) {
      if (j['data'] is String) {
        try {
          parsedData = jsonDecode(j['data'] as String) as Map<String, dynamic>;
        } catch (_) {
          parsedData = null;
        }
      } else if (j['data'] is Map) {
        parsedData = j['data'] as Map<String, dynamic>;
      }
    }

    final createdAtStr = j['createdAt'] as String;
    final readAtStr = j['readAt'] as String?;

    return AppNotification(
      id: j['id'] as int,
      userId: j['userId'] as int,
      title: j['title'] as String,
      body: j['body'] as String?,
      type: j['type'] as String?,
      data: parsedData,
      isRead: (j['isRead'] as bool?) ?? false,
      // Sửa trong factory AppNotification.fromJson
createdAt: _parseTimestamp(createdAtStr).toLocal(),
readAt: readAtStr != null ? _parseTimestamp(readAtStr).toLocal() : null,
    );
  }
}

class NotificationService {
  Future<NotificationListResponse> getNotifications({int limit = 50, int offset = 0}) async {
    final base = await AppConfig.apiBase();
    final token = SessionService.I.jwt;
    
    final headers = {
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };

    final res = await http.get(
      Uri.parse('$base/notifications?limit=$limit&offset=$offset'),
      headers: headers,
    );

    if (res.statusCode == 200) {
      final decoded = jsonDecode(res.body) as Map<String, dynamic>;
      final notifications = (decoded['notifications'] as List)
          .map((n) => AppNotification.fromJson(n as Map<String, dynamic>))
          .toList();
      return NotificationListResponse(
        notifications: notifications,
        total: decoded['total'] as int,
        unreadCount: decoded['unreadCount'] as int,
      );
    }
    throw Exception('Get notifications failed: ${res.statusCode} ${res.body}');
  }

  Future<int> getUnreadCount() async {
    final base = await AppConfig.apiBase();
    final token = SessionService.I.jwt;
    
    final headers = {
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };

    final res = await http.get(
      Uri.parse('$base/notifications/unread-count'),
      headers: headers,
    );

    if (res.statusCode == 200) {
      final decoded = jsonDecode(res.body) as Map<String, dynamic>;
      return decoded['count'] as int;
    }
    throw Exception('Get unread count failed: ${res.statusCode} ${res.body}');
  }

  Future<void> markAsRead(int id) async {
    final base = await AppConfig.apiBase();
    final token = SessionService.I.jwt;
    
    final headers = {
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };

    final res = await http.patch(
      Uri.parse('$base/notifications/$id/read'),
      headers: headers,
    );

    if (res.statusCode != 200) {
      throw Exception('Mark as read failed: ${res.statusCode} ${res.body}');
    }
  }

  Future<void> markAllAsRead() async {
    final base = await AppConfig.apiBase();
    final token = SessionService.I.jwt;
    
    final headers = {
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };

    final res = await http.patch(
      Uri.parse('$base/notifications/read-all'),
      headers: headers,
    );

    if (res.statusCode != 200) {
      throw Exception('Mark all as read failed: ${res.statusCode} ${res.body}');
    }
  }
}

class NotificationListResponse {
  final List<AppNotification> notifications;
  final int total;
  final int unreadCount;

  NotificationListResponse({
    required this.notifications,
    required this.total,
    required this.unreadCount,
  });
}


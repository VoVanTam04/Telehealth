import 'dart:convert';
import 'package:http/http.dart' as http;
import '../app_config.dart';
import 'api_client.dart';
import 'session_service.dart';

class ChatMessage {
  final String role; // 'user' | 'assistant'
  final String message;
  final DateTime createdAt;
  final Map<String, dynamic>? metadata;

  ChatMessage({
    required this.role,
    required this.message,
    required this.createdAt,
    this.metadata,
  });

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    // Backend trả về ChatHistory entity với format:
    // { id, userId, sessionId, role, message, metadata (JSON string), createdAt }
    String? metadataStr = json['metadata'] as String?;
    Map<String, dynamic>? metadata;
    
    if (metadataStr != null && metadataStr.isNotEmpty) {
      try {
        // metadata có thể là JSON string hoặc đã là object
        if (metadataStr.startsWith('{')) {
          metadata = jsonDecode(metadataStr) as Map<String, dynamic>;
        } else {
          metadata = jsonDecode(metadataStr) as Map<String, dynamic>;
        }
      } catch (e) {
        // Nếu parse fail, để null
        print('Failed to parse metadata: $e');
      }
    }
    
    return ChatMessage(
      role: json['role'] as String,
      message: json['message'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
      metadata: metadata,
    );
  }
}

class RiskAssessment {
  final String riskLevel; // 'thấp' | 'trung bình' | 'cao'
  final double riskScore;
  final String suggestion;
  final String? specialty;
  final String? urgency;

  RiskAssessment({
    required this.riskLevel,
    required this.riskScore,
    required this.suggestion,
    this.specialty,
    this.urgency,
  });

  factory RiskAssessment.fromJson(Map<String, dynamic> json) {
    return RiskAssessment(
      riskLevel: json['riskLevel'] as String,
      riskScore: (json['riskScore'] as num).toDouble(),
      suggestion: json['suggestion'] as String,
      specialty: json['specialty'] as String?,
      urgency: json['urgency'] as String?,
    );
  }
}

class ChatMetadata {
  final List<String>? collectedSymptoms;
  final RiskAssessment? riskAssessment;

  ChatMetadata({
    this.collectedSymptoms,
    this.riskAssessment,
  });

  factory ChatMetadata.fromJson(Map<String, dynamic> json) {
    return ChatMetadata(
      collectedSymptoms: json['collectedSymptoms'] != null
          ? (json['collectedSymptoms'] as List).cast<String>()
          : null,
      riskAssessment: json['riskAssessment'] != null
          ? RiskAssessment.fromJson(json['riskAssessment'] as Map<String, dynamic>)
          : null,
    );
  }
}

class ChatResponse {
  final String message;
  final String sessionId;
  final bool shouldEvaluate;
  final ChatMetadata? metadata;

  ChatResponse({
    required this.message,
    required this.sessionId,
    required this.shouldEvaluate,
    this.metadata,
  });

  factory ChatResponse.fromJson(Map<String, dynamic> json) {
    return ChatResponse(
      message: json['message'] as String,
      sessionId: json['sessionId'] as String,
      shouldEvaluate: json['shouldEvaluate'] as bool? ?? false,
      metadata: json['metadata'] != null
          ? ChatMetadata.fromJson(json['metadata'] as Map<String, dynamic>)
          : null,
    );
  }
}

class ChatbotService {
  final ApiClient _apiClient;

  ChatbotService() : _apiClient = ApiClient(jwt: SessionService.I.jwt);

  /// Bắt đầu conversation mới
  Future<ChatResponse> startConversation({String? sessionId}) async {
    final base = await AppConfig.apiBase();
    final uri = Uri.parse('$base/chatbot/start${sessionId != null ? '?sessionId=$sessionId' : ''}');
    
    final response = await http.post(
      uri,
      headers: {
        'Content-Type': 'application/json',
        if (SessionService.I.jwt != null) 'Authorization': 'Bearer ${SessionService.I.jwt}',
      },
    );

    if (response.statusCode != 200) {
      throw Exception('Failed to start conversation: ${response.statusCode} ${response.body}');
    }

    return ChatResponse.fromJson(jsonDecode(response.body));
  }

  /// Gửi tin nhắn cho chatbot
  Future<ChatResponse> sendMessage({
    required String message,
    String? sessionId,
  }) async {
    final base = await AppConfig.apiBase();
    final uri = Uri.parse('$base/chatbot/chat');
    
    final response = await http.post(
      uri,
      headers: {
        'Content-Type': 'application/json',
        if (SessionService.I.jwt != null) 'Authorization': 'Bearer ${SessionService.I.jwt}',
      },
      body: jsonEncode({
        'message': message,
        if (sessionId != null) 'sessionId': sessionId,
      }),
    );

    if (response.statusCode != 200) {
      throw Exception('Failed to send message: ${response.statusCode} ${response.body}');
    }

    return ChatResponse.fromJson(jsonDecode(response.body));
  }

  /// Lấy lịch sử conversation
  Future<List<ChatMessage>> getHistory({
    required String sessionId,
    int limit = 50,
  }) async {
    final base = await AppConfig.apiBase();
    final uri = Uri.parse('$base/chatbot/history?sessionId=$sessionId&limit=$limit');
    
    final response = await http.get(
      uri,
      headers: {
        'Content-Type': 'application/json',
        if (SessionService.I.jwt != null) 'Authorization': 'Bearer ${SessionService.I.jwt}',
      },
    );

    if (response.statusCode != 200) {
      throw Exception('Failed to get history: ${response.statusCode} ${response.body}');
    }

    final List<dynamic> data = jsonDecode(response.body);
    return data.map((json) => ChatMessage.fromJson(json as Map<String, dynamic>)).toList();
  }

  /// Lấy danh sách sessions
  Future<List<Map<String, dynamic>>> getSessions() async {
    final base = await AppConfig.apiBase();
    final uri = Uri.parse('$base/chatbot/sessions');
    
    final response = await http.get(
      uri,
      headers: {
        'Content-Type': 'application/json',
        if (SessionService.I.jwt != null) 'Authorization': 'Bearer ${SessionService.I.jwt}',
      },
    );

    if (response.statusCode != 200) {
      throw Exception('Failed to get sessions: ${response.statusCode} ${response.body}');
    }

    final List<dynamic> data = jsonDecode(response.body);
    return data.cast<Map<String, dynamic>>();
  }

  /// Xóa một session
  Future<void> deleteSession(String sessionId) async {
    final base = await AppConfig.apiBase();
    final uri = Uri.parse('$base/chatbot/sessions/$sessionId');
    
    final response = await http.delete(
      uri,
      headers: {
        'Content-Type': 'application/json',
        if (SessionService.I.jwt != null) 'Authorization': 'Bearer ${SessionService.I.jwt}',
      },
    );

    if (response.statusCode != 200 && response.statusCode != 204) {
      throw Exception('Failed to delete session: ${response.statusCode} ${response.body}');
    }
  }

  /// Tạo appointment từ chatbot conversation
  Future<Map<String, dynamic>> createAppointmentFromChatbot({
    required String sessionId,
    int? doctorId,
    String? specialty,
    String? urgency,
    String? appointmentTime,
    String? note,
  }) async {
    final base = await AppConfig.apiBase();
    final uri = Uri.parse('$base/chatbot/create-appointment');
    
    final body = <String, dynamic>{
      'sessionId': sessionId,
    };
    if (doctorId != null) body['doctorId'] = doctorId;
    if (specialty != null) body['specialty'] = specialty;
    if (urgency != null) body['urgency'] = urgency;
    if (appointmentTime != null) body['appointmentTime'] = appointmentTime;
    if (note != null) body['note'] = note;
    
    final response = await http.post(
      uri,
      headers: {
        'Content-Type': 'application/json',
        if (SessionService.I.jwt != null) 'Authorization': 'Bearer ${SessionService.I.jwt}',
      },
      body: jsonEncode(body),
    );

    if (response.statusCode != 200) {
      throw Exception('Failed to create appointment: ${response.statusCode} ${response.body}');
    }

    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  /// Lấy danh sách bác sĩ gợi ý từ AI (theo specialty)
  Future<Map<String, dynamic>> suggestDoctors({
    String? specialty,
    String? sessionId,
  }) async {
    final base = await AppConfig.apiBase();
    final uri = Uri.parse('$base/chatbot/suggest-doctors').replace(queryParameters: {
      if (specialty != null) 'specialty': specialty,
      if (sessionId != null) 'sessionId': sessionId,
    });
    
    final response = await http.get(
      uri,
      headers: {
        'Content-Type': 'application/json',
        if (SessionService.I.jwt != null) 'Authorization': 'Bearer ${SessionService.I.jwt}',
      },
    );

    if (response.statusCode != 200) {
      throw Exception('Failed to get suggested doctors: ${response.statusCode} ${response.body}');
    }

    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  /// Kiểm tra bác sĩ có lịch trống không
  Future<Map<String, dynamic>> checkDoctorAvailability({
    required int doctorId,
    required String date, // YYYY-MM-DD
    String? time, // ISO string hoặc HH:mm
  }) async {
    final base = await AppConfig.apiBase();
    final uri = Uri.parse('$base/chatbot/check-doctor-availability').replace(queryParameters: {
      'doctorId': doctorId.toString(),
      'date': date,
      if (time != null) 'time': time,
    });
    
    final response = await http.get(
      uri,
      headers: {
        'Content-Type': 'application/json',
        if (SessionService.I.jwt != null) 'Authorization': 'Bearer ${SessionService.I.jwt}',
      },
    );

    if (response.statusCode != 200) {
      throw Exception('Failed to check doctor availability: ${response.statusCode} ${response.body}');
    }

    return jsonDecode(response.body) as Map<String, dynamic>;
  }
}


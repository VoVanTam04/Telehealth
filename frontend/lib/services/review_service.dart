import 'dart:convert';
import 'package:http/http.dart' as http;
import '../app_config.dart';
import 'session_service.dart';

class Review {
  final int id;
  final int? appointmentId;
  final int doctorId;
  final int patientId;
  final int rating; // 1-5
  final String? comment;
  final DateTime createdAt;
  final DateTime updatedAt;

  Review({
    required this.id,
    this.appointmentId,
    required this.doctorId,
    required this.patientId,
    required this.rating,
    this.comment,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Review.fromJson(Map<String, dynamic> j) {
    // Parse các field có thể là string hoặc int
    int parseId(dynamic value) {
      if (value is int) return value;
      if (value is String) return int.tryParse(value) ?? 0;
      return 0;
    }

    DateTime parseDate(dynamic value) {
      if (value is DateTime) return value.toLocal();
      if (value is String) {
        // Backend trả về UTC, cần convert về local timezone
        return DateTime.parse(value).toLocal();
      }
      return DateTime.now();
    }

    return Review(
      id: parseId(j['id']),
      appointmentId: j['appointmentId'] != null ? parseId(j['appointmentId']) : null,
      doctorId: parseId(j['doctorId']),
      patientId: parseId(j['patientId']),
      rating: parseId(j['rating']),
      comment: j['comment'] as String?,
      createdAt: parseDate(j['createdAt']),
      updatedAt: parseDate(j['updatedAt']),
    );
  }
}

class ReviewStats {
  final double averageRating;
  final int totalReviews;
  final Map<int, int> ratingDistribution; // {5: 10, 4: 5, ...}

  ReviewStats({
    required this.averageRating,
    required this.totalReviews,
    required this.ratingDistribution,
  });

  factory ReviewStats.fromJson(Map<String, dynamic> j) {
    // Parse ratingDistribution: keys có thể là string hoặc int
    final distRaw = j['ratingDistribution'] as Map? ?? {};
    final ratingDistribution = <int, int>{};
    distRaw.forEach((key, value) {
      final intKey = key is int ? key : int.tryParse(key.toString()) ?? 0;
      final intValue = value is int ? value : int.tryParse(value.toString()) ?? 0;
      if (intKey > 0) {
        ratingDistribution[intKey] = intValue;
      }
    });

    return ReviewStats(
      averageRating: (j['averageRating'] as num?)?.toDouble() ?? 0.0,
      totalReviews: (j['totalReviews'] as num?)?.toInt() ?? 0,
      ratingDistribution: ratingDistribution,
    );
  }
}

class ReviewService {
  Future<Review> createReview({
    required int doctorId,
    required int rating,
    String? comment,
    int? appointmentId,
  }) async {
    final base = await AppConfig.apiBase();
    final token = SessionService.I.jwt;
    
    final body = {
      'doctorId': doctorId,
      'rating': rating,
      if (comment != null && comment.isNotEmpty) 'comment': comment,
      if (appointmentId != null) 'appointmentId': appointmentId,
    };

    final headers = {
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };

    final res = await http.post(
      Uri.parse('$base/reviews'),
      headers: headers,
      body: jsonEncode(body),
    );

    if (res.statusCode >= 200 && res.statusCode < 300) {
      return Review.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
    }
    throw Exception('Create review failed: ${res.statusCode} ${res.body}');
  }

  Future<List<Review>> getDoctorReviews(int doctorId, {int limit = 10, int offset = 0}) async {
    final base = await AppConfig.apiBase();
    final url = Uri.parse('$base/reviews/doctor/$doctorId?limit=$limit&offset=$offset');
    print('[ReviewService] Getting reviews from: $url');
    final res = await http.get(url);

    print('[ReviewService] Response status: ${res.statusCode}');
    print('[ReviewService] Response body: ${res.body}');

    if (res.statusCode == 200) {
      final decoded = jsonDecode(res.body);
      // Backend trả về { reviews: [...], total: ... }
      if (decoded is Map<String, dynamic>) {
        final reviews = decoded['reviews'] as List? ?? [];
        return reviews.map((r) => Review.fromJson(r as Map<String, dynamic>)).toList();
      }
      // Nếu backend trả về array trực tiếp
      if (decoded is List) {
        return decoded.map((r) => Review.fromJson(r as Map<String, dynamic>)).toList();
      }
      return [];
    }
    throw Exception('Get reviews failed: ${res.statusCode} ${res.body}');
  }

  Future<ReviewStats> getDoctorRatingStats(int doctorId) async {
    final base = await AppConfig.apiBase();
    final url = Uri.parse('$base/reviews/doctor/$doctorId/stats');
    print('[ReviewService] Getting stats from: $url');
    final res = await http.get(url);

    print('[ReviewService] Stats response status: ${res.statusCode}');
    print('[ReviewService] Stats response body: ${res.body}');

    if (res.statusCode == 200) {
      final decoded = jsonDecode(res.body) as Map<String, dynamic>;
      return ReviewStats.fromJson(decoded);
    }
    throw Exception('Get rating stats failed: ${res.statusCode} ${res.body}');
  }

  Future<Review?> getPatientReview(int appointmentId) async {
    final base = await AppConfig.apiBase();
    final token = SessionService.I.jwt;
    
    final headers = {
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };

    final res = await http.get(
      Uri.parse('$base/reviews/appointment/$appointmentId'),
      headers: headers,
    );

    if (res.statusCode == 200) {
      final decoded = jsonDecode(res.body);
      if (decoded == null) return null;
      return Review.fromJson(decoded as Map<String, dynamic>);
    }
    if (res.statusCode == 404) return null;
    throw Exception('Get review failed: ${res.statusCode} ${res.body}');
  }
}

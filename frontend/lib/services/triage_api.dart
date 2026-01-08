import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/triage_result.dart';

class TriageApi {
  TriageApi(this.baseUrl);
  final String baseUrl;

  Future<TriageResult> infer({
    required int age,
    required String gender, // 'M'|'F'|'O'
    String? history,
    required String symptom,
    String? preferCity,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/triage/infer'),
      headers: {'Content-Type':'application/json'},
      body: jsonEncode({
        'age': age,
        'gender': gender,
        'history': history,
        'symptom': symptom,
        'preferCity': preferCity,
      }),
    );
    if (res.statusCode >= 200 && res.statusCode < 300) {
      return TriageResult.fromJson(jsonDecode(res.body));
    }
    throw Exception('Triage infer failed: ${res.statusCode} ${res.body}');
  }
}

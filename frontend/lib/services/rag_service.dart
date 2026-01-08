import 'dart:convert';
import 'package:http/http.dart' as http;

class RagService {
  final String baseUrl;
  final String? jwt;
  RagService({required this.baseUrl, this.jwt});

  Future<String> ask(String question) async {
    final uri = Uri.parse('$baseUrl/rag/ask');
    final headers = <String, String>{'Content-Type': 'application/json'};
    if (jwt != null && jwt!.isNotEmpty) headers['Authorization'] = 'Bearer $jwt';
    final res = await http.post(uri, headers: headers, body: jsonEncode({'question': question}));
    if (res.statusCode >= 200 && res.statusCode < 300) {
      final j = jsonDecode(res.body);
      return (j['text'] ?? '').toString();
    }
    throw Exception('RAG ask failed: ${res.statusCode} ${res.body}');
  }
}

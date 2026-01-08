  import 'dart:convert';
  import 'dart:io';
  import 'package:http/http.dart' as http;
  import '../app_config.dart';

  class ApiClient {
    final String? jwt;
    ApiClient({this.jwt});

    Future<http.Response> get(String path) async {
      final base = await AppConfig.apiBase();
      final uri = Uri.parse('$base$path');
      return http.get(
        uri,
        headers: {
          'Content-Type': 'application/json',
          if (jwt != null) 'Authorization': 'Bearer $jwt',
        },
      );
    }

    Future<http.Response> post(String path, {Map<String, dynamic>? body}) async {
      final base = await AppConfig.apiBase(); // http://...:3000
      final uri = Uri.parse('$base$path');
      return http.post(
        uri,
        headers: {
          'Content-Type': 'application/json',
          if (jwt != null) 'Authorization': 'Bearer $jwt',
        },
        body: jsonEncode(body ?? {}),
      );
    }

    Future<http.StreamedResponse> uploadFile(String path, File file, {String? filename}) async {
      final base = await AppConfig.apiBase();
      final uri = Uri.parse('$base$path');
      final req = http.MultipartRequest('POST', uri);
      if (jwt != null) req.headers['Authorization'] = 'Bearer $jwt';
      final stream = http.ByteStream(file.openRead());
      final length = await file.length();
      req.files.add(http.MultipartFile('file', stream, length, filename: filename ?? file.path.split('/').last));
      return req.send();
    }

    Future<http.Response> delete(String path) async {
      final base = await AppConfig.apiBase();
      final uri = Uri.parse('$base$path');
      return http.delete(
        uri,
        headers: {
          'Content-Type': 'application/json',
          if (jwt != null) 'Authorization': 'Bearer $jwt',
        },
      );
    }
  }

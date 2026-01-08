import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../app_config.dart';
import 'session_service.dart';

class MedicalRecordFileService {
  /// Upload một file tài liệu/xét nghiệm gắn với hồ sơ
  /// Trả về metadata từ server (recordId, file, attachments)
  static Future<Map<String, dynamic>> uploadFile({
    required int recordId,
    required File file,
  }) async {
    final base = await AppConfig.apiBase();
    final token = SessionService.I.jwt;

    final uri = Uri.parse('$base/medical-records/$recordId/files');
    final request = http.MultipartRequest('POST', uri)
      ..headers.addAll({
        if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      })
      ..files.add(await http.MultipartFile.fromPath('file', file.path));

    final response = await request.send();
    final respBody = await response.stream.bytesToString();

    if (response.statusCode == 200 || response.statusCode == 201) {
      return Map<String, dynamic>.from(
        jsonDecode(respBody) as Map<String, dynamic>,
      );
    }

    throw Exception(
      'Upload medical record file failed: ${response.statusCode} $respBody',
    );
  }
}




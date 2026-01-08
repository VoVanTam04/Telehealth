import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:device_info_plus/device_info_plus.dart';

class AppConfig {
  static const String _lanIp = '192.168.1.44';
  static const int _port = 3000;
  // ===== Optional: Cloudinary (để offload ảnh/tệp) =====
  // Điền thông tin project của bạn hoặc để trống để tắt
  static const String cloudinaryCloudName = 'dumpjqzhc'; // ví dụ: 'my-cloud'
  static const String cloudinaryUploadPreset = 'unsigned_preset_chat'; // ví dụ: 'unsigned_preset_chat'
  static const String cloudinaryFolder = 'telehealth/chat';

  static Future<bool> _isAndroidEmulator() async {
    final deviceInfo = DeviceInfoPlugin();
    final androidInfo = await deviceInfo.androidInfo;
    final model = (androidInfo.model ?? '').toLowerCase();
    return androidInfo.isPhysicalDevice == false ||
        model.contains('emulator') ||
        model.contains('sdk') ||
        model.contains('google_sdk');
  }

  /// Base URL cho HTTP API (có /api prefix)
  static Future<String> apiBase() async {
    String base = await _baseUrlWithoutPrefix();
    // Thêm /api prefix vì backend đã set global prefix
    return '$base/api';
  }

  /// Base URL cho Socket.IO (KHÔNG có /api prefix vì socket không đi qua HTTP router)
  static Future<String> socketBase() async {
    return await _baseUrlWithoutPrefix();
  }

  /// Base URL gốc (không có prefix)
  static Future<String> _baseUrlWithoutPrefix() async {
    if (kIsWeb) {
      return 'http://localhost:$_port';
    } else if (Platform.isAndroid) {
      final isEmu = await _isAndroidEmulator();
      // Máy ảo Android → 10.0.2.2 ; Máy thật → IP LAN
      return isEmu ? 'http://10.0.2.2:$_port' : 'http://$_lanIp:$_port';
    } else if (Platform.isIOS) {
      final info = await DeviceInfoPlugin().iosInfo;
      return (info.isPhysicalDevice == false)
          ? 'http://localhost:$_port'
          : 'http://$_lanIp:$_port';
    } else {
      return 'http://localhost:$_port';
    }
  }

  static Future<String> tokenEndpoint() async =>
      '${await apiBase()}/video/agora-token';

  /// Build avatar URL (static files không đi qua /api prefix)
  static Future<String> buildAvatarUrl(String? avatarPath) async {
    if (avatarPath == null || avatarPath.isEmpty) return '';
    if (avatarPath.startsWith('http')) return avatarPath;
    final base = await socketBase(); // Không có /api vì /uploads/ là static file
    return '$base${avatarPath.startsWith('/') ? avatarPath : '/$avatarPath'}';
  }

  // ===== Cloudinary helpers =====
  static bool get cloudinaryEnabled =>
      (cloudinaryCloudName.trim().isNotEmpty && cloudinaryUploadPreset.trim().isNotEmpty);

  static String cloudinaryUploadUrl() =>
      'https://api.cloudinary.com/v1_1/$cloudinaryCloudName/auto/upload';
}

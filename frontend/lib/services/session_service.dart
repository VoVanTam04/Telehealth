import 'dart:async';
import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../models/user_profile.dart';
import 'api_client.dart';

class SessionService {
  SessionService._();
  static final SessionService I = SessionService._();

  static const _kKeyJwt = 'sess.jwt';
  static const _kKeyUser = 'sess.user';
final _storage = const FlutterSecureStorage(
  aOptions: AndroidOptions(encryptedSharedPreferences: true),
  iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
);

  UserProfile? _user;
  String? jwt;
  
  // ValueNotifier để các màn hình có thể listen và tự động rebuild
  final ValueNotifier<UserProfile?> userNotifier = ValueNotifier<UserProfile?>(null);
  
  UserProfile? get user => _user;
  
  set user(UserProfile? value) {
    _user = value;
    userNotifier.value = value;
  }

  // 👇 giữ 1 subscription duy nhất để không bị nhân đôi listener
  StreamSubscription<String>? _fcmSub;

bool get isLoggedIn => user != null;


  /// Gọi ở main() trước runApp để nạp lại phiên đã lưu
  Future<void> bootstrap() async {
  try {
    jwt = await _storage.read(key: _kKeyJwt);
    final rawUser = await _storage.read(key: _kKeyUser);
    if (rawUser != null) {
      _user = UserProfile.fromJson(jsonDecode(rawUser) as Map<String, dynamic>);
      userNotifier.value = _user; // Update notifier
      if (jwt != null && jwt!.isNotEmpty) {
        await _registerFcmIfAny(); // chỉ đăng FCM khi có jwt
      }
    }
  } catch (_) {
    _user = null; jwt = null;
    userNotifier.value = null; // Update notifier
    await _cancelFcmSub();
  }
}


  /// Lưu phiên ngay sau login
  /// remember = true: ghi xuống SecureStorage để tự đăng nhập lần sau
  /// remember = false: chỉ giữ trong bộ nhớ, sẽ mất khi app bị kill
  Future<void> saveSession(UserProfile u, String j, { bool remember = true }) async {
    _user = u; jwt = j;
    userNotifier.value = u; // Update notifier
    if (remember) {
      await _storage.write(key: _kKeyJwt, value: j);
      await _storage.write(key: _kKeyUser, value: jsonEncode(u.toJson()));
    }
    if (jwt != null && jwt!.isNotEmpty) {
      await _registerFcmIfAny(); // sẽ tạo/cập nhật token + sub refresh
    }
  }

  /// Xoá phiên local (chỉ local). Dùng logout() nếu muốn gọi API xoá token server.
  Future<void> clearSession() async {
    _user = null; jwt = null;
    userNotifier.value = null; // Update notifier
    await _storage.delete(key: _kKeyJwt);
    await _storage.delete(key: _kKeyUser);
    await _cancelFcmSub();
    // ❗ Tuỳ nhu cầu:
    // Nếu app 1-máy-1-tài-khoản, có thể xóa luôn FCM token để khỏi nhận nhầm:
    // try { await FirebaseMessaging.instance.deleteToken(); } catch (_) {}
  }

  /// Tiện ích: logout chuẩn bài (gọi API xoá FCM token server rồi mới clear local)
  Future<void> logout() async {
    final uid = user?.id.toString();
    final tok = jwt;
    if (uid != null && tok != null && tok.isNotEmpty) {
      try {
        await ApiClient(jwt: tok).delete('/users/$uid/fcm-token');
      } catch (_) {}
    }
    await clearSession();
  }

  /// Cập nhật thông tin user trong session (sau khi update profile)
  /// Giúp các màn hình khác tự động cập nhật tên mới
  Future<void> updateUser(UserProfile newUser) async {
    user = newUser; // Setter sẽ tự động update userNotifier
    // Lưu lại vào SecureStorage để giữ khi app restart
    try {
      await _storage.write(key: _kKeyUser, value: jsonEncode(newUser.toJson()));
    } catch (_) {}
  }

  // ======= FCM token register/refresh =========

  Future<void> _registerFcmIfAny() async {
  if (!isLoggedIn) return;
  await _cancelFcmSub();
  try {
    final token = await FirebaseMessaging.instance.getToken();
    // Debug nhẹ để xác nhận token và POST thành công
    // ignore: avoid_print
    print('[FCM] device token: ${token ?? '(null)'}');
    if (token != null && token.isNotEmpty) {
      final resp = await ApiClient(jwt: jwt).post('/users/${user!.id}/fcm-token', body: {'token': token});
      // ignore: avoid_print
      print('[FCM] register token -> HTTP ${resp.statusCode}: ${resp.body}');
    }
    _fcmSub = FirebaseMessaging.instance.onTokenRefresh.listen((newToken) async {
      try {
        if (isLoggedIn && newToken.isNotEmpty) {
          final resp = await ApiClient(jwt: jwt).post('/users/${user!.id}/fcm-token', body: {'token': newToken});
          // ignore: avoid_print
          print('[FCM] refresh token -> HTTP ${resp.statusCode}: ${resp.body}');
        }
      } catch (_) {}
    });
  } catch (_) {}
}
  Future<void> _cancelFcmSub() async {
    try {
      await _fcmSub?.cancel();
    } catch (_) {}
    _fcmSub = null;
  }

  /// (Giữ API cũ cho code bạn đang dùng) — khuyên: chuyển dần sang I.logout() / I.saveSession()
  static Future<void> afterLoginRegisterFcmToken({
    required String userId,
    required String jwt,
  }) async {
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null && token.isNotEmpty) {
        await ApiClient(jwt: jwt).post('/users/$userId/fcm-token', body: {'token': token});
      }
      // ⚠️ Tránh double-listener: không subscribe vĩnh viễn ở static này nữa.
      // Để SessionService.I quản lý onTokenRefresh lifecycle.
    } catch (_) {}
  }

  static Future<void> onLogoutRemoveFcmToken({
    required String userId,
    required String jwt,
  }) async {
    try {
      await ApiClient(jwt: jwt).delete('/users/$userId/fcm-token');
    } catch (_) {}
  }
}

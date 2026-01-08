import 'package:firebase_core/firebase_core.dart';
import '../firebase_options.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

Future<FirebaseApp> ensureFirebaseInited() async {
  try {
    if (Firebase.apps.isEmpty) {
      // Web cần options do FlutterFire sinh ra
      if (kIsWeb) {
        return await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }
      // Android/iOS: ưu tiên auto init bằng google-services.json / GoogleService-Info.plist
      // để tránh lỗi khi firebase_options.dart còn placeholder TODO_*
      return await Firebase.initializeApp();
    } else {
      return Firebase.apps.first;
    }
  } on FirebaseException catch (e) {
    if (e.code == 'duplicate-app') {
      return Firebase.apps.first;
    }
    // Fallback: nếu auto-init thất bại thì thử với options
    return await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  }
}

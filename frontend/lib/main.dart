import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'core/firebase_bootstrap.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'screens/login_screen.dart';
import 'firebase_options.dart';

// ➕ dùng session thật: biết role, id, name… cho điều hướng/FCM
import 'services/session_service.dart';
import 'features/video/agora_call_page.dart';
import 'features/video/video_call_checkin_screen.dart';
import 'features/patient/patient_shell.dart';
import 'features/doctor/doctor_shell.dart';
import 'features/doctor/appointments/doctor_appointment_detail_screen.dart';
import 'features/patient/appointments/appointment_detail_from_id_screen.dart';
import 'screens/chat_screen.dart';
import 'features/reschedule/doctor_reschedule_proposal_dialog.dart';
import 'features/reschedule/doctor_patient_reschedule_dialog.dart';
import 'features/reschedule/patient_reschedule_proposal_dialog.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
final FlutterLocalNotificationsPlugin fln = FlutterLocalNotificationsPlugin();

const String kChannelId = 'telehealth_default';
const String kChannelName = 'Telehealth';
const String kChannelDesc = 'General notifications';

/// ============== Background FCM ==============
/// Android sẽ gọi hàm này ở 1 isolate khác => phải init Firebase
@pragma('vm:entry-point')
Future<void> _bgHandler(RemoteMessage message) async {
  await ensureFirebaseInited();
  
  // Hiển thị local notification khi app ở background/terminated
  // Để user thấy thông báo và có thể tap vào
  if (message.notification == null && message.data.isNotEmpty) {
    // Chỉ show local notification nếu payload data-only (khi system không tự show)
    const init = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(),
    );
    
    final flnBg = FlutterLocalNotificationsPlugin();
    await flnBg.initialize(init);
    
    const channel = AndroidNotificationChannel(
      kChannelId,
      kChannelName,
      description: kChannelDesc,
      importance: Importance.max,
    );
    
    await flnBg
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);
    
    // Hiển thị notification custom khi không có payload notification
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        kChannelId,
        kChannelName,
        channelDescription: kChannelDesc,
        importance: Importance.max,
        priority: Priority.high,
        icon: '@mipmap/ic_launcher',
      ),
      iOS: DarwinNotificationDetails(),
    );
    
    await flnBg.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      message.data['title'] ?? 'Thông báo',
      message.data['body'] ?? '',
      details,
      payload: message.data.isNotEmpty ? jsonEncode(message.data) : null,
    );
  }
}

/// ============== Local notifications ==============
Future<void> _initLocalNoti() async {
  const init = InitializationSettings(
    android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    iOS: DarwinInitializationSettings(),
  );

  await fln.initialize(
    init,
    onDidReceiveNotificationResponse: (resp) => _handleTap(resp.payload),
    onDidReceiveBackgroundNotificationResponse: _onLocalTapBg,
  );

  const channel = AndroidNotificationChannel(
    kChannelId,
    kChannelName,
    description: kChannelDesc,
    importance: Importance.max,
  );

  await fln
      .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>()
      ?.createNotificationChannel(channel);
}

@pragma('vm:entry-point')
void _onLocalTapBg(NotificationResponse resp) {
  _handleTap(resp.payload);
}

/// ============== Quyền thông báo (Android 13+ / iOS) ==============
Future<void> _requestNotiPermissions() async {
  if (Platform.isAndroid) {
    final plugin = fln
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    final granted = await plugin?.areNotificationsEnabled();
    if (granted == false) {
      await plugin?.requestNotificationsPermission();
    }
  } else if (Platform.isIOS) {
    await FirebaseMessaging.instance.requestPermission(
      alert: true,
      announcement: false,
      badge: true,
      carPlay: false,
      criticalAlert: false,
      provisional: false,
      sound: true,
    );
    await FirebaseMessaging.instance.setForegroundNotificationPresentationOptions(
      alert: true, badge: true, sound: true,
    );
  }
}

/// ============== Helpers ==============
void _showLocal(RemoteMessage msg) {
  final n = msg.notification;
  const details = NotificationDetails(
    android: AndroidNotificationDetails(
      kChannelId,
      kChannelName,
      channelDescription: kChannelDesc,
      importance: Importance.max,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
    ),
    iOS: DarwinNotificationDetails(),
  );

  fln.show(
    DateTime.now().millisecondsSinceEpoch ~/ 1000,
    n?.title ?? 'Thông báo',
    n?.body ?? '',
    details,
    payload: msg.data.isNotEmpty ? jsonEncode(msg.data) : null,
  );
}

/// 👉 Điều hướng khi user TAP vào thông báo (mọi trạng thái: foreground/background/terminated)
void _routeByMessage(RemoteMessage msg) {
  _routeByRawData(msg.data);
}

/// 👉 Điều hướng khi payload đến từ local-noti (_handleTap nhận String)
void _handleTap(String? payload) {
  if (payload == null || payload.isEmpty) return;
  try {
    final data = jsonDecode(payload) as Map<String, dynamic>;
    _routeByRawData(data);
  } catch (_) {}
}

/// 👉 Tất cả logic điều hướng gom vào đây cho gọn (dùng SessionService thật)
void _routeByRawData(Map<String, dynamic> data) {
  final ctx = navigatorKey.currentState?.context;
  if (ctx == null) return;

  final type = data['type'];
  // Điều hướng nhanh vào phòng video (chỉ khi chưa trong phòng)
  if (type == 'early_join') {
    final apptIdStr = data['appointmentId']?.toString() ?? '0';
    final apptId = int.tryParse(apptIdStr) ?? 0;
    if (apptId > 0) {
      // ✅ FIX: Kiểm tra xem có đang trong phòng video call không
      // Kiểm tra route hiện tại - nếu đang trong AgoraCallPage hoặc VideoCallCheckInScreen thì bỏ qua
      final currentRoute = ModalRoute.of(ctx);
      bool isInVideoCall = false;
      
      if (currentRoute != null) {
        // Kiểm tra route name hoặc arguments để xác định có đang trong phòng video call không
        final routeName = currentRoute.settings.name ?? '';
        final routeArgs = currentRoute.settings.arguments;
        
        // Nếu route name chứa 'AgoraCallPage' hoặc 'VideoCallCheckInScreen', có thể đang trong phòng
        // Hoặc nếu arguments có appointmentId trùng với appointmentId trong thông báo
        if (routeName.contains('AgoraCallPage') || routeName.contains('VideoCallCheckInScreen')) {
          isInVideoCall = true;
        } else if (routeArgs != null) {
          // Kiểm tra arguments nếu có
          try {
            final argsStr = routeArgs.toString();
            if (argsStr.contains('appointment:$apptId') || argsStr.contains('appointment: $apptId')) {
              isInVideoCall = true;
            }
          } catch (_) {}
        }
      }
      
      // ✅ FIX: Nếu đang trong phòng video call, không navigate nữa (tránh đẩy ra ngoài)
      if (isInVideoCall) {
        return; // Bỏ qua, không làm gì cả
      }

      final isDoctor = (SessionService.I.user?.role.toLowerCase() == 'doctor');
      final senderId = SessionService.I.user?.id.toString() ?? '';
      final senderName = SessionService.I.user?.name ?? '';

      Navigator.of(ctx).push(
        MaterialPageRoute(
          builder: (_) => VideoCallCheckInScreen(
            appointmentId: 'appointment:$apptId',
            isDoctor: isDoctor,
            chatRoomId: '$apptId',
            senderId: senderId,
            senderName: senderName,
          ),
        ),
      );
    }
  }

  // Lịch hẹn mới / cập nhật trạng thái -> mở chi tiết phiếu
  if (type == 'appointment_created' || type == 'appointment_status') {
    final apptIdStr = data['appointmentId']?.toString() ?? '0';
    final id = int.tryParse(apptIdStr) ?? 0;
    if (id > 0) {
      final isDoctor = (SessionService.I.user?.role.toLowerCase() == 'doctor');
      if (isDoctor) {
        // Bác sĩ: mở màn chi tiết theo id
        // ignore: use_build_context_synchronously
        Navigator.of(ctx).push(
          MaterialPageRoute(
            builder: (_) => DoctorAppointmentDetailScreen(appointmentId: id),
          ),
        );
      } else {
        // Bệnh nhân: mở quick detail theo id
        // ignore: use_build_context_synchronously
        Navigator.of(ctx).push(
          MaterialPageRoute(
            builder: (_) => AppointmentDetailFromIdScreen(appointmentId: id),
          ),
        );
      }
    }
  }

  if (type == 'chat_message') {
    final roomId = (data['roomId'] ?? '').toString();
    final fromUserIdStr = (data['senderId'] ?? '').toString();
    final fromUserId = int.tryParse(fromUserIdStr);
    if (roomId.isNotEmpty) {
      final senderId = SessionService.I.user?.id.toString() ?? '';
      final senderName = SessionService.I.user?.name ?? '';
      // ignore: use_build_context_synchronously
      Navigator.of(ctx).push(
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            roomId: roomId,
            senderId: senderId,
            senderName: senderName,
            toUserId: fromUserId, // reply cho người đã gửi
          ),
        ),
      );
    }
  }

  // ===== RESCHEDULE NOTIFICATIONS =====
  // BS nhận được đề xuất dời lịch sau khi hoàn thành
  if (type == 'reschedule_proposal') {
    // ignore: use_build_context_synchronously
    // Delay một chút để đảm bảo app đã sẵn sàng
    Future.delayed(const Duration(milliseconds: 500), () {
      final currentContext = navigatorKey.currentState?.context;
      if (currentContext != null) {
        // Kiểm tra xem đã có dialog đang mở chưa (tránh duplicate)
        final navigator = Navigator.of(currentContext);
        if (navigator.canPop() && navigator.context.findAncestorWidgetOfExactType<Dialog>() != null) {
          // Đã có dialog đang mở, không mở lại
          return;
        }
        
        showDialog(
          context: currentContext,
          barrierDismissible: true, // Cho phép tắt bằng cách tap outside
          builder: (_) => DoctorRescheduleProposalDialog(notificationData: data),
        );
      }
    });
  }

  // Bác sĩ nhận được đề xuất đổi lịch từ bệnh nhân
  if (type == 'patient_reschedule_request') {
    Future.delayed(const Duration(milliseconds: 500), () {
      final currentContext = navigatorKey.currentState?.context;
      if (currentContext != null) {
        final navigator = Navigator.of(currentContext);
        if (navigator.canPop() && navigator.context.findAncestorWidgetOfExactType<Dialog>() != null) {
          return;
        }
        showDialog(
          context: currentContext,
          barrierDismissible: true,
          builder: (_) => DoctorPatientRescheduleDialog(notificationData: data),
        );
      }
    });
  }

  // Bệnh nhân nhận được đề xuất dời lịch từ BS
  if (type == 'reschedule_proposed') {
    // ignore: use_build_context_synchronously
    // Delay để đảm bảo app đã sẵn sàng (đặc biệt khi mở từ terminated)
    Future.delayed(const Duration(milliseconds: 1000), () {
      // Thử nhiều lần nếu context chưa sẵn sàng
      void tryShowDialog(int attempts) {
        final currentContext = navigatorKey.currentState?.context;
        if (currentContext != null) {
          // Kiểm tra xem đã có dialog đang mở chưa (tránh duplicate)
          final navigator = Navigator.of(currentContext);
          if (navigator.canPop() && navigator.context.findAncestorWidgetOfExactType<Dialog>() != null) {
            // Đã có dialog đang mở, không mở lại
            return;
          }
          
          showDialog(
            context: currentContext,
            barrierDismissible: true, // Cho phép tắt bằng cách tap outside
            builder: (_) => PatientRescheduleProposalDialog(notificationData: data),
          );
        } else if (attempts < 5) {
          // Nếu context chưa sẵn sàng, thử lại sau 500ms
          Future.delayed(const Duration(milliseconds: 500), () {
            tryShowDialog(attempts + 1);
          });
        }
      }
      
      tryShowDialog(0);
    });
  }

  // Cả 2 bên nhận được thông báo dời lịch thành công
  if (type == 'reschedule_success') {
    final apptIdStr = data['appointmentId']?.toString() ?? '0';
    final id = int.tryParse(apptIdStr) ?? 0;
    if (id > 0) {
      final isDoctor = (SessionService.I.user?.role.toLowerCase() == 'doctor');
      if (isDoctor) {
        // BS chỉ cần biết là đổi lịch thành công, không auto nhảy sang màn chi tiết
        // ignore: use_build_context_synchronously
        ScaffoldMessenger.of(ctx).showSnackBar(
          const SnackBar(
            content: Text('Lịch khám đã được dời thành công.'),
            duration: Duration(seconds: 3),
          ),
        );
      } else {
        // Bệnh nhân vẫn được chuyển thẳng tới màn chi tiết để xem lịch mới
        // ignore: use_build_context_synchronously
        Navigator.of(ctx).push(
          MaterialPageRoute(
            builder: (_) => AppointmentDetailFromIdScreen(appointmentId: id),
          ),
        ).then((_) {
          // Sau khi quay lại từ chi tiết, có thể cần refresh danh sách
          // Nhưng không thể truy cập trực tiếp vào appointments_screen từ đây
          // Nên sẽ dựa vào didChangeDependencies hoặc realtime
        });
      }
    }
  }

  // BS nhận được thông báo bệnh nhân từ chối dời lịch
  if (type == 'reschedule_expired') {
    final apptIdStr = data['appointmentId']?.toString() ?? '0';
    final id = int.tryParse(apptIdStr) ?? 0;
    if (id > 0) {
      ScaffoldMessenger.of(ctx).showSnackBar(
        const SnackBar(
          content: Text('Đề xuất dời lịch đã hết hạn. Lịch khám giữ nguyên thời gian ban đầu.'),
          duration: Duration(seconds: 4),
        ),
      );
    }
  }

  if (type == 'reschedule_rejected') {
    final apptIdStr = data['appointmentId']?.toString() ?? '0';
    final id = int.tryParse(apptIdStr) ?? 0;
    if (id > 0) {
      // ignore: use_build_context_synchronously
      Navigator.of(ctx).push(
        MaterialPageRoute(
          builder: (_) => DoctorAppointmentDetailScreen(appointmentId: id),
        ),
      );
    }
  }
  // Thêm các case khác nếu cần (payment, triage, v.v.)
}

/// ============== main ==============
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('vi_VN', null);
  await ensureFirebaseInited();

  // 👇👇👇 DEBUG SECTION: KIỂM TRA CẤU HÌNH FIREBASE 👇👇👇
  try {
    final options = Firebase.app().options;
    print('------------------------------------------------');
    print('🔥 FIREBASE DEBUG INFO (CHECK CAREFULLY) 🔥');
    print('👉 Project ID: ${options.projectId}');
    print('👉 App ID: ${options.appId}');
    print('👉 Sender ID: ${options.messagingSenderId}');
    print('------------------------------------------------');
  } catch (e) {
    print('🔥 Error printing Firebase options: $e');
  }
  // 👆👆👆 END DEBUG SECTION 👆👆👆

  // ⬇️ GIỮ PHIÊN: nạp session trước khi runApp (không auto logout khi kill app)
  await SessionService.I.bootstrap();

  // Đăng ký background handler
  FirebaseMessaging.onBackgroundMessage(_bgHandler);

  runApp(const MyApp());

  // Init noti & listeners sau khung hình đầu
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    try {
      await _initLocalNoti();
      await _requestNotiPermissions();

      // App đang mở -> show local banner và xử lý routing
      FirebaseMessaging.onMessage.listen((m) {
        // Chỉ show local notification, không tự điều hướng
        if (m.notification != null) {
          _showLocal(m);
        }
      });

      // User TAP noti khi app đang nền
      FirebaseMessaging.onMessageOpenedApp.listen((m) {
        _routeByMessage(m);
      });

      // App launch từ trạng thái terminated do TAP noti
      final initial = await FirebaseMessaging.instance.getInitialMessage();
      if (initial != null) {
        _routeByMessage(initial);
      }
    } catch (e, s) {
      // ignore: avoid_print
      print('Init after frame error: $e\n$s');
    }
  });

  FlutterError.onError = (details) {
    FlutterError.presentError(details);
  };
}

/// ============== App ==============
class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) {
    // Nếu đã có phiên -> vào thẳng shell tương ứng; không thì về Login
    final sess = SessionService.I;
    Widget home = const LoginScreen();
    if (sess.isLoggedIn) {
      if (sess.user!.role.toLowerCase() == 'doctor') {
        home = DoctorShell(user: sess.user!);
      } else {
        home = PatientShell(user: sess.user!);
      }
    }

    return MaterialApp(
      navigatorKey: navigatorKey,
      title: 'Telehealth',
      debugShowCheckedModeBanner: false,
      localizationsDelegates: [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('vi', 'VN'),
        Locale('en', 'US'),
      ],
      locale: const Locale('vi', 'VN'),
      home: home,
    );
  }
}
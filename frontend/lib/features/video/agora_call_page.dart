import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:permission_handler/permission_handler.dart';
import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import '../../app_config.dart';
import 'package:telehealth/screens/chat_screen.dart';
import '../../services/appointment_service.dart';

/// Trang thực hiện cuộc gọi video bằng Agora.
/// - Channel đặt theo appointmentId để BS/BN gặp đúng nhau.
/// - Token lấy từ BE (NestJS) để bảo mật (không hard-code).
/// - Có thể bật/tắt mic/cam, xem remote, mở chat trong phiên gọi.
class AgoraCallPage extends StatefulWidget {
  /// Dùng làm tên kênh Agora. Ví dụ: "appointment:123"
  final String appointmentId;

  /// Vai trò người gọi (nếu cần phân quyền UI). Ở đây cả 2 đều publish.
  final bool isDoctor;

  /// Thông tin để mở chat trong phiên (Firebase Realtime DB)
  /// Thường phòng chat = id lịch hẹn (VD: "123" – chuỗi số thuần)
  final String chatRoomId;
  final String senderId;   // id của người hiện tại (BS/BN) dạng chuỗi
  final String senderName; // tên hiển thị trong chat

  /// Settings từ check-in screen (optional)
  final bool? initialCameraOn;
  final bool? initialMicOn;

  const AgoraCallPage({
    super.key,
    required this.appointmentId,
    this.isDoctor = false,
    required this.chatRoomId,
    required this.senderId,
    required this.senderName,
    this.initialCameraOn,
    this.initialMicOn,
  });

  @override
  State<AgoraCallPage> createState() => _AgoraCallPageState();
}

class _AgoraCallPageState extends State<AgoraCallPage> {
  RtcEngine? _engine;        // Giữ instance engine để quản lý vòng đời
  int? _remoteUid;           // UID của đối tác khi tham gia kênh
  bool _remoteVideoActive = false;
  bool _joined = false;      // Local đã join thành công
  late bool _micOn;          // Trạng thái mic (từ check-in hoặc mặc định)
  late bool _camOn;          // Trạng thái camera (từ check-in hoặc mặc định)
  String? _counterpartName;  // Tên đối phương (bác sĩ hoặc bệnh nhân)
  
  @override
  void initState() {
    super.initState();
    // Dùng settings từ check-in nếu có, không thì mặc định true
    _micOn = widget.initialMicOn ?? true;
    _camOn = widget.initialCameraOn ?? true;
    _fetchCounterpartName(); // Fetch tên đối phương
    _initAndJoin();          // Khởi tạo & join channel ngay khi vào trang
  }

  // Fetch tên đối phương từ appointment detail
  Future<void> _fetchCounterpartName() async {
    try {
      final apptMatch = RegExp(r'^appointment:(\d+)$').firstMatch(widget.appointmentId);
      final apptId = apptMatch != null ? int.parse(apptMatch.group(1)!) : null;
      if (apptId == null) return;

      if (widget.isDoctor) {
        // Bác sĩ: lấy tên bệnh nhân từ appointment detail
        final detail = await AppointmentService().getDetail(apptId);
        if (!mounted) return;
        setState(() {
          _counterpartName = detail?.patient?.name ?? 'Bệnh nhân';
        });
      } else {
        // Bệnh nhân: lấy tên bác sĩ từ appointment detail (giống như bác sĩ lấy tên bệnh nhân)
        try {
          final detail = await AppointmentService().getDetail(apptId);
          if (!mounted) return;
          setState(() {
            _counterpartName = detail?.doctor?.name ?? 'Bác sĩ';
          });
        } catch (_) {
          // Nếu không tìm thấy, dùng fallback
          if (mounted) {
            setState(() {
              _counterpartName = 'Bác sĩ';
            });
          }
        }
      }
    } catch (e) {
      print('[AgoraCallPage] Error fetching counterpart name: $e');
      // Fallback
      if (mounted) {
        setState(() {
          _counterpartName = widget.isDoctor ? 'Bệnh nhân' : 'Bác sĩ';
        });
      }
    }
  }

  /// Xin quyền Camera/Microphone trước khi tạo cuộc gọi.
  Future<bool> _ensurePermissions() async {
    final statuses = await [Permission.camera, Permission.microphone].request();
    final ok = statuses[Permission.camera]?.isGranted == true &&
        statuses[Permission.microphone]?.isGranted == true;

    if (!ok && statuses.values.any((s) => s.isPermanentlyDenied)) {
      await openAppSettings();
    }
    return ok;
  }

  /// Luồng E2E khi mở trang:
  /// 1) Xin quyền → 2) Lấy token từ BE → 3) Initialize engine
  /// 4) Đăng ký event → 5) enable video/audio → 6) join channel.
  Future<void> _initAndJoin() async {
    // 1) Quyền
    if (!await _ensurePermissions()) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cần cấp quyền Camera & Mic để gọi video.')),
      );
      return;
    }

    // 2) Tạo UID random cho session hiện tại
    final uid = Random().nextInt(1 << 30);

    // Channel đặt theo appointment để “match” giữa BS/BN
    final channel = widget.appointmentId;

    // Cả bác sĩ và bệnh nhân đều là publisher (vừa gửi vừa nhận)
    final role = widget.isDoctor ? 'publisher' : 'publisher';

    try {
      // 3) Gọi BE để lấy token + appId (BE ký bằng AGORA_APP_CERT, có TTL)
      final tokenUrl = await AppConfig.tokenEndpoint(); // ví dụ: /video/agora-token
      final uri = Uri.parse('$tokenUrl?channel=$channel&uid=$uid&role=$role');
      final resp = await http.get(uri).timeout(const Duration(seconds: 8));
if (resp.statusCode == 403) {
  final body = resp.body;
  String msg = 'Không thể vào phòng.';
  if (body.contains('OUTSIDE_JOIN_WINDOW')) {
    msg = 'Đã quá +10 phút sau giờ hẹn, phòng đã đóng.';
  } else if (body.contains('APPOINTMENT_NOT_CONFIRMED')) {
    msg = 'Lịch hẹn chưa được bác sĩ xác nhận.';
  }
  throw Exception(msg);
}
if (resp.statusCode != 200) {
  throw Exception('HTTP ${resp.statusCode} ${resp.reasonPhrase}');
}

      final data = json.decode(resp.body) as Map<String, dynamic>;
      final String appId = data['appId'] as String;
      final String token = data['token'] as String;

      // 4) Khởi tạo Agora engine với appId từ BE trả về
      final engine = createAgoraRtcEngine();
      await engine.initialize(RtcEngineContext(appId: appId));

      // 5) Đăng ký các callback để cập nhật UI theo trạng thái cuộc gọi
      engine.registerEventHandler(RtcEngineEventHandler(
  onJoinChannelSuccess: (RtcConnection _, int __) async {
    if (mounted) setState(() => _joined = true);

    // ✅ THÊM: báo BE biết là mình đã vào phòng
    try {
      // Chỉ báo khi CHƯA qua giờ hẹn (server sẽ tự lọc để chỉ nhắc khi trong T-10'..T0)
      final base = await AppConfig.apiBase();
      // appointmentId đang là "appointment:123" -> tách số
      final apptMatch = RegExp(r'^appointment:(\d+)$').firstMatch(widget.appointmentId);
      final apptId = apptMatch != null ? int.parse(apptMatch.group(1)!) : null;
      if (apptId != null) {
        await http.post(
          Uri.parse('$base/video/announce-join'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'appointmentId': apptId,
            'actor': widget.isDoctor ? 'doctor' : 'patient',
          }),
        );
      }
    } catch (_) {/* im lặng, không cần toast */}
  },
  onUserJoined: (RtcConnection connection, int remoteUid, int elapsed) {
    // ✅ FIX: Luôn set remoteUid khi có user join (không dùng ??=)
    print('[AgoraCallPage] onUserJoined: remoteUid=$remoteUid, channel=${connection.channelId}');
    if (mounted) {
      setState(() {
        _remoteUid = remoteUid; // Luôn set, không dùng ??=
        _remoteVideoActive = true;
      });
    }
  },
  onUserOffline: (RtcConnection _, int remoteUid, UserOfflineReasonType __) {
    print('[AgoraCallPage] onUserOffline: remoteUid=$remoteUid');
    if (_remoteUid == remoteUid && mounted) {
      setState(() {
        _remoteUid = null;
        _remoteVideoActive = false;
      });
    }
  },
  // ✅ THÊM: Callback khi remote video state thay đổi
  onUserInfoUpdated: (int remoteUid, UserInfo info) {
    print('[AgoraCallPage] onUserInfoUpdated: remoteUid=$remoteUid, uid=${info.uid}');
  },
  // ✅ FIX: Callback khi remote video stream state thay đổi
  onRemoteVideoStateChanged: (RtcConnection connection, int remoteUid, RemoteVideoState state, RemoteVideoStateReason reason, int elapsed) {
    print('[AgoraCallPage] onRemoteVideoStateChanged: remoteUid=$remoteUid, state=$state, reason=$reason');
    // Khi remote video bắt đầu, đảm bảo _remoteUid được set
    if (mounted) {
      if (state == RemoteVideoState.remoteVideoStateStarting ||
          state == RemoteVideoState.remoteVideoStateDecoding) {
        setState(() {
          _remoteUid = remoteUid;
          _remoteVideoActive = true;
        });
      } else if (state == RemoteVideoState.remoteVideoStateStopped ||
          state == RemoteVideoState.remoteVideoStateFailed ||
          state == RemoteVideoState.remoteVideoStateFrozen) {
        setState(() {
          _remoteVideoActive = false;
        });
      }
    }
  },
));


      // 6) Bật video/audio local
      await engine.enableVideo();
      await engine.enableAudio();

      // 7) Join channel với cấu hình publish ngay theo trạng thái hiện tại
      await engine.joinChannel(
        token: token,            // token động từ BE
        channelId: channel,      // ví dụ: appointment:123
        uid: uid,                // UID local (random)
        options: ChannelMediaOptions(
          clientRoleType: ClientRoleType.clientRoleBroadcaster,       // phát + nhận
          channelProfile: ChannelProfileType.channelProfileCommunication,
          publishCameraTrack: _camOn,                                 // publish theo UI
          publishMicrophoneTrack: _micOn,
          autoSubscribeAudio: true,  // ✅ FIX: Tự động subscribe audio
          autoSubscribeVideo: true,  // ✅ FIX: Tự động subscribe video
        ),
      );

      _engine = engine;  // Lưu lại để điều khiển sau này (toggle, leave, ...)

      // Đảm bảo publish camera track ngay sau khi join (đỡ phải toggle)
      if (_camOn) {
        await _setCamera(true);
      }
    } catch (e) {
      if (!mounted) return;
      _showCallError(e);
    }
  }

  String _formatCallErrorMessage(Object? error) {
    final detail = error?.toString() ?? '';
    if (detail.contains('Vui lòng thanh toán')) {
      return 'Vui lòng thanh toán trước khi tham gia cuộc gọi video. Kiểm tra phần Thanh toán trong chi tiết lịch hẹn.';
    }
    if (detail.contains('OUTSIDE_JOIN_WINDOW')) {
      return 'Đã quá 10 phút sau giờ hẹn, cuộc gọi đã đóng.';
    }
    if (detail.contains('APPOINTMENT_NOT_CONFIRMED')) {
      return 'Lịch hẹn chưa được bác sĩ xác nhận nên chưa thể vào phòng.';
    }
    return 'Không thể khởi tạo cuộc gọi. Vui lòng thử lại hoặc liên hệ hỗ trợ.';
  }

  void _showCallError(Object? error) {
    final msg = _formatCallErrorMessage(error);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  void dispose() {
    _leave(); // Dọn dẹp: leave channel & release engine
    super.dispose();
  }

  /// Rời kênh và giải phóng tài nguyên.
  /// Bắt buộc làm để tránh rò rỉ camera/mic và crash về sau.
  Future<void> _leave() async {
    try {
      if (_engine != null) {
        await _engine!.leaveChannel();
        await _engine!.release();
      }
    } catch (_) {}
  }

  /// Bật/tắt camera đúng thứ tự:
  /// - setState để UI phản ánh ngay
  /// - enableLocalVideo để cho phép camera
  /// - updateChannelMediaOptions để publish/unpublish track
  /// - muteLocalVideoStream để chắc chắn không gửi hình
  /// - start/stop preview cho user thấy
  Future<void> _setCamera(bool on) async {
    final engine = _engine;
    if (engine == null) return;

    setState(() => _camOn = on);

    await engine.enableLocalVideo(on);

    await engine.updateChannelMediaOptions(
      ChannelMediaOptions(publishCameraTrack: on),
    );

    await engine.muteLocalVideoStream(!on);

    if (on) {
      await engine.startPreview();
    } else {
      await engine.stopPreview();
    }
  }

  /// Bật/tắt micro:
  /// - setState cập nhật UI
  /// - updateChannelMediaOptions publish/unpublish
  /// - muteLocalAudioStream thêm lớp an toàn
  Future<void> _setMic(bool on) async {
    setState(() => _micOn = on);
    final engine = _engine;
    if (engine == null) return;

    await engine.updateChannelMediaOptions(
      ChannelMediaOptions(publishMicrophoneTrack: on),
    );

    await engine.muteLocalAudioStream(!on);
  }

  /// Mở Chat trong phiên bằng bottom sheet (giữ nguyên video phía sau).
  /// Chat dùng Firebase Realtime Database (roomId = id lịch hẹn).
  void _openInCallChat() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) {
        final cs = Theme.of(context).colorScheme;
        return DraggableScrollableSheet(
          initialChildSize: 0.9,
          minChildSize: 0.5,
          maxChildSize: 0.95,
          builder: (ctx, scrollController) {
            return SafeArea(
              top: false,
              child: Container(
                decoration: BoxDecoration(
                  color: cs.surface,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                  boxShadow: const [BoxShadow(blurRadius: 18, spreadRadius: 4, color: Colors.black26)],
                ),
                child: Column(
                  children: [
                    const SizedBox(height: 8),
                    // Thanh kéo
                    Container(
                      width: 44,
                      height: 5,
                      decoration: BoxDecoration(
                        color: cs.outlineVariant,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    const SizedBox(height: 8),
                    // Chat screen cắm trực tiếp vào
                    Expanded(
                      child: ChatScreen(
                        roomId: widget.chatRoomId,
                        senderId: widget.senderId,
                        senderName: widget.senderName,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    // Local view: nếu đã join & engine ok thì hiển thị preview (hoặc icon tắt cam)
    final localView = _joined && _engine != null
        ? (_camOn
            ? AgoraVideoView(
                controller: VideoViewController(
                  rtcEngine: _engine!,
                  // uid=0 để render preview local
                  canvas: const VideoCanvas(uid: 0),
                ),
              )
            : const Center(
                child: Icon(Icons.videocam_off, size: 36, color: Colors.white70),
              ))
        : const Center(child: CircularProgressIndicator());

    // Remote view: có _remoteUid thì render view của đối tác
    final remoteView = (_remoteUid != null && _engine != null)
        ? (_remoteVideoActive
            ? AgoraVideoView(
                controller: VideoViewController.remote(
                  rtcEngine: _engine!,
                  connection: RtcConnection(channelId: widget.appointmentId),
                  canvas: VideoCanvas(uid: _remoteUid),
                ),
              )
            : const Center(
                child: Icon(Icons.videocam_off, size: 64, color: Colors.white70),
              ))
        : const Center(child: Text('Đợi đối tác vào kênh...'));

    // Tên phòng: hiển thị tên đối phương nếu có, không thì dùng fallback
    final roomTitle = _counterpartName != null 
        ? 'Cuộc gọi với $_counterpartName'
        : (widget.isDoctor ? 'Cuộc gọi với bệnh nhân' : 'Cuộc gọi với bác sĩ');

    return Scaffold(
      appBar: AppBar(title: Text(roomTitle)),
      body: Column(
        children: [
          // Khu vực video
          Expanded(
            child: Stack(
              children: [
                // Remote full màn
                Positioned.fill(child: remoteView),

                // Local đặt trong khung nhỏ góc dưới
                Positioned(
                  right: 12,
                  bottom: 12,
                  width: 120,
                  height: 180,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Container(color: Colors.black, child: localView),
                  ),
                ),
              ],
            ),
          ),

          // Thanh điều khiển dưới cùng
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  // Bật/tắt micro
                  _roundBtn(
                    icon: _micOn ? Icons.mic : Icons.mic_off,
                    onTap: () async => _setMic(!_micOn),
                  ),

                  // Mở chat trong phiên
                  _roundBtn(
                    icon: Icons.chat_bubble_outline,
                    onTap: _openInCallChat,
                  ),

                  // Kết thúc cuộc gọi
                  _roundBtn(
                    bg: Colors.red,
                    icon: Icons.call_end,
                    onTap: () async {
                      await _leave();
                      if (mounted) Navigator.pop(context);
                    },
                  ),

                  // Bật/tắt camera
                  _roundBtn(
                    icon: _camOn ? Icons.videocam : Icons.videocam_off,
                    onTap: () async => _setCamera(!_camOn),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Nút tròn cho các action ở thanh điều khiển (mic/cam/chat/leave).
  Widget _roundBtn({required IconData icon, required VoidCallback onTap, Color? bg}) {
    return InkWell(
      onTap: onTap,
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          color: bg ?? Colors.black87,
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: Colors.white),
      ),
    );
  }
}

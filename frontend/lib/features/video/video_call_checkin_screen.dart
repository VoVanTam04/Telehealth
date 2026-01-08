import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:http/http.dart' as http;
import '../../app_config.dart';
import 'agora_call_page.dart';

/// Màn hình check-in trước khi vào phòng video call
/// - Test camera/mic với preview
/// - Cấu hình audio settings
/// - Consent form (đồng ý điều khoản)
/// - Sau khi check-in → navigate vào AgoraCallPage
class VideoCallCheckInScreen extends StatefulWidget {
  final String appointmentId;
  final bool isDoctor;
  final String chatRoomId;
  final String senderId;
  final String senderName;

  const VideoCallCheckInScreen({
    super.key,
    required this.appointmentId,
    required this.isDoctor,
    required this.chatRoomId,
    required this.senderId,
    required this.senderName,
  });

  @override
  State<VideoCallCheckInScreen> createState() => _VideoCallCheckInScreenState();
}

class _VideoCallCheckInScreenState extends State<VideoCallCheckInScreen> {
  RtcEngine? _previewEngine;
  bool _cameraOn = false;
  bool _micOn = true;
  bool _consentAccepted = false;
  bool _initializing = true;
  bool _permissionGranted = false;

  // Device lists - simplified (không enumerate, chỉ dùng default)
  List<String> _cameras = [];

  @override
  void initState() {
    super.initState();
    _initializePreview();
  }

  Future<void> _initializePreview() async {
    try {
      // 1. Request permissions
      final statuses = await [Permission.camera, Permission.microphone].request();
      final hasPermissions = statuses[Permission.camera]?.isGranted == true &&
          statuses[Permission.microphone]?.isGranted == true;

      if (!mounted) return;

      if (!hasPermissions) {
        if (statuses.values.any((s) => s.isPermanentlyDenied)) {
          await openAppSettings();
        }
        setState(() {
          _initializing = false;
          _permissionGranted = false;
        });
        return;
      }

      setState(() => _permissionGranted = true);

      // 2. Get appId from backend (cần để initialize engine)
      // Lưu ý: Chỉ lấy appId để preview, không join channel
      final tokenUrl = await AppConfig.tokenEndpoint();
      final uid = Random().nextInt(1 << 30);
      final channel = widget.appointmentId;
      final role = widget.isDoctor ? 'publisher' : 'publisher';
      final uri = Uri.parse('$tokenUrl?channel=$channel&uid=$uid&role=$role');
      
      final resp = await http.get(uri).timeout(const Duration(seconds: 8));
      if (resp.statusCode == 403) {
        // Nếu bị từ chối, vẫn cho phép preview (có thể là ngoài giờ window)
        // Nhưng sẽ không thể join sau này
        final body = resp.body;
        String msg = 'Không thể vào phòng.';
        if (body.contains('OUTSIDE_JOIN_WINDOW')) {
          msg = 'Đã quá +10 phút sau giờ hẹn, phòng đã đóng.';
        } else if (body.contains('APPOINTMENT_NOT_CONFIRMED')) {
          msg = 'Lịch hẹn chưa được bác sĩ xác nhận.';
        }
        else if (body.contains('Vui lòng thanh toán')) {
          msg =
              'Vui lòng thanh toán trước khi tham gia cuộc gọi video. Kiểm tra phần Thanh toán trong chi tiết lịch hẹn để hoàn tất.';
        }
        // Vẫn cho phép preview, nhưng sẽ hiển thị warning khi join
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg), duration: const Duration(seconds: 3)),
        );
        // Dùng appId mặc định hoặc từ config nếu có
        // Tạm thời throw để user biết có vấn đề
        throw Exception(msg);
      }
      
      if (resp.statusCode != 200) {
        throw Exception('Không lấy được cấu hình từ server: ${resp.statusCode}');
      }
      
      final data = json.decode(resp.body) as Map<String, dynamic>;
      final String appId = data['appId'] as String;

      // 3. Create engine for preview
      final engine = createAgoraRtcEngine();
      await engine.initialize(RtcEngineContext(appId: appId));

      // 3. Enable video/audio
      await engine.enableVideo();
      await engine.enableAudio();

      // 4. Simplified: Không enumerate devices (API không hỗ trợ trong version này)
      // Chỉ dùng default devices
      if (!mounted) return;

      setState(() {
        // Placeholder device names
        _cameras = ['Camera mặc định'];
      });

      // 5. Start preview với default camera
      await engine.startPreview();
      setState(() => _cameraOn = true);

      _previewEngine = engine;
    } catch (e) {
      debugPrint('[CheckIn] Error initializing: $e');
    } finally {
      if (mounted) {
        setState(() => _initializing = false);
      }
    }
  }

  Future<void> _toggleCamera() async {
    if (_previewEngine == null) return;

    setState(() => _cameraOn = !_cameraOn);

    if (_cameraOn) {
      await _previewEngine!.startPreview();
    } else {
      await _previewEngine!.stopPreview();
    }
  }

  Future<void> _toggleMic() async {
    setState(() => _micOn = !_micOn);
    // Preview không cần thực sự mute/unmute, chỉ để test UI
  }


  void _joinCall() {
    if (!_consentAccepted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng đồng ý với điều khoản trước khi tham gia'),
        ),
      );
      return;
    }

    // Cleanup preview engine
    _cleanupPreview();

    // Navigate to actual call page với settings từ check-in
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => AgoraCallPage(
          appointmentId: widget.appointmentId,
          isDoctor: widget.isDoctor,
          chatRoomId: widget.chatRoomId,
          senderId: widget.senderId,
          senderName: widget.senderName,
          // Truyền settings từ check-in screen
          initialCameraOn: _cameraOn,
          initialMicOn: _micOn,
        ),
      ),
    );
  }

  void _cleanupPreview() {
    _previewEngine?.stopPreview();
    _previewEngine?.release();
    _previewEngine = null;
  }

  @override
  void dispose() {
    _cleanupPreview();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: cs.surface,
      body: SafeArea(
        child: _initializing
            ? const Center(child: CircularProgressIndicator())
            : !_permissionGranted
                ? _buildPermissionDenied(cs)
                : Column(
                    children: [
                      // Camera Preview (nửa màn hình trên)
                      Expanded(
                        child: _buildCameraPreview(cs),
                      ),
                      // Controls và Settings (nửa màn hình dưới)
                      _buildControlsAndSettings(cs),
                    ],
                  ),
      ),
    );
  }

  Widget _buildPermissionDenied(ColorScheme cs) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.camera_alt_outlined, size: 64, color: cs.error),
            const SizedBox(height: 16),
            Text(
              'Cần cấp quyền Camera & Microphone',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Vui lòng cấp quyền trong Cài đặt để tiếp tục',
              textAlign: TextAlign.center,
              style: TextStyle(color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () async {
                await openAppSettings();
              },
              child: const Text('Mở Cài đặt'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCameraPreview(ColorScheme cs) {
    return Container(
      color: Colors.black,
      child: Stack(
        children: [
          // Camera preview or placeholder
          if (_cameraOn && _previewEngine != null)
            AgoraVideoView(
              controller: VideoViewController(
                rtcEngine: _previewEngine!,
                canvas: const VideoCanvas(uid: 0),
              ),
            )
          else
            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.videocam_off,
                    size: 64,
                    color: Colors.white70,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Camera của bạn đang tắt',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
            ),

        ],
      ),
    );
  }

  Widget _buildControlsAndSettings(ColorScheme cs) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cs.surface,
        border: Border(
          top: BorderSide(color: cs.outlineVariant, width: 1),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Camera và Mic controls
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              // Camera toggle
              Column(
                children: [
                  IconButton(
                    icon: Icon(
                      _cameraOn ? Icons.videocam : Icons.videocam_off,
                      size: 32,
                      color: _cameraOn ? cs.primary : cs.onSurfaceVariant,
                    ),
                    onPressed: () => _toggleCamera(),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Camera',
                    style: TextStyle(
                      fontSize: 12,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              // Mic toggle
              Column(
                children: [
                  IconButton(
                    icon: Icon(
                      _micOn ? Icons.mic : Icons.mic_off,
                      size: 32,
                      color: _micOn ? cs.primary : cs.onSurfaceVariant,
                    ),
                    onPressed: () => _toggleMic(),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Microphone',
                    style: TextStyle(
                      fontSize: 12,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          // Consent form
          _buildConsentForm(cs),
          const SizedBox(height: 16),
          // Action buttons
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                ),
                child: const Text('Hủy'),
              ),
              const SizedBox(width: 12),
              ElevatedButton(
                onPressed: _consentAccepted ? _joinCall : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: cs.primary,
                  foregroundColor: cs.onPrimary,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                ),
                child: const Text('Tham gia ngay'),
              ),
            ],
          ),
        ],
      ),
    );
  }


  Widget _buildConsentForm(ColorScheme cs) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cs.surfaceContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(
                value: _consentAccepted,
                onChanged: (v) => setState(() => _consentAccepted = v ?? false),
                activeColor: cs.primary,
              ),
              Expanded(
                child: Text(
                  'Tôi đồng ý với các điều khoản và quy định về bảo mật thông tin y tế. Tôi hiểu rằng cuộc gọi video có thể được ghi lại để phục vụ mục đích y tế.',
                  style: TextStyle(
                    fontSize: 13,
                    color: cs.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

}


import 'dart:async';
import 'package:flutter/material.dart';
import '../../services/appointment_service.dart';
import '../../services/session_service.dart';
import '../video/video_call_checkin_screen.dart';

class PatientRescheduleProposalDialog extends StatefulWidget {
  final Map<String, dynamic> notificationData;

  const PatientRescheduleProposalDialog({
    Key? key,
    required this.notificationData,
  }) : super(key: key);

  @override
  State<PatientRescheduleProposalDialog> createState() => _PatientRescheduleProposalDialogState();
}

class _PatientRescheduleProposalDialogState extends State<PatientRescheduleProposalDialog> {
  bool _isLoading = false;
  Timer? _countdownTimer;
  int _remainingSeconds = 300; // 5 phút = 300 giây
  bool _isExpired = false;

  @override
  void initState() {
    super.initState();
    _initCountdown();
  }

  void _initCountdown() {
    // Lấy expiresAt từ notification data
    final expiresAtStr = widget.notificationData['expiresAt']?.toString();
    if (expiresAtStr != null) {
      try {
        final expiresAt = DateTime.parse(expiresAtStr);
        final now = DateTime.now();
        final diff = expiresAt.difference(now).inSeconds;
        
        if (diff <= 0) {
          setState(() => _isExpired = true);
          return;
        }
        
        setState(() => _remainingSeconds = diff);
        
        // Cập nhật countdown mỗi giây
        _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
          if (!mounted) {
            timer.cancel();
            return;
          }
          
          setState(() {
            _remainingSeconds--;
            if (_remainingSeconds <= 0) {
              _isExpired = true;
              timer.cancel();
            }
          });
        });
      } catch (e) {
        // Nếu không parse được, dùng mặc định 5 phút
        _startDefaultCountdown();
      }
    } else {
      _startDefaultCountdown();
    }
  }

  void _startDefaultCountdown() {
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      
      setState(() {
        _remainingSeconds--;
        if (_remainingSeconds <= 0) {
          _isExpired = true;
          timer.cancel();
        }
      });
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  String _formatCountdown(int seconds) {
    final minutes = seconds ~/ 60;
    final secs = seconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  Future<void> _handleAccept() async {
    setState(() => _isLoading = true);

    try {
      final appointmentIdStr = widget.notificationData['appointmentId']?.toString() ?? '0';
      final appointmentId = int.tryParse(appointmentIdStr) ?? 0;
      
      if (appointmentId <= 0) {
        throw Exception('ID lịch hẹn không hợp lệ');
      }

      final proposedTimeStr = widget.notificationData['proposedTime']?.toString();
      if (proposedTimeStr == null) {
        throw Exception('Thời gian đề xuất không hợp lệ');
      }

      final newTime = DateTime.parse(proposedTimeStr);

      await AppointmentService().acceptReschedule(
        appointmentId: appointmentId,
        newTime: newTime,
      );

      if (!mounted) return;
      
      // Đóng dialog
      Navigator.of(context).pop(true);
      
      // Kiểm tra xem thời gian mới có sớm hơn hiện tại không (có thể vào sớm)
      final now = DateTime.now();
      final timeUntilNewTime = newTime.difference(now).inMinutes;
      
      // Nếu thời gian mới trong vòng 10 phút tới, hỏi có muốn vào sớm không
      if (timeUntilNewTime >= -10 && timeUntilNewTime <= 10) {
        final shouldJoinNow = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Vào phòng khám ngay?'),
            content: Text(
              'Bác sĩ đã sẵn sàng. Bạn có muốn vào phòng khám ngay bây giờ không?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Để sau'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Vào ngay'),
              ),
            ],
          ),
        );
        
        if (shouldJoinNow == true && mounted) {
          // Tự động mở video call
          final currentUser = SessionService.I.user;
          if (currentUser != null) {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => VideoCallCheckInScreen(
                  appointmentId: 'appointment:$appointmentId',
                  isDoctor: false,
                  chatRoomId: appointmentId.toString(),
                  senderId: currentUser.id.toString(),
                  senderName: currentUser.name ?? 'Bệnh nhân',
                ),
              ),
            );
          }
        }
      }
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đã đồng ý dời lịch thành công')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Lỗi: ${e.toString()}')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _handleReject() async {
    setState(() => _isLoading = true);

    try {
      final appointmentIdStr = widget.notificationData['appointmentId']?.toString() ?? '0';
      final appointmentId = int.tryParse(appointmentIdStr) ?? 0;
      
      if (appointmentId <= 0) {
        throw Exception('ID lịch hẹn không hợp lệ');
      }

      await AppointmentService().rejectReschedule(
        appointmentId: appointmentId,
        actor: 'patient',
      );

      if (mounted) {
        Navigator.of(context).pop(false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đã từ chối dời lịch')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Lỗi: ${e.toString()}')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final oldTime = widget.notificationData['oldTime']?.toString() ?? '';
    final newTime = widget.notificationData['newTime']?.toString() ?? '';

    return AlertDialog(
      title: Row(
        children: [
          const Expanded(child: Text('Đề xuất dời lịch khám')),
          if (!_isExpired)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: _remainingSeconds <= 60 
                    ? Colors.red.withOpacity(0.1)
                    : cs.primaryContainer,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: _remainingSeconds <= 60 
                      ? Colors.red
                      : cs.primary,
                  width: 1.5,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.timer,
                    size: 16,
                    color: _remainingSeconds <= 60 
                        ? Colors.red
                        : cs.primary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _formatCountdown(_remainingSeconds),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: _remainingSeconds <= 60 
                          ? Colors.red
                          : cs.primary,
                    ),
                  ),
                ],
              ),
            ),
          IconButton(
            onPressed: () => Navigator.of(context).pop(null),
            icon: Icon(Icons.close, color: cs.onSurfaceVariant),
            tooltip: 'Đóng',
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_isExpired)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.red.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.red, width: 1),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline, color: Colors.red, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Đề xuất đã hết hạn. Lịch khám giữ nguyên thời gian ban đầu.',
                      style: TextStyle(color: Colors.red.shade700),
                    ),
                  ),
                ],
              ),
            )
          else ...[
            const Text('Bác sĩ muốn dời lịch khám của bạn:'),
            const SizedBox(height: 16),
            if (oldTime.isNotEmpty && newTime.isNotEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF6F0FF),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildTimeLabel(
                      label: 'Thời gian cũ',
                      value: _formatDateTime(oldTime),
                      valueColor: cs.onSurface,
                    ),
                    const SizedBox(height: 8),
                    _buildTimeLabel(
                      label: 'Thời gian mới',
                      value: _formatDateTime(newTime),
                      valueColor: cs.primary,
                    ),
                  ],
                ),
              )
            else
              Text(
                widget.notificationData['proposedTime']?.toString() ?? 'Thời gian mới chưa được xác định',
              ),
            const SizedBox(height: 16),
            const Text('Bạn có đồng ý dời lịch không?'),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _isLoading || _isExpired ? null : _handleReject,
          child: const Text('Từ chối'),
        ),
        ElevatedButton(
          onPressed: _isLoading || _isExpired ? null : _handleAccept,
          child: _isLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Đồng ý'),
        ),
      ],
    );
  }

  Widget _buildTimeLabel({
    required String label,
    required String value,
    required Color valueColor,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$label:',
          style: TextStyle(
            color: valueColor.withOpacity(0.8),
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            color: valueColor,
            fontWeight: FontWeight.w700,
            fontSize: 14,
          ),
        ),
      ],
    );
  }

  String _formatDateTime(String? isoString) {
    if (isoString == null || isoString.isEmpty) return 'N/A';
    try {
      final dt = DateTime.parse(isoString).toLocal();
      final date = '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
      final time = '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
      return '$time • $date';
    } catch (_) {
      return isoString;
    }
  }
}


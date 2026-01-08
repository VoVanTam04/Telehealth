import 'dart:async';
import 'package:flutter/material.dart';
import '../../services/appointment_service.dart';

class DoctorPatientRescheduleDialog extends StatefulWidget {
  final Map<String, dynamic> notificationData;

  const DoctorPatientRescheduleDialog({
    Key? key,
    required this.notificationData,
  }) : super(key: key);

  @override
  State<DoctorPatientRescheduleDialog> createState() => _DoctorPatientRescheduleDialogState();
}

class _DoctorPatientRescheduleDialogState extends State<DoctorPatientRescheduleDialog> {
  bool _isLoading = false;
  Timer? _countdownTimer;
  int _remainingSeconds = 86400; // 24 giờ
  bool _isExpired = false;

  @override
  void initState() {
    super.initState();
    _initCountdown();
  }

  void _initCountdown() {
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
        // Nếu không parse được, dùng mặc định 24 giờ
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
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    final secs = seconds % 60;
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  String _formatDateTime(String? isoString) {
    if (isoString == null || isoString.isEmpty) return 'N/A';
    try {
      final dt = DateTime.parse(isoString).toLocal();
      final date = '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
      final time = '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
      return '$time • $date';
    } catch (e) {
      return isoString;
    }
  }

  Future<void> _handleAccept() async {
    setState(() => _isLoading = true);

    try {
      final appointmentIdStr = widget.notificationData['appointmentId']?.toString() ?? '0';
      final appointmentId = int.tryParse(appointmentIdStr) ?? 0;
      
      if (appointmentId <= 0) {
        throw Exception('ID lịch hẹn không hợp lệ');
      }

      final newTimeStr = widget.notificationData['newTime']?.toString() ?? widget.notificationData['proposedTime']?.toString();
      if (newTimeStr == null) {
        throw Exception('Thời gian mới không hợp lệ');
      }

      final newTime = DateTime.parse(newTimeStr);

      // Gọi API accept reschedule (sử dụng lại logic accept reschedule hiện có)
      await AppointmentService().acceptReschedule(
        appointmentId: appointmentId,
        newTime: newTime,
      );

      if (!mounted) return;
      
      Navigator.of(context).pop(true);
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đã chấp nhận đề xuất đổi lịch của bệnh nhân')),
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

      // Gọi API reject reschedule
      await AppointmentService().rejectReschedule(
        appointmentId: appointmentId,
        actor: 'doctor',
      );

      if (mounted) {
        Navigator.of(context).pop(false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đã từ chối đề xuất đổi lịch')),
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
    final newTime = widget.notificationData['newTime']?.toString() ?? widget.notificationData['proposedTime']?.toString() ?? '';

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          const Expanded(child: Text('Đề xuất đổi lịch từ bệnh nhân')),
          if (!_isExpired)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: _remainingSeconds <= 3600 
                    ? Colors.red.withOpacity(0.1)
                    : cs.primaryContainer,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: _remainingSeconds <= 3600 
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
                    color: _remainingSeconds <= 3600 
                        ? Colors.red
                        : cs.primary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _formatCountdown(_remainingSeconds),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: _remainingSeconds <= 3600 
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
            const Text('Bệnh nhân muốn đổi lịch khám:', style: TextStyle(height: 1.5)),
            const SizedBox(height: 16),
            if (oldTime.isNotEmpty && newTime.isNotEmpty)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: cs.surfaceVariant,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('Thời gian cũ: ', style: TextStyle(color: cs.onSurfaceVariant)),
                        Text(_formatDateTime(oldTime), style: const TextStyle(fontWeight: FontWeight.bold)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Text('Thời gian mới: ', style: TextStyle(color: cs.onSurfaceVariant)),
                        Text(_formatDateTime(newTime), style: TextStyle(fontWeight: FontWeight.bold, color: cs.primary)),
                      ],
                    ),
                  ],
                ),
              )
            else
              Text(
                widget.notificationData['proposedTime']?.toString() ?? 'Thời gian mới chưa được xác định',
              ),
            const SizedBox(height: 16),
            const Text('Bạn có đồng ý đổi lịch không?'),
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
}





import 'dart:async';
import 'package:flutter/material.dart';
import 'dart:convert';
import '../../services/appointment_service.dart';

class DoctorRescheduleProposalDialog extends StatefulWidget {
  final Map<String, dynamic> notificationData;

  const DoctorRescheduleProposalDialog({
    Key? key,
    required this.notificationData,
  }) : super(key: key);

  @override
  State<DoctorRescheduleProposalDialog> createState() => _DoctorRescheduleProposalDialogState();
}

class _DoctorRescheduleProposalDialogState extends State<DoctorRescheduleProposalDialog> {
  bool _isLoading = false;
  List<Map<String, dynamic>> _options = [];
  List<int> _selectedAppointmentIds = [];
  Timer? _countdownTimer;
  int _remainingSeconds = 300; // 5 phút
  bool _isExpired = false;

  @override
  void initState() {
    super.initState();
    _parseOptions();
    _initCountdown();
  }

  void _initCountdown() {
    // Tính thời gian hết hạn dựa trên thời gian đề xuất (5 phút sau khi bác sĩ hoàn thành)
    final realEndTimeStr = widget.notificationData['realEndTime']?.toString();
    if (realEndTimeStr != null) {
      try {
        final realEndTime = DateTime.parse(realEndTimeStr);
        final expiresAt = realEndTime.add(const Duration(minutes: 5));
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

  void _parseOptions() {
    try {
      // Backend gửi options dưới dạng JSON string trong data field
      final optionsData = widget.notificationData['options'];
      if (optionsData != null) {
        List<dynamic> options;
        if (optionsData is String) {
          options = jsonDecode(optionsData) as List;
        } else if (optionsData is List) {
          options = optionsData;
        } else {
          return;
        }
        
        setState(() {
          _options = options.map((e) => e as Map<String, dynamic>).toList();
          _selectedAppointmentIds = _options.map((opt) => opt['appointmentId'] as int).toList();
        });
      }
    } catch (e) {
      // Ignore parse error
    }
  }

  Future<void> _handleAccept() async {
    if (_selectedAppointmentIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vui lòng chọn ít nhất một lịch để dời')),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      // Lấy realEndTime từ notification hoặc dùng thời gian hiện tại
      final realEndTimeStr = widget.notificationData['realEndTime']?.toString();
      final realEndTime = realEndTimeStr != null 
          ? DateTime.parse(realEndTimeStr)
          : DateTime.now();

      await AppointmentService().doctorAcceptReschedule(
        appointmentIds: _selectedAppointmentIds,
        realEndTime: realEndTime,
      );

      if (mounted) {
        Navigator.of(context).pop(true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đã gửi đề xuất dời lịch cho bệnh nhân')),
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
    
    return AlertDialog(
      title: Row(
        children: [
          const Expanded(child: Text('Đề xuất dời lịch')),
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
      content: SizedBox(
        width: double.maxFinite,
        child: _options.isEmpty
            ? const Text('Không có lịch nào để dời')
            : _isExpired
                ? Container(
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
                            'Đề xuất đã hết hạn. Không thể gửi đề xuất dời lịch nữa.',
                            style: TextStyle(color: Colors.red.shade700),
                          ),
                        ),
                      ],
                    ),
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Bạn có muốn đề xuất dời các lịch sau lên sớm không?',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 16),
                  ..._options.map((opt) {
                    final apptId = opt['appointmentId'] as int;
                    final oldTime = opt['oldTime']?.toString() ?? '';
                    final newTime = opt['newTime']?.toString() ?? '';
                    final isSelected = _selectedAppointmentIds.contains(apptId);

                    return CheckboxListTile(
                      title: Text('Lịch #$apptId'),
                      subtitle: Text('$oldTime → $newTime'),
                      value: isSelected,
                      onChanged: (value) {
                        setState(() {
                          if (value == true) {
                            _selectedAppointmentIds.add(apptId);
                          } else {
                            _selectedAppointmentIds.remove(apptId);
                          }
                        });
                      },
                    );
                  }),
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: _isLoading ? null : () => Navigator.of(context).pop(false),
          child: const Text('Hủy'),
        ),
        ElevatedButton(
          onPressed: _isLoading || _options.isEmpty || _isExpired ? null : _handleAccept,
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


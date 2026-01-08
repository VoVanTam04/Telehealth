import 'package:flutter/material.dart';
import '../../services/notification_service.dart' show NotificationService, AppNotification;
import '../../services/session_service.dart';
import '../patient/appointments/appointment_detail_from_id_screen.dart';
import '../reschedule/patient_reschedule_proposal_dialog.dart';
import '../doctor/appointments/doctor_appointment_detail_screen.dart';
import '../reschedule/doctor_reschedule_proposal_dialog.dart';
import '../reschedule/doctor_patient_reschedule_dialog.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _service = NotificationService();
  List<AppNotification> _notifications = [];
  int _unreadCount = 0;
  bool _loading = true;
  bool _loadingMore = false;
  int _offset = 0;
  final int _limit = 20;
  bool _hasMore = true;

  @override
  void initState() {
    super.initState();
    _loadNotifications();
  }

  Future<void> _loadNotifications({bool refresh = false}) async {
    if (refresh) {
      setState(() {
        _offset = 0;
        _notifications.clear();
        _hasMore = true;
      });
    }

    if (_loadingMore) return;
    setState(() => _loadingMore = true);

    try {
      final response = await _service.getNotifications(limit: _limit, offset: _offset);
      if (!mounted) return;
      setState(() {
        _notifications.addAll(response.notifications);
        _unreadCount = response.unreadCount;
        _offset += response.notifications.length;
        _hasMore = response.notifications.length >= _limit;
        _loading = false;
        _loadingMore = false;
      });

    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Lỗi tải thông báo: $e')),
      );
      setState(() {
        _loading = false;
        _loadingMore = false;
      });
    }
  }

  Future<void> _markAsRead(AppNotification notif) async {
    if (notif.isRead) return;
    try {
      await _service.markAsRead(notif.id);
      if (!mounted) return;
      setState(() {
        final index = _notifications.indexWhere((n) => n.id == notif.id);
        if (index != -1) {
          _notifications[index] = AppNotification(
            id: notif.id,
            userId: notif.userId,
            title: notif.title,
            body: notif.body,
            type: notif.type,
            data: notif.data,
            isRead: true,
            createdAt: notif.createdAt,
            readAt: DateTime.now(),
          );
        }
        if (_unreadCount > 0) _unreadCount--;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Lỗi đánh dấu đã đọc: $e')),
      );
    }
  }

  Future<void> _markAllAsRead() async {
    try {
      await _service.markAllAsRead();
      if (!mounted) return;
      setState(() {
        _notifications = _notifications.map((n) => AppNotification(
          id: n.id,
          userId: n.userId,
          title: n.title,
          body: n.body,
          type: n.type,
          data: n.data,
          isRead: true,
          createdAt: n.createdAt,
          readAt: DateTime.now(),
        )).toList();
        _unreadCount = 0;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Lỗi đánh dấu tất cả đã đọc: $e')),
      );
    }
  }

  void _handleNotificationTap(AppNotification notif) async {
    final user = SessionService.I.user;
    final isDoctor = user?.role.toLowerCase() == 'doctor';

    // ===== XỬ LÝ CHO BỆNH NHÂN =====
    // reschedule_proposed - bệnh nhân nhận được đề xuất dời lịch
    if (!isDoctor && notif.type == 'reschedule_proposed' && notif.data != null) {
      if (!mounted) return;
      final result = await showDialog<bool?>(
        context: context,
        barrierDismissible: false,
        builder: (_) => PatientRescheduleProposalDialog(
          notificationData: notif.data!,
        ),
      );

      if (result != null) await _markAsRead(notif);
      return;
    }

    // ===== XỬ LÝ CHO BÁC SĨ =====
    // reschedule_proposal - bác sĩ nhận được đề xuất dời lịch sau khi hoàn thành
    if (isDoctor && notif.type == 'reschedule_proposal' && notif.data != null) {
      if (!mounted) return;
      final result = await showDialog<bool?>(
        context: context,
        barrierDismissible: false,
        builder: (_) => DoctorRescheduleProposalDialog(
          notificationData: notif.data!,
        ),
      );

      if (result != null) await _markAsRead(notif);
      return;
    }

    // patient_reschedule_request - bác sĩ nhận được đề xuất đổi lịch từ bệnh nhân
    if (isDoctor && notif.type == 'patient_reschedule_request' && notif.data != null) {
      if (!mounted) return;
      final result = await showDialog<bool?>(
        context: context,
        barrierDismissible: false,
        builder: (_) => DoctorPatientRescheduleDialog(
          notificationData: notif.data!,
        ),
      );

      if (result != null) await _markAsRead(notif);
      return;
    }

    // reschedule_success - cả 2 bên nhận được thông báo dời lịch thành công
    if (notif.type == 'reschedule_success' && notif.data != null) {
      await _markAsRead(notif);
      final appointmentIdStr = notif.data!['appointmentId'];
      if (appointmentIdStr != null) {
        final appointmentId = int.tryParse(appointmentIdStr.toString());
        if (appointmentId != null && mounted) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => isDoctor
                  ? DoctorAppointmentDetailScreen(appointmentId: appointmentId)
                  : AppointmentDetailFromIdScreen(appointmentId: appointmentId),
            ),
          );
          return;
        }
      }
    }

    // reschedule_rejected - bác sĩ nhận được thông báo bệnh nhân từ chối
    if (isDoctor && notif.type == 'reschedule_rejected' && notif.data != null) {
      await _markAsRead(notif);
      final appointmentIdStr = notif.data!['appointmentId'];
      if (appointmentIdStr != null) {
        final appointmentId = int.tryParse(appointmentIdStr.toString());
        if (appointmentId != null && mounted) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => DoctorAppointmentDetailScreen(appointmentId: appointmentId),
            ),
          );
          return;
        }
      }
    }

    // reschedule_rejected - bệnh nhân nhận được thông báo bác sĩ từ chối
    if (!isDoctor && notif.type == 'reschedule_rejected' && notif.data != null) {
      await _markAsRead(notif);
      final appointmentIdStr = notif.data!['appointmentId'];
      if (appointmentIdStr != null) {
        final appointmentId = int.tryParse(appointmentIdStr.toString());
        if (appointmentId != null && mounted) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => AppointmentDetailFromIdScreen(appointmentId: appointmentId),
            ),
          );
          return;
        }
      }
    }

    // Navigation dựa trên type (appointment_status, early_join, ...)
    await _markAsRead(notif);
    if ((notif.type == 'appointment_status' || notif.type == 'early_join') && notif.data != null) {
      final appointmentIdStr = notif.data!['appointmentId'];
      if (appointmentIdStr != null) {
        final appointmentId = int.tryParse(appointmentIdStr.toString());
        if (appointmentId != null && mounted) {
          if (isDoctor) {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => DoctorAppointmentDetailScreen(appointmentId: appointmentId),
              ),
            );
          } else {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => AppointmentDetailFromIdScreen(appointmentId: appointmentId),
              ),
            );
          }
          return;
        }
      }
    }
    // Các type khác có thể xử lý sau
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Thông báo'),
        centerTitle: true,
        actions: [
          if (_unreadCount > 0)
            TextButton.icon(
              onPressed: _markAllAsRead,
              icon: const Icon(Icons.done_all, size: 18),
              label: const Text('Đọc tất cả'),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _notifications.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.notifications_none_rounded, size: 64, color: cs.onSurfaceVariant),
                      const SizedBox(height: 16),
                      Text(
                        'Chưa có thông báo',
                        style: TextStyle(
                          fontSize: 18,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: () => _loadNotifications(refresh: true),
                  child: ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: _notifications.length + (_hasMore ? 1 : 0),
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      if (index == _notifications.length) {
                        if (_hasMore && !_loadingMore) {
                          _loadNotifications();
                          return const Center(
                            child: Padding(
                              padding: EdgeInsets.all(16),
                              child: CircularProgressIndicator(),
                            ),
                          );
                        }
                        return const SizedBox.shrink();
                      }

                      final notif = _notifications[index];
                      return _buildNotificationTile(notif, cs);
                    },
                  ),
                ),
    );
  }

  Widget _buildNotificationTile(AppNotification notif, ColorScheme cs) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _handleNotificationTap(notif),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Icon với dấu đỏ nếu chưa đọc
              Stack(
                clipBehavior: Clip.none,
                children: [
                  CircleAvatar(
                    backgroundColor: notif.isRead
                        ? cs.surfaceContainerHighest
                        : cs.primaryContainer,
                    child: Icon(
                      _getNotificationIcon(notif.type),
                      color: notif.isRead
                          ? cs.onSurfaceVariant
                          : cs.onPrimaryContainer,
                      size: 20,
                    ),
                  ),
                  if (!notif.isRead)
                    Positioned(
                      right: -2,
                      top: -2,
                      child: Container(
                        width: 12,
                        height: 12,
                        decoration: const BoxDecoration(
                          color: Colors.red,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            notif.title,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: notif.isRead ? FontWeight.w500 : FontWeight.w700,
                              color: cs.onSurface,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    if (notif.body != null && notif.body!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        notif.body!,
                        style: TextStyle(
                          fontSize: 13,
                          color: cs.onSurfaceVariant,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      _formatDate(notif.createdAt),
                      style: TextStyle(
                        fontSize: 11,
                        color: cs.onSurfaceVariant.withOpacity(0.7),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _getNotificationIcon(String? type) {
    switch (type) {
      case 'appointment_status':
        return Icons.event_note_rounded;
      case 'early_join':
        return Icons.video_call_rounded;
      case 'message':
        return Icons.message_rounded;
      case 'reschedule_proposed':
      case 'reschedule_proposal':
      case 'patient_reschedule_request':
        return Icons.schedule_rounded;
      case 'reschedule_success':
        return Icons.check_circle_rounded;
      case 'reschedule_expired':
        return Icons.schedule_outlined;
      case 'reschedule_rejected':
        return Icons.cancel_rounded;
      default:
        return Icons.notifications_rounded;
    }
  }

  String _formatDate(DateTime date) {
    final localDate = date.toLocal();
    final now = DateTime.now();
    final diff = now.difference(localDate);

    if (diff.isNegative || diff.inSeconds < 60) {
      return 'Vừa xong';
    }

    if (diff.inDays == 0) {
      if (diff.inHours == 0) {
        return '${diff.inMinutes} phút trước';
      }
      final minutesRemainder = diff.inMinutes % 60;
      final minutePart = minutesRemainder > 0 ? ' ${minutesRemainder} phút' : '';
      return '${diff.inHours} giờ$minutePart trước';
    } else if (diff.inDays < 7) {
      return '${diff.inDays} ngày trước';
    } else {
      return '${localDate.day.toString().padLeft(2, '0')}/${localDate.month.toString().padLeft(2, '0')}/${localDate.year}';
    }
  }
}

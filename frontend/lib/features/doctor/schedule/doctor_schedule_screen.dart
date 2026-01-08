import 'package:flutter/material.dart';

import '../../../models/user_profile.dart';
import '../../../models/appointment.dart';
import '../../../services/appointment_service.dart';
import '../../../services/session_service.dart';
import '../../../services/notification_service.dart';

import '../../video/agora_call_page.dart';
import '../../video/video_call_checkin_screen.dart';
import 'package:telehealth/screens/chat_screen.dart';
import '../../notes/notes_screen.dart';
import '../../../services/realtime_service.dart';
import '../../../app_config.dart';
import '../../../features/reschedule/doctor_reschedule_proposal_dialog.dart';
import '../medical_records/create_medical_record_dialog.dart';
import '../../../services/medical_record_service.dart';
import '../history/doctor_history_screen.dart';
import '../post_consultation/post_consultation_form_screen.dart';
import '../appointments/doctor_appointment_detail_screen.dart';

class DoctorScheduleScreen extends StatefulWidget {
  final UserProfile user;
  const DoctorScheduleScreen({super.key, required this.user});

  @override
  State<DoctorScheduleScreen> createState() => _DoctorScheduleScreenState();
}

class _DoctorScheduleScreenState extends State<DoctorScheduleScreen> {
  final List<_DoctorAppt> _items = <_DoctorAppt>[];
  bool _loading = true;
  String _filter = 'ALL';
  RealtimeService? _rt;

  // Lấy user từ SessionService để tự động cập nhật khi profile thay đổi
  UserProfile get _currentUser => SessionService.I.user ?? widget.user;
  int get _doctorId => int.tryParse(_currentUser.id.toString()) ?? 0;

  @override
  void initState() {
    super.initState();
    _initRealtime();
    _load();
  }

  /// Kiểm tra và hiển thị notification về reschedule proposal
  Future<void> _checkRescheduleNotification(BuildContext context) async {
    try {
      // Đợi một chút để backend kịp lưu notification vào DB
      await Future.delayed(const Duration(milliseconds: 1000));
      
      final notificationService = NotificationService();
      final response = await notificationService.getNotifications(limit: 5, offset: 0);
      
      // Tìm notification reschedule_proposal chưa đọc
      final rescheduleNotif = response.notifications.firstWhere(
        (n) => n.type == 'reschedule_proposal' && !n.isRead,
        orElse: () => throw StateError('No reschedule notification found'),
      );
      
      if (rescheduleNotif.data != null && context.mounted) {
        // Hiển thị dialog
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => DoctorRescheduleProposalDialog(
            notificationData: rescheduleNotif.data!,
          ),
        ).then((accepted) {
          // Nếu BS đồng ý, đánh dấu notification đã đọc
          if (accepted == true) {
            notificationService.markAsRead(rescheduleNotif.id);
          }
        });
      }
    } catch (e) {
      // Không có notification hoặc đã xử lý rồi - không cần làm gì
      // ignore: avoid_print
      // print('No reschedule notification found: $e');
    }
  }

  Future<void> _initRealtime() async {
    final base = await AppConfig.socketBase();
    _rt = RealtimeService(baseUrl: base);
    _rt!.connect();
    _rt!.joinDoctorRoom(_doctorId);

    void reload() {
      if (mounted) _load();
    }

    _rt!.onAppointmentCreated((_) => reload());

    _rt!.onPaymentUpdated((payload) {
      try {
        final id = (payload['id'] ?? '').toString();
        if (id.isEmpty) return;
        final i = _items.indexWhere((x) => x.appt.id == id);
        if (i >= 0) {
          final paymentStatus = (payload['paymentStatus'] ?? '').toString();
          final paymentRef = payload['paymentRef']?.toString();
          setState(() {
            final updatedAppt = _items[i].appt.copyWith(
              paymentStatus: paymentStatus.isEmpty ? _items[i].appt.paymentStatus : paymentStatus,
              paymentRef: (paymentRef?.isEmpty ?? true) ? _items[i].appt.paymentRef : paymentRef,
            );
            _items[i] = _items[i].copyWith(appt: updatedAppt);
          });
        }
      } catch (_) {}
    });

    _rt!.onStatusUpdated((payload) {
      try {
        final id = (payload['id'] ?? '').toString();
        final status = (payload['status'] ?? '').toString();
        if (id.isEmpty || status.isEmpty) return;
        final i = _items.indexWhere((x) => x.appt.id == id);
        if (i >= 0) {
          setState(() {
            final updatedAppt = _items[i].appt.copyWith(status: status);
            _items[i] = _items[i].copyWith(status: status, appt: updatedAppt);
          });
        }
      } catch (_) {}
    });
  }

  @override
  void dispose() {
    _rt?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await AppointmentService().listMine(role: 'doctor', userId: _doctorId);
      if (!mounted) return;
      _items
        ..clear()
        ..addAll(list.map((a) => _DoctorAppt(appt: a, patientName: 'Bệnh nhân', status: a.status)));
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Không tải được lịch: $e')));
    } finally {
      if (context.mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    // Dùng ValueListenableBuilder để tự động rebuild khi user thay đổi
    return ValueListenableBuilder<UserProfile?>(
      valueListenable: SessionService.I.userNotifier,
      builder: (context, sessionUser, _) {
        final currentUser = sessionUser ?? widget.user;
    // Loại bỏ COMPLETED và CANCELLED khỏi danh sách lịch khám
    final list = _items.where((e) {
      // Luôn loại bỏ COMPLETED và CANCELLED (chuyển sang lịch sử)
      if (e.status == 'COMPLETED' || e.status == 'CANCELLED') return false;
      
      switch (_filter) {
        case 'UPCOMING':
          return e.status == 'PENDING' || e.status == 'CONFIRMED';
        case 'UNPAID':
          return e.appt.paymentStatus != 'PAID';
        default:
          return true;
      }
    }).toList()
      ..sort((a, b) => a.appt.time.compareTo(b.appt.time));

    return Scaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(
        title: const Text(
          'Lịch khám',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 24),
        ),
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 1,
        actions: [
          IconButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => DoctorHistoryScreen(user: currentUser),
                ),
              );
            },
            icon: const Icon(Icons.history_rounded),
            tooltip: 'Lịch sử khám',
          ),
          IconButton(
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Tải lại',
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(strokeWidth: 3))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _DoctorHeader(name: currentUser.name, specialty: 'Bác sĩ'),
                const SizedBox(height: 16),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _chip('ALL', 'Tất cả', Icons.grid_view_rounded),
                      const SizedBox(width: 8),
                      _chip('UPCOMING', 'Sắp tới', Icons.upcoming_rounded),
                      const SizedBox(width: 8),
                      _chip('UNPAID', 'Chưa TT', Icons.payment_rounded),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (list.isEmpty)
                  _empty(cs)
                else
                  ...list.map((e) => _ApptCard(
                        item: e,
                        onUpdate: (u) {
                          final i = _items.indexWhere((x) => x.appt.id == u.appt.id);
                          if (i >= 0) setState(() => _items[i] = u);
                        },
                        onComplete: () async {
                          try {
                            final intId = int.tryParse(e.appt.id) ?? -1;
                            if (intId <= 0) {
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('ID cuộc hẹn không hợp lệ')));
                              return;
                            }

                            // Hiện Post-Consultation Form trước
                            if (!context.mounted) return;
                            final formResult = await Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => PostConsultationFormScreen(
                                  appointment: e.appt,
                                ),
                                fullscreenDialog: true,
                              ),
                            );

                            // Sau khi đóng form (đã complete appointment trong form)
                            if (!context.mounted) return;
                            setState(() {
                              final i = _items.indexWhere((x) => x.appt.id == e.appt.id);
                              if (i >= 0) {
                                _items[i] = _items[i].copyWith(status: 'COMPLETED');
                              }
                            });
                            
                            // Kiểm tra notification mới về reschedule proposal
                            _checkRescheduleNotification(context);
                          } catch (err) {
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context)
                                .showSnackBar(SnackBar(content: Text('Cập nhật thất bại: $err')));
                          }
                        },
                      )),
                const SizedBox(height: 80),
              ],
            ),
        );
      },
    );
  }

  Widget _chip(String key, String label, IconData icon) {
    final cs = Theme.of(context).colorScheme;
    final selected = _filter == key;
    return Container(
      decoration: BoxDecoration(
        gradient: selected
            ? LinearGradient(
                colors: [cs.primary, cs.secondary],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
            : null,
        color: selected ? null : cs.surfaceContainerHighest.withOpacity(0.5),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: selected ? Colors.transparent : cs.outlineVariant.withOpacity(0.3),
          width: 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => setState(() => _filter = key),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 18,
                  color: selected ? Colors.white : cs.onSurface,
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                    color: selected ? Colors.white : cs.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _empty(ColorScheme cs) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: cs.primaryContainer.withOpacity(0.3),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.event_busy_rounded,
                  size: 64,
                  color: cs.primary,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Chưa có lịch khám',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: cs.onSurface,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Không có lịch hẹn nào phù hợp với bộ lọc',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: cs.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      );
}

class _DoctorHeader extends StatelessWidget {
  final String name;
  final String specialty;
  const _DoctorHeader({required this.name, required this.specialty});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [cs.primaryContainer, cs.secondaryContainer],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: cs.primary.withOpacity(0.1),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cs.surface.withOpacity(0.9),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(
              Icons.medical_information_rounded,
              color: cs.primary,
              size: 28,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 17,
                    color: cs.onSurface,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  specialty,
                  style: TextStyle(
                    color: cs.onSurfaceVariant,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DoctorAppt {
  final Appointment appt;
  final String patientName;
  final String status;
  const _DoctorAppt({required this.appt, required this.patientName, required this.status});

  _DoctorAppt copyWith({Appointment? appt, String? patientName, String? status}) => _DoctorAppt(
      appt: appt ?? this.appt, patientName: patientName ?? this.patientName, status: status ?? this.status);
}

class _ApptCard extends StatelessWidget {
  final _DoctorAppt item;
  final void Function(_DoctorAppt updated) onUpdate;
  final VoidCallback onComplete;
  const _ApptCard({required this.item, required this.onUpdate, required this.onComplete});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final a = item.appt;
    final paid = a.paymentStatus == 'PAID';
    final isCompleted = item.status == 'COMPLETED';
    final isConfirmed = item.status == 'CONFIRMED';
    final isPending = item.status == 'PENDING';
    final isCancelled = item.status == 'CANCELLED';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withOpacity(0.3),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: cs.outlineVariant.withOpacity(0.3),
          width: 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () {
            // Cho phép click vào card để xem chi tiết (cho cả PENDING và CONFIRMED)
            final intId = int.tryParse(a.id) ?? -1;
            if (intId > 0) {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => DoctorAppointmentDetailScreen(
                    appointmentId: intId,
                  ),
                ),
              ).then((_) {
                // Reload sau khi quay lại từ chi tiết (có thể đã approve/reject)
                onUpdate(item);
              });
            }
          },
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [cs.secondaryContainer, cs.tertiaryContainer],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Center(
                    child: Text(
                      _initial(a.doctor.name),
                      style: TextStyle(
                        color: cs.onSecondaryContainer,
                        fontWeight: FontWeight.w700,
                        fontSize: 18,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Bệnh nhân',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Icon(Icons.access_time_rounded, size: 14, color: cs.onSurfaceVariant),
                          const SizedBox(width: 4),
                          Text(
                            '${a.time.day.toString().padLeft(2, '0')}/'
                            '${a.time.month.toString().padLeft(2, '0')}/'
                            '${a.time.year} '
                            '${a.time.hour.toString().padLeft(2, '0')}:${a.time.minute.toString().padLeft(2, '0')}',
                            style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                _statusPill(paid, cs),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: isCompleted
                    ? Colors.green.withOpacity(0.1)
                    : isCancelled
                        ? Colors.red.withOpacity(0.08)
                        : isConfirmed
                            ? Colors.blue.withOpacity(0.1)
                            : cs.primaryContainer.withOpacity(0.5),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isCompleted
                      ? Colors.green.withOpacity(0.3)
                      : isCancelled
                          ? Colors.red.withOpacity(0.3)
                          : isConfirmed
                              ? Colors.blue.withOpacity(0.3)
                              : cs.primary.withOpacity(0.3),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isCompleted
                        ? Icons.verified_rounded
                        : isCancelled
                            ? Icons.cancel_rounded
                            : isConfirmed
                                ? Icons.check_circle_rounded
                                : Icons.timelapse_rounded,
                    size: 18,
                    color: isCompleted
                        ? Colors.green
                        : isCancelled
                            ? Colors.red
                            : isConfirmed
                                ? Colors.blue
                                : cs.primary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    isCompleted
                        ? 'ĐÃ HOÀN THÀNH'
                        : isCancelled
                            ? 'ĐÃ HỦY'
                            : isConfirmed
                                ? 'ĐÃ XÁC NHẬN'
                                : isPending
                                    ? 'CHỜ XÁC NHẬN'
                                    : item.status,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: isCompleted
                          ? Colors.green
                          : isCancelled
                              ? Colors.red
                              : isConfirmed
                                  ? Colors.blue
                                  : cs.primary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                // Nút xem chi tiết (cho PENDING và CONFIRMED)
                if (isPending || isConfirmed)
                  _actionButton(
                    context,
                    icon: Icons.info_outline_rounded,
                    label: 'Chi tiết',
                    onPressed: () {
                      final intId = int.tryParse(a.id) ?? -1;
                      if (intId > 0) {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => DoctorAppointmentDetailScreen(
                              appointmentId: intId,
                            ),
                          ),
                        ).then((_) {
                          // Reload sau khi quay lại từ chi tiết
                          onUpdate(item);
                        });
                      }
                    },
                  ),
                _actionButton(
                  context,
                  icon: Icons.videocam_rounded,
                  label: 'Bắt đầu khám',
                  isPrimary: true,
                  isDisabled: isCompleted || isCancelled,
                  onPressed: (isCompleted || isCancelled)
                      ? null
                      : () {
                          final chatRoomId = item.appt.id;
                          final senderId = item.appt.doctor.id.toString();
                          final senderName = item.appt.doctor.name;
                          Navigator.of(context).push(MaterialPageRoute(
                            builder: (_) => VideoCallCheckInScreen(
                              appointmentId: 'appointment:${item.appt.id}',
                              isDoctor: true,
                              chatRoomId: chatRoomId,
                              senderId: senderId,
                              senderName: senderName,
                            ),
                          ));
                        },
                ),
                if (isConfirmed && !isCancelled)
                  _actionButton(
                    context,
                    icon: Icons.chat_rounded,
                    label: 'Nhắn tin',
                    onPressed: () {
                      final doctorId = item.appt.doctor.id;
                      final doctorName = item.appt.doctor.name;
                      Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => ChatScreen(
                          roomId: item.appt.id,
                          senderId: doctorId.toString(),
                          senderName: doctorName,
                        ),
                      ));
                    },
                  ),
                if (isCompleted)
                  _actionButton(
                    context,
                    icon: Icons.medical_information_rounded,
                    label: 'Tạo hồ sơ',
                    isPrimary: true,
                    onPressed: () async {
                      final intId = int.tryParse(a.id) ?? -1;
                      if (intId <= 0) {
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('ID cuộc hẹn không hợp lệ')),
                        );
                        return;
                      }
                      
                      // Kiểm tra xem đã có hồ sơ chưa
                      try {
                        final recordService = MedicalRecordService();
                        final patientId = int.tryParse(a.patientId ?? '') ?? 0;
                        if (patientId > 0) {
                          final records = await recordService.getPatientRecords(
                            patientId: patientId,
                            page: 1,
                            limit: 100,
                          );
                          // Ưu tiên tìm hồ sơ của lịch này
                          MedicalRecord? existingRecord;
                          try {
                            existingRecord = records.records.firstWhere(
                              (r) => r.appointmentId == intId,
                            );
                          } catch (_) {
                            // Nếu chưa có hồ sơ cho appointment này, tìm hồ sơ gần đây nhất của bệnh nhân
                            if (records.records.isNotEmpty) {
                              existingRecord = records.records.first; // Đã được sắp xếp theo visitDate DESC
                            }
                          }
                          
                          // Đã có hồ sơ, mở dialog cập nhật
                          if (existingRecord != null && context.mounted) {
                            final result = await showDialog(
                              context: context,
                              builder: (_) => CreateMedicalRecordDialog(
                                appointmentId: intId,
                                existingRecord: existingRecord,
                              ),
                            );
                            if (result == true && context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Đã cập nhật hồ sơ thành công')),
                              );
                              onUpdate(item); // Refresh card
                            }
                            return;
                          }
                        }
                      } catch (_) {
                        // Chưa có hồ sơ, tạo mới
                      }
                      
                      // Chưa có hồ sơ, mở dialog tạo mới
                      if (context.mounted) {
                        final result = await showDialog(
                          context: context,
                          builder: (_) => CreateMedicalRecordDialog(
                            appointmentId: intId,
                          ),
                        );
                        if (result == true && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Đã tạo hồ sơ thành công')),
                          );
                          onUpdate(item); // Refresh card
                        }
                      }
                    },
                  ),
                if (!isCompleted && !isCancelled)
                  _actionButton(
                    context,
                    icon: Icons.done_all_rounded,
                    label: 'Hoàn thành',
                    isPrimary: true,
                    onPressed: onComplete,
                  ),
                if (isPending) ...[
                  _actionButton(
                    context,
                    icon: Icons.check_circle_rounded,
                    label: 'Xác nhận',
                    isPrimary: true,
                    onPressed: () async {
                      final intId = int.tryParse(a.id) ?? -1;
                      if (intId <= 0) {
                        ScaffoldMessenger.of(context)
                            .showSnackBar(const SnackBar(content: Text('ID cuộc hẹn không hợp lệ')));
                        return;
                      }
                      try {
                        final updated = await AppointmentService().updateStatus(id: intId, status: 'CONFIRMED');
                        onUpdate(item.copyWith(appt: updated, status: 'CONFIRMED'));
                        // ignore: use_build_context_synchronously
                        ScaffoldMessenger.of(context)
                            .showSnackBar(const SnackBar(content: Text('Đã xác nhận lịch hẹn.')));
                      } catch (err) {
                        ScaffoldMessenger.of(context)
                            .showSnackBar(SnackBar(content: Text('Xác nhận thất bại: $err')));
                      }
                    },
                  ),
                  _actionButton(
                    context,
                    icon: Icons.cancel_rounded,
                    label: 'Hủy lịch',
                    isDestructive: true,
                    onPressed: () async {
                      final intId = int.tryParse(a.id) ?? -1;
                      if (intId <= 0) {
                        ScaffoldMessenger.of(context)
                            .showSnackBar(const SnackBar(content: Text('ID cuộc hẹn không hợp lệ')));
                        return;
                      }
                      
                      // ✅ Dialog hủy lịch với lý do bắt buộc
                      final reasonCtrl = TextEditingController();
                      final confirm = await showDialog<Map<String, String>>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                          title: Row(
                            children: [
                              Icon(Icons.cancel_rounded, color: Colors.red, size: 24),
                              const SizedBox(width: 8),
                              const Expanded(child: Text('Hủy lịch hẹn', style: TextStyle(fontWeight: FontWeight.bold))),
                            ],
                          ),
                          content: SingleChildScrollView(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Vui lòng cho biết lý do hủy lịch:',
                                  style: TextStyle(height: 1.5),
                                ),
                                const SizedBox(height: 12),
                                TextField(
                                  controller: reasonCtrl,
                                  maxLines: 4,
                                  autofocus: true,
                                  decoration: InputDecoration(
                                    hintText: 'Ví dụ: Có việc đột xuất, Bận lịch khác...',
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    contentPadding: const EdgeInsets.all(12),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, null),
                              child: const Text('Không'),
                            ),
                            FilledButton(
                              onPressed: () {
                                final reason = reasonCtrl.text.trim();
                                if (reason.isEmpty) {
                                  ScaffoldMessenger.of(ctx).showSnackBar(
                                    const SnackBar(
                                      content: Text('Vui lòng nhập lý do hủy lịch'),
                                      behavior: SnackBarBehavior.floating,
                                    ),
                                  );
                                  return;
                                }
                                Navigator.pop(ctx, {'reason': reason});
                              },
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.red,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              child: const Text('Hủy lịch'),
                            ),
                          ],
                        ),
                      );
                      
                      if (confirm == null) return;
                      final cancelReason = confirm['reason'];
                      if (cancelReason == null || cancelReason.trim().isEmpty) return;
                      
                      try {
                        final updated = await AppointmentService().updateStatus(
                          id: intId,
                          status: 'CANCELLED',
                          reason: cancelReason,
                        );
                        onUpdate(item.copyWith(appt: updated, status: 'CANCELLED'));
                        // ignore: use_build_context_synchronously
                        ScaffoldMessenger.of(context)
                            .showSnackBar(const SnackBar(content: Text('Đã hủy lịch hẹn.')));
                      } catch (err) {
                        ScaffoldMessenger.of(context)
                            .showSnackBar(SnackBar(content: Text('Hủy lịch thất bại: $err')));
                      }
                    },
                  ),
                ],
              ],
            ),
          ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _actionButton(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback? onPressed,
    bool isPrimary = false,
    bool isDestructive = false,
    bool isDisabled = false,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        gradient: isPrimary && !isDisabled
            ? LinearGradient(
                colors: [cs.primary, cs.secondary],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
            : null,
        color: isDestructive
            ? cs.errorContainer
            : isDisabled
                ? cs.surfaceContainerHighest
                : isPrimary
                    ? null
                    : cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDestructive
              ? cs.error.withOpacity(0.3)
              : isDisabled
                  ? cs.outlineVariant.withOpacity(0.3)
                  : isPrimary
                      ? Colors.transparent
                      : cs.outlineVariant.withOpacity(0.3),
          width: 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: isDisabled ? null : onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 18,
                  color: isDestructive
                      ? cs.onErrorContainer
                      : isDisabled
                          ? cs.onSurfaceVariant
                          : isPrimary
                              ? Colors.white
                              : cs.onSurface,
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: isDestructive
                        ? cs.onErrorContainer
                        : isDisabled
                            ? cs.onSurfaceVariant
                            : isPrimary
                                ? Colors.white
                                : cs.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _initial(String name) {
    if (name.trim().isEmpty) return '?';
    return name.trim().characters.first.toUpperCase();
  }

  Widget _statusPill(bool paid, ColorScheme cs) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: (paid ? Colors.green : Colors.orange).withOpacity(0.12),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: (paid ? Colors.green : Colors.orange).withOpacity(0.3),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              paid ? Icons.check_circle_rounded : Icons.schedule_rounded,
              size: 14,
              color: paid ? Colors.green.shade700 : Colors.orange.shade700,
            ),
            const SizedBox(width: 4),
            Text(
              paid ? 'ĐÃ TT' : 'CHƯA TT',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: paid ? Colors.green.shade800 : Colors.orange.shade800,
              ),
            ),
          ],
        ),
      );
}
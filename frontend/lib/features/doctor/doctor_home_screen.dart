import 'package:flutter/material.dart';

import '../../models/user_profile.dart';
import '../../models/appointment.dart';
import '../../services/appointment_service.dart';
import '../../services/session_service.dart';
import '../../services/notification_service.dart';
import '../video/agora_call_page.dart';
import '../video/video_call_checkin_screen.dart';
import '../../screens/chat_screen.dart';
import '../notes/notes_screen.dart';
import '../../utils/initials.dart';
import '../../features/reschedule/doctor_reschedule_proposal_dialog.dart';
import 'medical_records/create_medical_record_dialog.dart';
import 'medical_records/medical_record_detail_screen.dart';
import '../../services/medical_record_service.dart';
import 'post_consultation/post_consultation_form_screen.dart';

class DoctorHomeScreen extends StatefulWidget {
  final UserProfile user;
  const DoctorHomeScreen({super.key, required this.user});

  @override
  State<DoctorHomeScreen> createState() => _DoctorHomeScreenState();
}
class _DoctorHomeScreenState extends State<DoctorHomeScreen> {
  final List<_DoctorAppt> _items = <_DoctorAppt>[];
  bool _loading = true;
  String _filter = 'ALL';

  // Lấy user từ SessionService để tự động cập nhật khi profile thay đổi
  UserProfile get _currentUser => SessionService.I.user ?? widget.user;
  int get _doctorId => int.tryParse(_currentUser.id.toString()) ?? 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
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

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await AppointmentService().listMine(
        role: 'doctor',
        userId: _doctorId,
      );
      if (!mounted) return;
      _items
        ..clear()
        ..addAll(list.map(
          (a) => _DoctorAppt(
            appt: a,
            patientName: 'Ẩn danh',
            status: a.status,
          ),
        ));
      setState(() {});
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Không tải được lịch: $e')),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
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
    final filtered = _items.where((e) {
      switch (_filter) {
        case 'UNPAID':
          return e.appt.paymentStatus != 'PAID';
        case 'UPCOMING':
          return e.appt.status == 'PENDING' || e.appt.status == 'CONFIRMED';
        case 'COMPLETED':
          return e.appt.status == 'COMPLETED';
        default:
          return true;
      }
    }).toList()
      ..sort((a, b) => a.appt.time.compareTo(b.appt.time));

    return Scaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Trang chủ',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 24),
            ),
            Text(
              'BS. ${currentUser.name}',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: cs.onSurfaceVariant,
              ),
            ),
          ],
        ),
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 1,
        actions: [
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
                // Doctor info card
                Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [cs.primaryContainer, cs.secondaryContainer],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: cs.primary.withOpacity(0.15),
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  padding: const EdgeInsets.all(20),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: cs.surface.withOpacity(0.9),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: cs.primary.withOpacity(0.1),
                              blurRadius: 8,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Icon(
                          Icons.medical_information_rounded,
                          color: cs.primary,
                          size: 36,
                        ),
                      ),
                      const SizedBox(width: 18),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              currentUser.name,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 20,
                                color: cs.onSurface,
                                letterSpacing: -0.5,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: cs.surface.withOpacity(0.7),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                'Bác sĩ',
                                style: TextStyle(
                                  color: cs.primary,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Stats overview
                Row(
                  children: [
                    Expanded(
                      child: _statCard(
                        cs,
                        icon: Icons.event_available_rounded,
                        label: 'Tổng lịch',
                        value: '${_items.length}',
                        color: cs.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _statCard(
                        cs,
                        icon: Icons.pending_actions_rounded,
                        label: 'Chờ xử lý',
                        value: '${_items.where((e) => e.status == 'PENDING').length}',
                        color: Colors.orange,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _statCard(
                        cs,
                        icon: Icons.check_circle_rounded,
                        label: 'Hoàn thành',
                        value: '${_items.where((e) => e.status == 'COMPLETED').length}',
                        color: Colors.green,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // Filter chips
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _chip('ALL', 'Tất cả', Icons.grid_view_rounded),
                      const SizedBox(width: 8),
                      _chip('UPCOMING', 'Sắp tới', Icons.upcoming_rounded),
                      const SizedBox(width: 8),
                      _chip('UNPAID', 'Chưa TT', Icons.payment_rounded),
                      const SizedBox(width: 8),
                      _chip('COMPLETED', 'Đã xong', Icons.check_circle_rounded),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                if (filtered.isEmpty)
                  _empty(cs)
                else
                  ...filtered.map(
                    (e) => _DoctorApptCard(
                      item: e,
                      userName: currentUser.name,
                      userId: currentUser.id.toString(),
                      onAction: (updated) => setState(() {
                        final idx = _items.indexWhere((x) => x.appt.id == updated.appt.id);
                        if (idx >= 0) _items[idx] = updated;
                      }),
                      onComplete: () async {
                        final intId = int.tryParse(e.appt.id) ?? -1;
                        if (intId <= 0) {
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('ID cuộc hẹn không hợp lệ: ${e.appt.id}'),
                            ),
                          );
                          return;
                        }

                        // Hiện Post-Consultation Form trước
                        if (!context.mounted) return;
                        await Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => PostConsultationFormScreen(
                              appointment: e.appt,
                            ),
                            fullscreenDialog: true,
                          ),
                        );

                        // Sau khi đóng form (đã complete appointment trong form)
                        if (!context.mounted) return;
                        await _load();
                        
                        // Kiểm tra notification mới về reschedule proposal
                        _checkRescheduleNotification(context);
                      },
                    ),
                  ),
                const SizedBox(height: 80),
              ],
            ),
        );
      },
    );
  }

  Widget _statCard(
    ColorScheme cs, {
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: color.withOpacity(0.2),
          width: 1,
        ),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: cs.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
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

  Widget _empty(ColorScheme cs) {
    return Center(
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
              'Chưa có lịch hẹn',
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
}

class _DoctorAppt {
  final Appointment appt;
  final String patientName;
  final String status;
  const _DoctorAppt({required this.appt, required this.patientName, required this.status});

  _DoctorAppt copyWith({Appointment? appt, String? patientName, String? status}) => _DoctorAppt(
        appt: appt ?? this.appt,
        patientName: patientName ?? this.patientName,
        status: status ?? this.status,
      );
}

class _DoctorApptCard extends StatelessWidget {
  final _DoctorAppt item;
  final void Function(_DoctorAppt updated) onAction;
  final VoidCallback onComplete;
  final String userName;
  final String userId;

  const _DoctorApptCard({
    required this.item,
    required this.userName,
    required this.userId,
    required this.onAction,
    required this.onComplete,
  });

  String _pickPatientId(Appointment a) {
    if (a.patientId != null && a.patientId!.toString().isNotEmpty) {
      return a.patientId!.toString();
    }
    final dyn = a as dynamic;
    try {
      final v = dyn.patientId;
      if (v != null && v.toString().isNotEmpty) return v.toString();
    } catch (_) {}
    try {
      final v = dyn.patient?.id;
      if (v != null && v.toString().isNotEmpty) return v.toString();
    } catch (_) {}
    try {
      final v = dyn.patientUserId;
      if (v != null && v.toString().isNotEmpty) return v.toString();
    } catch (_) {}
    try {
      final v = dyn.userId;
      if (v != null && v.toString().isNotEmpty) return v.toString();
    } catch (_) {}
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final a = item.appt;
    final paid = a.paymentStatus == 'PAID';
    final status = a.status;
    final isPending = status == 'PENDING';
    final isConfirmed = status == 'CONFIRMED';
    final isCompleted = status == 'COMPLETED';

    final timeStr =
        '${a.time.day.toString().padLeft(2, '0')}/${a.time.month.toString().padLeft(2, '0')}/${a.time.year} '
        '${a.time.hour.toString().padLeft(2, '0')}:${a.time.minute.toString().padLeft(2, '0')}';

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
                      colors: [cs.primaryContainer, cs.secondaryContainer],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Center(
                    child: Text(
                      safeInitials(item.patientName, max: 1),
                      style: TextStyle(
                        color: cs.onPrimaryContainer,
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
                      Text(
                        item.patientName,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Icon(Icons.access_time_rounded, size: 14, color: cs.onSurfaceVariant),
                          const SizedBox(width: 4),
                          Text(
                            timeStr,
                            style: TextStyle(
                              color: cs.onSurfaceVariant,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Container(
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
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: isCompleted
                    ? Colors.green.withOpacity(0.1)
                    : isConfirmed
                        ? Colors.blue.withOpacity(0.1)
                        : Colors.orange.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isCompleted
                      ? Colors.green.withOpacity(0.3)
                      : isConfirmed
                          ? Colors.blue.withOpacity(0.3)
                          : Colors.orange.withOpacity(0.3),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isCompleted
                        ? Icons.verified_rounded
                        : isConfirmed
                            ? Icons.check_circle_rounded
                            : Icons.timelapse_rounded,
                    size: 18,
                    color: isCompleted
                        ? Colors.green
                        : isConfirmed
                            ? Colors.blue
                            : Colors.orange,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    isCompleted
                        ? 'ĐÃ HOÀN THÀNH'
                        : isConfirmed
                            ? 'ĐÃ XÁC NHẬN'
                            : 'CHỜ XÁC NHẬN',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: isCompleted
                          ? Colors.green
                          : isConfirmed
                              ? Colors.blue
                              : Colors.orange,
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
                _actionButton(
                  context,
                  icon: Icons.videocam_rounded,
                  label: 'Bắt đầu khám',
                  isPrimary: true,
                  isDisabled: isCompleted,
                  onPressed: isCompleted
                      ? null
                      : () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => VideoCallCheckInScreen(
                                appointmentId: 'appointment:${item.appt.id}',
                                isDoctor: true,
                                chatRoomId: item.appt.id,
                                senderId: userId,
                                senderName: userName,
                              ),
                            ),
                          );
                        },
                ),
                _actionButton(
                  context,
                  icon: Icons.chat_rounded,
                  label: 'Nhắn tin',
                  onPressed: () {
                    final pidStr = _pickPatientId(item.appt);
                    final pid = int.tryParse(pidStr);
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ChatScreen(
                          roomId: 'appointment:${item.appt.id}',
                          senderId: userId,
                          senderName: userName,
                          toUserId: pid,
                        ),
                      ),
                    );
                  },
                ),
                _actionButton(
                  context,
                  icon: Icons.description_rounded,
                  label: 'Ghi chú',
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const NotesScreen()),
                    );
                  },
                ),
                if (isCompleted)
                  _MedicalRecordButtons(
                    key: ValueKey('medical_record_${item.appt.id}'),
                    appointmentId: item.appt.id,
                    patientId: _pickPatientId(item.appt),
                    onAction: () => onAction(item),
                  ),
                if (isPending)
                  _actionButton(
                    context,
                    icon: Icons.done_all_rounded,
                    label: 'Hoàn thành',
                    isPrimary: true,
                    onPressed: onComplete,
                  ),
              ],
            ),
          ],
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
        color: isDisabled
            ? cs.surfaceContainerHighest
            : isPrimary
                ? null
                : cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDisabled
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
                  color: isDisabled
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
                    color: isDisabled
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
}

class _MedicalRecordButtons extends StatefulWidget {
  final String appointmentId;
  final String patientId;
  final VoidCallback onAction;

  const _MedicalRecordButtons({
    super.key,
    required this.appointmentId,
    required this.patientId,
    required this.onAction,
  });

  @override
  State<_MedicalRecordButtons> createState() => _MedicalRecordButtonsState();
}

class _MedicalRecordButtonsState extends State<_MedicalRecordButtons> {
  MedicalRecord? _existingRecord;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _checkRecord();
  }

  Future<void> _checkRecord() async {
    final intId = int.tryParse(widget.appointmentId) ?? -1;
    if (intId <= 0) {
      if (mounted) {
        setState(() {
          _existingRecord = null;
          _loading = false;
        });
      }
      return;
    }

    // Reset trạng thái trước khi kiểm tra
    if (mounted) {
      setState(() {
        _loading = true;
        _existingRecord = null;
      });
    }

    try {
      final recordService = MedicalRecordService();
      final patientId = int.tryParse(widget.patientId) ?? 0;
      if (patientId > 0) {
        final records = await recordService.getPatientRecords(
          patientId: patientId,
          page: 1,
          limit: 100,
        );
        
        // Ưu tiên tìm hồ sơ của appointment hiện tại
        try {
          final recordForAppointment = records.records.firstWhere(
            (r) => r.appointmentId != null && r.appointmentId == intId,
          );
          // ignore: avoid_print
          print('[MedicalRecordButtons] Found record for appointment: ID=${recordForAppointment.id}, appointmentId=${recordForAppointment.appointmentId}');
          if (mounted) {
            setState(() {
              _existingRecord = recordForAppointment;
              _loading = false;
            });
          }
          return;
        } catch (_) {
          // Chưa có hồ sơ cho appointment này
        }
        
        // Nếu chưa có hồ sơ cho appointment này, tìm hồ sơ gần đây nhất của bệnh nhân
        // (để bác sĩ khác có thể cập nhật hồ sơ đó)
        if (records.records.isNotEmpty) {
          final latestRecord = records.records.first; // Đã được sắp xếp theo visitDate DESC
          // ignore: avoid_print
          print('[MedicalRecordButtons] Found latest record for patient: ID=${latestRecord.id}, appointmentId=${latestRecord.appointmentId}');
          if (mounted) {
            setState(() {
              _existingRecord = latestRecord;
              _loading = false;
            });
          }
          return;
        }
      }
    } catch (e) {
      // Lỗi khi tải - có thể log để debug
      // ignore: avoid_print
      // print('Error loading record: $e');
    }
    
    if (mounted) {
      setState(() {
        _existingRecord = null;
        _loading = false;
      });
    }
  }

  Future<void> _viewRecord() async {
    // ignore: avoid_print
    print('[MedicalRecordButtons] _viewRecord called');
    // ignore: avoid_print
    print('[MedicalRecordButtons] _existingRecord: $_existingRecord');
    
    if (_existingRecord == null) {
      // ignore: avoid_print
      print('[MedicalRecordButtons] _existingRecord is null, cannot view');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không tìm thấy hồ sơ để xem')),
        );
      }
      return;
    }
    
    if (!context.mounted) {
      // ignore: avoid_print
      print('[MedicalRecordButtons] Context not mounted');
      return;
    }
    
    // ignore: avoid_print
    print('[MedicalRecordButtons] Viewing medical record ID: ${_existingRecord!.id}');
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) {
          // ignore: avoid_print
          print('[MedicalRecordButtons] Building MedicalRecordDetailScreen with recordId: ${_existingRecord!.id}');
          return MedicalRecordDetailScreen(
            recordId: _existingRecord!.id,
          );
        },
      ),
    );
  }

  Future<void> _createOrUpdateRecord() async {
    final intId = int.tryParse(widget.appointmentId) ?? -1;
    if (intId <= 0) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ID cuộc hẹn không hợp lệ')),
      );
      return;
    }

    if (!context.mounted) return;
    final result = await showDialog(
      context: context,
      builder: (_) => CreateMedicalRecordDialog(
        appointmentId: intId,
        existingRecord: _existingRecord,
      ),
    );
    
    if (result == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_existingRecord != null 
            ? 'Đã cập nhật hồ sơ thành công' 
            : 'Đã tạo hồ sơ thành công'),
        ),
      );
      // Đợi một chút để backend kịp lưu vào DB
      await Future.delayed(const Duration(milliseconds: 1000));
      // Reload để cập nhật trạng thái
      if (mounted) {
        await _checkRecord();
        widget.onAction();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }

    if (_existingRecord != null) {
      // ignore: avoid_print
      print('[MedicalRecordButtons] Building buttons for existing record ID: ${_existingRecord!.id}');
      // Đã có hồ sơ: hiển thị nút "Xem hồ sơ" và "Cập nhật hồ sơ"
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          _actionButton(
            context,
            icon: Icons.visibility_rounded,
            label: 'Xem hồ sơ',
            isPrimary: true,
            onPressed: () {
              // ignore: avoid_print
              print('[MedicalRecordButtons] Xem hồ sơ button pressed');
              _viewRecord();
            },
          ),
          _actionButton(
            context,
            icon: Icons.edit_rounded,
            label: 'Cập nhật',
            onPressed: _createOrUpdateRecord,
          ),
        ],
      );
    }

    // Chưa có hồ sơ: chỉ hiển thị nút "Tạo hồ sơ"
    return _actionButton(
      context,
      icon: Icons.medical_information_rounded,
      label: 'Tạo hồ sơ',
      isPrimary: true,
      onPressed: _createOrUpdateRecord,
    );
  }

  Widget _actionButton(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback? onPressed,
    bool isPrimary = false,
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
        color: isDisabled
            ? cs.surfaceContainerHighest
            : isPrimary
                ? null
                : cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDisabled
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
                  color: isDisabled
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
                    color: isDisabled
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
}
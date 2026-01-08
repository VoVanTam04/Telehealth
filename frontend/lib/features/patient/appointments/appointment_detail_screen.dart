  import 'package:flutter/material.dart';
  import 'dart:ui';
  import '../../../models/appointment.dart';
  import '../../../services/appointment_service.dart';
  import '../../../services/medical_record_service.dart';
  import '../../video/agora_call_page.dart';
  import '../../video/video_call_checkin_screen.dart';
  import '../../payment/payment_screen.dart';
  import '../../../screens/chat_screen.dart';
  import '../../review/review_screen.dart';
  import '../../doctor/medical_records/medical_record_detail_screen.dart';

  class AppointmentDetailScreen extends StatefulWidget {
    final Appointment appt;
    final String userName;
    final String userId;

    const AppointmentDetailScreen({
      super.key,
      required this.appt,
      required this.userName,
      required this.userId,
    });

    @override
    State<AppointmentDetailScreen> createState() => _AppointmentDetailScreenState();
  }

  class _AppointmentDetailScreenState extends State<AppointmentDetailScreen>
      with SingleTickerProviderStateMixin {
    late Appointment _appt;
    bool _working = false;
    late AnimationController _animController;
    late Animation<double> _slideAnimation;

    @override
    void initState() {
      super.initState();
      _appt = widget.appt;
      _animController = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 600),
      );
      _slideAnimation = CurvedAnimation(
        parent: _animController,
        curve: Curves.easeOut,
      );
      _animController.forward();
      _fetchDetail(); // <-- gọi lại detail từ BE mỗi lần mở
    }

    Future<void> _fetchDetail() async {
      final id = int.tryParse(widget.appt.id) ?? 0;
      if (id <= 0) return;
      try {
        final detail = await AppointmentService().getDetail(id); // AppointmentDetail
        if (!mounted) return;
        setState(() {
          // Cập nhật các field mới từ detail (nếu cần), dùng copyWith
          _appt = _appt.copyWith(
            time: detail.appointmentTime,
            amount: detail.amount,
            status: detail.status,
            reason: detail.reason,
            symptoms: detail.symptoms,
            attachments: detail.attachments,
            doctorComment: detail.note, // hoặc trường nào cần
            // Hiện tại model Appointment chưa có cancelReason riêng,
            // nhưng status CANCELLED sẽ được dùng để hiển thị ở UI.
          );
          // Nếu muốn lấy patient: detail.patient (tùy bạn dùng không)
        });
      } catch (_) {
        setState(() => _appt = widget.appt); // fallback nếu lỗi
      }
    }

    @override
    void dispose() {
      _animController.dispose();
      super.dispose();
    }

    @override
    Widget build(BuildContext context) {
      final paid = _appt.paymentStatus == 'PAID';
      final isPending = _appt.status == 'PENDING';
      final isConfirmed = _appt.status == 'CONFIRMED';
      final isRejected = _appt.status == 'REJECTED';
      final isCompleted = _appt.status == 'COMPLETED';
      final isCancelable = isPending || isConfirmed;
      final canJoinCall = isConfirmed;
      final canReview = isCompleted && paid; // Chỉ cho đánh giá khi đã hoàn thành và đã thanh toán

      return Scaffold(
        backgroundColor: const Color(0xFFF8F9FE),
        body: CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            // Modern App Bar
            SliverAppBar(
              expandedHeight: 120,
              pinned: true,
              stretch: true,
              flexibleSpace: FlexibleSpaceBar(
                title: const Text(
                  'Chi tiết lịch hẹn',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    letterSpacing: -0.5,
                  ),
                ),
                background: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        const Color(0xFF667eea),
                        const Color(0xFF764ba2).withOpacity(0.9),
                      ],
                    ),
                  ),
                ),
              ),
              backgroundColor: const Color(0xFF667eea),
            ),

            SliverToBoxAdapter(
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.1),
                  end: Offset.zero,
                ).animate(_slideAnimation),
                child: FadeTransition(
                  opacity: _slideAnimation,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildDoctorCard(),
                        const SizedBox(height: 16),
                        _buildStatusCard(paid, isPending, isConfirmed),
                        const SizedBox(height: 16),
                        _buildTimeCard(),
                        const SizedBox(height: 16),
                        if (_hasNotes(isConfirmed, isRejected)) ...[
                          _buildNotesCard(isConfirmed: isConfirmed, isRejected: isRejected),
                          const SizedBox(height: 16),
                        ],
                        _buildPaymentCard(paid),
                        const SizedBox(height: 24),
                        _buildActionButtons(
                          canJoinCall: canJoinCall,
                          paid: paid,
                          isCancelable: isCancelable,
                          canReview: canReview,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    bool _hasNotes(bool isConfirmed, bool isRejected) {
      final showDoctorComment = isConfirmed && (_appt.doctorComment?.isNotEmpty ?? false);
      final showRejectReason = isRejected && (_appt.rejectReason?.isNotEmpty ?? false);
      final hasPatientReason = (_appt.reason?.isNotEmpty ?? false);
      final hasSymptoms = (_appt.symptoms?.isNotEmpty ?? false);
      final hasPatientNote = _appt.patientNote.isNotEmpty;
      return showDoctorComment || showRejectReason || hasPatientReason || hasSymptoms || hasPatientNote;
    }

    Widget _buildDoctorCard() {
      final initials = (_appt.doctor.name.isNotEmpty ? _appt.doctor.name[0] : 'B').toUpperCase();

      return Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              const Color(0xFF667eea).withOpacity(0.1),
              const Color(0xFF764ba2).withOpacity(0.05),
            ],
          ),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: const Color(0xFF667eea).withOpacity(0.2)),
        ),
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF667eea), Color(0xFF764ba2)],
                ),
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF667eea).withOpacity(0.3),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Center(
                child: Text(
                  initials,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 28,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _appt.doctor.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                      color: Color(0xFF1a1a2e),
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(Icons.medical_services_rounded, size: 14, color: Color(0xFF667eea)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _appt.doctor.specialty,
                          style: TextStyle(color: Colors.grey.shade700),
                        ),
                      ),
                    ],
                  ),
                  if ((_appt.doctor.city).toString().isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(Icons.location_on_rounded, size: 14, color: Color(0xFF667eea)),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _appt.doctor.city,
                            style: TextStyle(color: Colors.grey.shade700),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      );
    }

    Widget _buildStatusCard(bool paid, bool isPending, bool isConfirmed) {
      final statusColor = _statusColor(_appt.status);
      final statusText = _statusText(_appt.status);

      return Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: statusColor.withOpacity(0.15),
              blurRadius: 15,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Expanded(
              child: _buildStatusPill(
                statusText,
                statusColor,
                Icons.event_available_rounded,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildStatusPill(
                paid ? 'Đã thanh toán' : 'Chưa thanh toán',
                paid ? Colors.green : Colors.orange,
                paid ? Icons.check_circle_rounded : Icons.pending_rounded,
              ),
            ),
          ],
        ),
      );
    }

    Widget _buildStatusPill(String text, Color color, IconData icon) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withOpacity(0.3)),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(height: 6),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
      );
    }

    Widget _buildTimeCard() {
      return Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 15,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF667eea), Color(0xFF764ba2)],
                ),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(Icons.access_time_rounded, color: Colors.white, size: 24),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Thời gian khám',
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.grey.shade600,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _fmtTime(_appt.time),
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1a1a2e),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    Widget _buildNotesCard({required bool isConfirmed, required bool isRejected}) {
      final showDoctorComment = isConfirmed && (_appt.doctorComment?.isNotEmpty ?? false);
      final showRejectReason = isRejected && (_appt.rejectReason?.isNotEmpty ?? false);
      final hasPatientReason = (_appt.reason?.isNotEmpty ?? false);
      final hasSymptoms = (_appt.symptoms?.isNotEmpty ?? false);
      final hasPatientNote = _appt.patientNote.isNotEmpty;

      return Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 15,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF667eea).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.description_rounded,
                    color: Color(0xFF667eea),
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                const Text(
                  'Thông tin & ghi chú',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: Color(0xFF1a1a2e),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (hasPatientReason) _buildNoteLine('Lý do khám', _appt.reason!, Icons.flag_rounded),
            if (hasSymptoms) _buildNoteLine('Triệu chứng', _appt.symptoms!, Icons.medical_information_rounded),
            if (hasPatientNote) _buildNoteLine('Ghi chú của bạn', _appt.patientNote, Icons.sticky_note_2_rounded),
            if (showDoctorComment)
              _buildNoteLine('Ghi chú của bác sĩ', _appt.doctorComment!, Icons.fact_check_rounded),
            if (showRejectReason) _buildNoteLine('Lý do từ chối', _appt.rejectReason!, Icons.block_rounded),
          ],
        ),
      );
    }

    Widget _buildNoteLine(String label, String value, IconData icon) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: const Color(0xFF667eea)),
            const SizedBox(width: 12),
            Expanded(
              child: RichText(
                text: TextSpan(
                  style: const TextStyle(color: Color(0xFF1a1a2e), fontSize: 14),
                  children: [
                    TextSpan(
                      text: '$label: ',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    TextSpan(text: value),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    Widget _buildPaymentCard(bool paid) {
      return Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: paid
                ? [Colors.green.withOpacity(0.1), Colors.green.withOpacity(0.05)]
                : [Colors.orange.withOpacity(0.1), Colors.orange.withOpacity(0.05)],
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: paid ? Colors.green.withOpacity(0.3) : Colors.orange.withOpacity(0.3),
          ),
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: paid ? Colors.green.withOpacity(0.2) : Colors.orange.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.payments_rounded,
                    color: paid ? Colors.green : Colors.orange,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Thanh toán',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: paid ? Colors.green : Colors.orange,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildPaymentRow(
              Icons.price_change_rounded,
              'Số tiền',
              _appt.amount == null ? 'Xác định khi quét (QR động)' : '${_appt.amount} VND',
            ),
            const SizedBox(height: 8),
            _buildPaymentRow(
              Icons.account_balance_rounded,
              'Tài khoản',
              _appt.doctor.account,
            ),
          ],
        ),
      );
    }

    Widget _buildPaymentRow(IconData icon, String label, String value) {
      return Row(
        children: [
          Icon(icon, size: 18, color: const Color(0xFF667eea)),
          const SizedBox(width: 12),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: const TextStyle(color: Color(0xFF1a1a2e), fontSize: 14),
                children: [
                  TextSpan(
                    text: '$label: ',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  TextSpan(text: value),
                ],
              ),
            ),
          ),
        ],
      );
    }

    Widget _buildActionButtons({
      required bool canJoinCall,
      required bool paid,
      required bool isCancelable,
      required bool canReview,
    }) {
      return Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _buildPrimaryButton(
                  'Tham gia khám',
                  Icons.video_call_rounded,
                  canJoinCall
                      ? () {
                          Navigator.of(context).push(MaterialPageRoute(
                            builder: (_) => VideoCallCheckInScreen(
                              appointmentId: 'appointment:${_appt.id}',
                              isDoctor: false,
                              chatRoomId: _appt.id,
                              senderId: widget.userId,
                              senderName:
                                  (widget.userName.trim().isNotEmpty) ? widget.userName : 'Bệnh nhân',
                            ),
                          ));
                        }
                      : null,
                  const [Color(0xFF667eea), Color(0xFF764ba2)],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildPrimaryButton(
                  paid ? 'Đã thanh toán' : 'Thanh toán',
                  Icons.payment_rounded,
                  paid
                      ? null
                      : () async {
                          final updated = await Navigator.of(context).push<Appointment>(
                            MaterialPageRoute(
                              builder: (_) => PaymentScreen(appt: _appt),
                            ),
                          );
                          if (!mounted) return;
                          if (updated != null) {
                            setState(() => _appt = updated);
                            Navigator.pop(context, true);
                          }
                        },
                  const [Colors.green, Color(0xFF00c853)],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Nút Xem hồ sơ (chỉ hiện khi đã hoàn thành)
          if (_appt.status == 'COMPLETED') ...[
            SizedBox(
              width: double.infinity,
              child: _buildPrimaryButton(
                'Xem hồ sơ bệnh án',
                Icons.medical_information_rounded,
                () async {
                  final appointmentId = int.tryParse(_appt.id) ?? 0;
                  if (appointmentId <= 0) return;
                  
                  try {
                    final service = MedicalRecordService();
                    final record = await service.findByAppointmentId(appointmentId);
                    
                    if (!mounted) return;
                    
                    if (record != null) {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => MedicalRecordDetailScreen(
                            recordId: record.id,
                          ),
                        ),
                      );
                    } else {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: const Text('Chưa có hồ sơ bệnh án cho lịch khám này'),
                          behavior: SnackBarBehavior.floating,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      );
                    }
                  } catch (e) {
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Lỗi tải hồ sơ: $e'),
                        behavior: SnackBarBehavior.floating,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        backgroundColor: Colors.red.shade600,
                      ),
                    );
                  }
                },
                const [Colors.blue, Color(0xFF2563EB)],
              ),
            ),
            const SizedBox(height: 12),
          ],
          // Nút Đánh giá (chỉ hiện khi đã hoàn thành)
          if (canReview) ...[
            SizedBox(
              width: double.infinity,
              child: _buildPrimaryButton(
                'Đánh giá bác sĩ',
                Icons.star_rounded,
                () async {
                  final docIdInt = int.tryParse(_appt.doctor.id.toString()) ?? 0;
                  final result = await Navigator.of(context).push<bool>(
                    MaterialPageRoute(
                      builder: (_) => ReviewScreen(
                        appointmentId: int.tryParse(_appt.id) ?? 0,
                        doctorId: docIdInt,
                        doctorName: _appt.doctor.name,
                      ),
                    ),
                  );
                  if (result == true && mounted) {
                    // Refresh nếu cần
                    Navigator.pop(context, true);
                  }
                },
                const [Colors.amber, Color(0xFFF59E0B)],
              ),
            ),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              Expanded(
                child: _buildSecondaryButton(
                  'Chat với bác sĩ',
                  Icons.chat_bubble_rounded,
                  () {
                    final docIdInt = int.tryParse(_appt.doctor.id.toString()) ?? 0;
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ChatScreen(
                          roomId: 'appointment:${_appt.id}',
                          senderId: widget.userId,
                          senderName:
                              (widget.userName.trim().isNotEmpty) ? widget.userName : 'Bệnh nhân',
                          toUserId: docIdInt > 0 ? docIdInt : null,
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildSecondaryButton(
                  'Đổi lịch',
                  Icons.schedule_rounded,
                  isCancelable ? _requestReschedule : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildSecondaryButton(
                  'Hủy lịch',
                  Icons.cancel_rounded,
                  isCancelable ? _cancelAppointment : null,
                  isDestructive: true,
                ),
              ),
            ],
          ),
        ],
      );
    }

    Widget _buildPrimaryButton(
      String label,
      IconData icon,
      VoidCallback? onPressed,
      List<Color> gradient,
    ) {
      return Container(
        height: 56,
        decoration: BoxDecoration(
          gradient: onPressed != null ? LinearGradient(colors: gradient) : null,
          color: onPressed == null ? Colors.grey.shade300 : null,
          borderRadius: BorderRadius.circular(16),
          boxShadow: onPressed != null
              ? [
                  BoxShadow(
                    color: gradient[0].withOpacity(0.3),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(16),
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: Colors.white, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    Widget _buildSecondaryButton(
      String label,
      IconData icon,
      VoidCallback? onPressed, {
      bool isDestructive = false,
    }) {
      final color = isDestructive ? Colors.red : const Color(0xFF667eea);
      return Container(
        height: 56,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: onPressed != null ? color.withOpacity(0.5) : Colors.grey.shade300,
            width: 2,
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(16),
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon,
                    color: onPressed != null ? color : Colors.grey.shade400,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    label,
                    style: TextStyle(
                      color: onPressed != null ? color : Colors.grey.shade400,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    Future<void> _requestReschedule() async {
      final appointmentTime = _appt.time;
      if (appointmentTime == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          _buildSnackBar('Lịch hẹn không có thời gian', isError: true),
        );
        return;
      }

      // ✅ Kiểm tra thời hạn đổi lịch (phải cách ít nhất 2 giờ)
      final now = DateTime.now();
      final hoursUntil = appointmentTime.difference(now).inHours;
      final minutesUntil = appointmentTime.difference(now).inMinutes;
      
      if (hoursUntil < 2 && minutesUntil > 0) {
        if (!mounted) return;
        await showDialog(
          context: context,
          builder: (context) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 24),
                const SizedBox(width: 8),
                const Expanded(child: Text('Không thể đổi lịch', style: TextStyle(fontWeight: FontWeight.bold))),
              ],
            ),
            content: Text(
              'Bạn chỉ có thể đổi lịch trước ít nhất 2 giờ so với giờ khám.\n\n'
              'Lịch khám hiện tại: ${_fmtTime(appointmentTime)}\n'
              'Còn lại: ${hoursUntil > 0 ? '$hoursUntil giờ' : '${minutesUntil} phút'}',
              style: const TextStyle(height: 1.5),
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(context),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.orange,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text('Đã hiểu'),
              ),
            ],
          ),
        );
        return;
      }

      // ✅ Dialog chọn thời gian mới
      DateTime? selectedDate;
      TimeOfDay? selectedTime;
      
      // Chọn ngày
      final pickedDate = await showDatePicker(
        context: context,
        initialDate: appointmentTime.isAfter(now) ? appointmentTime : now.add(const Duration(days: 1)),
        firstDate: now,
        lastDate: now.add(const Duration(days: 60)),
        helpText: 'Chọn ngày khám mới',
        builder: (context, child) {
          return Theme(
            data: Theme.of(context).copyWith(
              colorScheme: const ColorScheme.light(
                primary: Color(0xFF667eea),
                onPrimary: Colors.white,
              ),
            ),
            child: child!,
          );
        },
      );
      
      if (pickedDate == null) return;
      selectedDate = pickedDate;
      
      // Chọn giờ
      final pickedTime = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(appointmentTime),
        helpText: 'Chọn giờ khám mới',
        builder: (context, child) {
          return Theme(
            data: Theme.of(context).copyWith(
              colorScheme: const ColorScheme.light(
                primary: Color(0xFF667eea),
                onPrimary: Colors.white,
              ),
            ),
            child: child!,
          );
        },
      );
      
      if (pickedTime == null) return;
      selectedTime = pickedTime;
      
      // Tạo DateTime mới
      final newDateTime = DateTime(
        selectedDate.year,
        selectedDate.month,
        selectedDate.day,
        selectedTime.hour,
        selectedTime.minute,
      );
      
      // ✅ Validation: Không cho đổi về quá khứ
      if (newDateTime.isBefore(now)) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          _buildSnackBar('Không thể đổi lịch về thời gian trong quá khứ', isError: true),
        );
        return;
      }
      
      // ✅ Validation: Phải cách ít nhất 1 giờ
      final hoursUntilNew = newDateTime.difference(now).inHours;
      if (hoursUntilNew < 1) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          _buildSnackBar('Thời gian mới phải cách ít nhất 1 giờ so với hiện tại', isError: true),
        );
        return;
      }
      
      // ✅ Xác nhận đổi lịch
      final confirm = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Icon(Icons.schedule_rounded, color: Colors.blue, size: 24),
              const SizedBox(width: 8),
              const Expanded(child: Text('Xác nhận đổi lịch', style: TextStyle(fontWeight: FontWeight.bold))),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Bạn muốn đổi lịch khám:', style: TextStyle(height: 1.5)),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text('Thời gian cũ: ', style: TextStyle(fontWeight: FontWeight.w600)),
                        Text(_fmtTime(appointmentTime)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Text('Thời gian mới: ', style: TextStyle(fontWeight: FontWeight.w600, color: Colors.blue.shade700)),
                        Text(_fmtTime(newDateTime), style: TextStyle(color: Colors.blue.shade700, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Bác sĩ sẽ xem xét và phản hồi đề xuất của bạn.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.blue,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Gửi đề xuất'),
            ),
          ],
        ),
      );
      
      if (confirm != true || _working) return;
      setState(() => _working = true);
      
      try {
        final intId = int.tryParse(_appt.id) ?? -1;
        if (intId <= 0) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            _buildSnackBar('ID cuộc hẹn không hợp lệ', isError: true),
          );
          return;
        }
        
        // ✅ Gọi API đề xuất đổi lịch
        await AppointmentService().requestReschedule(
          appointmentId: intId,
          newTime: newDateTime,
        );
        
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          _buildSnackBar('Đã gửi đề xuất đổi lịch. Bác sĩ sẽ phản hồi sớm nhất.'),
        );
        Navigator.pop(context, true);
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          _buildSnackBar('Gửi đề xuất đổi lịch thất bại: $e', isError: true),
        );
      } finally {
        if (mounted) setState(() => _working = false);
      }
    }

    Future<void> _cancelAppointment() async {
      // ✅ Kiểm tra thời hạn hủy (phải cách ít nhất 2 giờ)
      final appointmentTime = _appt.time;
      // Biến cảnh báo dùng cho dialog phía dưới
      String warningMessage = '';

      if (appointmentTime != null) {
        final now = DateTime.now();
        final hoursUntil = appointmentTime.difference(now).inHours;
        final minutesUntil = appointmentTime.difference(now).inMinutes;
        
        if (hoursUntil < 2 && minutesUntil > 0) {
          // Còn ít hơn 2 giờ nhưng chưa quá giờ
          if (!mounted) return;
          await showDialog(
            context: context,
            builder: (context) => AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 24),
                  const SizedBox(width: 8),
                  const Expanded(child: Text('Không thể hủy lịch', style: TextStyle(fontWeight: FontWeight.bold))),
                ],
              ),
              content: Text(
                'Bạn chỉ có thể hủy lịch trước ít nhất 2 giờ so với giờ khám.\n\n'
                'Lịch khám của bạn: ${_fmtTime(appointmentTime)}\n'
                'Còn lại: ${hoursUntil > 0 ? '$hoursUntil giờ' : '${minutesUntil} phút'}',
                style: const TextStyle(height: 1.5),
              ),
              actions: [
                FilledButton(
                  onPressed: () => Navigator.pop(context),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.orange,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text('Đã hiểu'),
                ),
              ],
            ),
          );
          return;
        }
        
        if (minutesUntil <= 0) {
          // Đã quá giờ khám
          if (!mounted) return;
          await showDialog(
            context: context,
            builder: (context) => AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: Row(
                children: [
                  Icon(Icons.info_outline_rounded, color: Colors.blue, size: 24),
                  const SizedBox(width: 8),
                  const Expanded(child: Text('Lịch đã quá giờ', style: TextStyle(fontWeight: FontWeight.bold))),
                ],
              ),
              content: const Text(
                'Lịch khám của bạn đã quá giờ. Vui lòng liên hệ bác sĩ nếu cần hỗ trợ.',
                style: TextStyle(height: 1.5),
              ),
              actions: [
                FilledButton(
                  onPressed: () => Navigator.pop(context),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.blue,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text('Đã hiểu'),
                ),
              ],
            ),
          );
          return;
        }

        // Hiển thị cảnh báo nếu gần đến thời hạn (3 giờ)
        final bool showWarning = hoursUntil < 3 && hoursUntil >= 2;
        if (showWarning) {
          warningMessage = '⚠️ Bạn chỉ còn ${hoursUntil} giờ để hủy lịch này.\n\n';
        }
      }

      // ✅ Dialog hủy lịch với lý do bắt buộc
      final reasonCtrl = TextEditingController();
      final confirm = await showDialog<Map<String, String>>(
        context: context,
        builder: (context) => AlertDialog(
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
                if (appointmentTime != null) ...[
                  Text(
                    'Lịch khám: ${_fmtTime(appointmentTime)}',
                    style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
                  ),
                  const SizedBox(height: 12),
                ],
                Text(
                  '${warningMessage.isNotEmpty ? warningMessage : ''}Vui lòng cho biết lý do hủy lịch:',
                  style: const TextStyle(height: 1.5),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: reasonCtrl,
                  maxLines: 4,
                  autofocus: true,
                  decoration: InputDecoration(
                    hintText: 'Ví dụ: Có việc đột xuất, Thay đổi kế hoạch...',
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
              onPressed: () => Navigator.pop(context, null),
              child: const Text('Không'),
            ),
            FilledButton(
              onPressed: () {
                final reason = reasonCtrl.text.trim();
                if (reason.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Vui lòng nhập lý do hủy lịch'),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                  return;
                }
                Navigator.pop(context, {'reason': reason});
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

      if (confirm == null || _working) return;
      final cancelReason = confirm['reason'];
      if (cancelReason == null || cancelReason.trim().isEmpty) return;

      setState(() => _working = true);

      try {
        final intId = int.tryParse(_appt.id) ?? -1;
        if (intId <= 0) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            _buildSnackBar('ID cuộc hẹn không hợp lệ', isError: true),
          );
          return;
        }

        await AppointmentService().updateStatus(
          id: intId,
          status: 'CANCELLED',
          reason: cancelReason,
        );

        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          _buildSnackBar('Đã hủy lịch hẹn'),
        );
        Navigator.pop(context, true);
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          _buildSnackBar('Hủy lịch thất bại: $e', isError: true),
        );
      } finally {
        if (mounted) setState(() => _working = false);
      }
    }

    SnackBar _buildSnackBar(String message, {bool isError = false}) {
      return SnackBar(
        content: Row(
          children: [
            Icon(
              isError ? Icons.error : Icons.check_circle,
              color: Colors.white,
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: isError ? Colors.red : Colors.green,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      );
    }

    static String _fmtTime(dynamic t) {
      final DateTime dt = t is DateTime ? t : DateTime.parse(t.toString());
      final d = dt.day.toString().padLeft(2, '0');
      final m = dt.month.toString().padLeft(2, '0');
      final y = dt.year.toString();
      final hh = dt.hour.toString().padLeft(2, '0');
      final mm = dt.minute.toString().padLeft(2, '0');
      return '$d/$m/$y $hh:$mm';
    }

    Color _statusColor(String s) {
      switch (s) {
        case 'CONFIRMED':
          return Colors.green;
        case 'PENDING':
          return Colors.orange;
        case 'CANCELLED':
          return Colors.red;
        case 'COMPLETED':
          return Colors.green.shade700;
        case 'REJECTED':
          return Colors.red.shade700;
        default:
          return Colors.grey;
      }
    }

    String _statusText(String s) {
      switch (s) {
        case 'CONFIRMED':
          return 'Đã xác nhận';
        case 'PENDING':
          return 'Chờ xác nhận';
        case 'CANCELLED':
          return 'Đã hủy';
        case 'COMPLETED':
          return 'Đã hoàn thành';
        case 'REJECTED':
          return 'Bị từ chối';
        default:
          return s;
      }
    }
  }